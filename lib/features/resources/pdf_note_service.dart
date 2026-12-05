import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:pdfx/pdfx.dart';
import 'package:pointycastle/export.dart' as pc;

import '../../core/crypto/zy_aes.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/storage/session_manager.dart';
import '../../core/watermark/watermark_service.dart';
import '../../data/api/oss_api.dart';

/// 待导入云笔记的单个文件：PDF 逐页展开，图片各算一页。
class NoteImportFile {
  const NoteImportFile({required this.name, required this.bytes});

  /// 原始文件名，用于识别类型和错误提示。
  final String name;
  final Uint8List bytes;

  /// 扩展名是 .pdf，或内容以 `%PDF` 开头，都按 PDF 处理。
  bool get isPdf {
    if (name.toLowerCase().endsWith('.pdf')) return true;
    return _looksLikePdf(bytes);
  }

  static bool _looksLikePdf(Uint8List bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x25 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x44 &&
      bytes[3] == 0x46;
}

/// PDF / 图片导入云笔记（复刻旧项目 src/api/pdfNote.ts）
///
/// 流程：PDFium 逐页渲染（图片按原图铺到画布）成 2880×1800 画布 → 每页生成
/// 8 个模板资源 + 1 张图 → 直传 OSS → Resources/AddOrUpdate → Notes/AddOrUpdate。
/// 一次可以选择多个 PDF 和图片，所有页面合并进同一条云笔记。
class PdfNoteService {
  PdfNoteService._();

  static const String _assetBase = 'assets/note_template/';
  static const String _uuid = 'a888b5fb-e65d-4611-a3af-1f80a0fb6ced';
  static const List<String> _templateFiles = [
    'page_router.bin',
    '$_uuid/059848e4-1971-47fb-9e47-517266cdef05_matrix.bin',
    '$_uuid/a2b4fb47-3623-45be-9fe9-57fc62e66651_file.bin',
    '$_uuid/e339e39b-64d9-4de0-bfaa-dace2a3f8e7d_command.bin',
    '$_uuid/header.bin',
    '$_uuid/router.bin',
    '$_uuid/screenshot.png',
    '$_uuid/snapshot.bin',
  ];
  static const String _descriptor =
      '$_uuid/a2b4fb47-3623-45be-9fe9-57fc62e66651_file.bin';
  static const String _router = '$_uuid/router.bin';
  static const String _imgFilename =
      'B466246B6F67160E63431159941CD9A9screenCaptureb59d24b6-00fa-4f53-bc4f-1df255a5101a.webp';
  static const int _canvasWidth = 2880;
  static const int _canvasHeight = 1800;

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static String _sha256Hex(Uint8List bytes) =>
      _hex(pc.Digest('SHA-256').process(bytes));

  static String _md5Upper(Uint8List bytes) =>
      _hex(pc.Digest('MD5').process(bytes)).toUpperCase();

  static Future<Uint8List> _asset(String rel) async {
    final data = await rootBundle.load('$_assetBase$rel');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static Future<Map<String, Uint8List>> _loadTemplates() async {
    final result = <String, Uint8List>{};
    for (final rel in _templateFiles) {
      result[rel] = await _asset(rel);
    }
    return result;
  }

  /// 模板 bin 是 ASCII 文本，把其中唯一的 64 位摘要换成新值
  static Uint8List _replaceDigest(
    Uint8List bytes,
    String digest, {
    String? expected,
  }) {
    final text = latin1.decode(bytes);
    final pattern = RegExp(
      expected != null ? RegExp.escape(expected) : r'[0-9a-f]{64}',
    );
    final matches = pattern.allMatches(text).toList();
    if (matches.length != 1) {
      throw ApiException('笔记模板中的资源摘要结构无效');
    }
    final updated = text.replaceRange(
      matches.first.start,
      matches.first.end,
      digest,
    );
    return Uint8List.fromList(latin1.encode(updated));
  }

  /// 描述模板是文本格式，但扩展名为 .bin。部分 Windows Git 配置会把其中的
  /// LF 自动转换为 CRLF，导致它的摘要与 router.bin 内记录的摘要不一致。
  static Uint8List _normalizeTemplateLineEndings(Uint8List bytes) {
    final text = latin1.decode(bytes);
    final normalized = text.replaceAll('\r\n', '\n');
    if (normalized == text) return bytes;
    return Uint8List.fromList(latin1.encode(normalized));
  }

  static Map<String, Uint8List> _preparePageTemplates(
    Map<String, Uint8List> templates,
    Uint8List image,
  ) {
    final original = _normalizeTemplateLineEndings(templates[_descriptor]!);
    final originalHash = _sha256Hex(original);
    final descriptor = _replaceDigest(original, _sha256Hex(image));
    final router = _replaceDigest(
      templates[_router]!,
      _sha256Hex(descriptor),
      expected: originalHash,
    );
    return <String, Uint8List>{
      ...templates,
      _descriptor: descriptor,
      _router: router,
    };
  }

  /// 按 NOTE_CANVAS 等比缩放并白边居中，复刻 fitPageToCanvas
  static Future<Uint8List> _renderPage(PdfPage page) async {
    final scale = min(_canvasWidth / page.width, _canvasHeight / page.height);
    final width = (page.width * scale).round().clamp(1, _canvasWidth);
    final height = (page.height * scale).round().clamp(1, _canvasHeight);
    final shot = await page.render(
      width: width.toDouble(),
      height: height.toDouble(),
      format: PdfPageImageFormat.jpeg,
      quality: 90,
      backgroundColor: '#FFFFFF',
    );
    if (shot == null) throw ApiException('PDF 页面渲染失败');

    final decoded = img.decodeImage(shot.bytes);
    if (decoded == null) throw ApiException('PDF 页面图片解码失败');
    final canvas = img.Image(width: _canvasWidth, height: _canvasHeight);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(
      canvas,
      decoded,
      dstX: (_canvasWidth - width) ~/ 2,
      dstY: (_canvasHeight - height) ~/ 2,
    );
    return Uint8List.fromList(img.encodeJpg(canvas, quality: 90));
  }

  /// 图片按原图等比铺到同一套 2880×1800 画布，白边居中。
  static Future<Uint8List> _renderImagePage(NoteImportFile file) async {
    final rendered = await Isolate.run(() => _renderImagePageSync(file.bytes));
    if (rendered == null) {
      throw ApiException('无法识别图片「${file.name}」，请换一张图片重试');
    }
    return rendered;
  }

  /// 解码失败返回 null（异常对象跨 isolate 传递不可靠）。
  static Uint8List? _renderImagePageSync(Uint8List bytes) {
    img.Image? decoded;
    try {
      decoded = img.decodeImage(bytes);
    } catch (_) {
      // image 的探测器对残缺/伪造文件头可能直接抛 RangeError。
      return null;
    }
    if (decoded == null) return null;
    // EXIF 方向先烘焙进像素：后面统一重编码会丢掉 EXIF，手机竖拍会变横。
    final upright = img.bakeOrientation(decoded);
    if (upright.width <= 0 || upright.height <= 0) return null;
    final scale = min(
      _canvasWidth / upright.width,
      _canvasHeight / upright.height,
    );
    final width = (upright.width * scale).round().clamp(1, _canvasWidth);
    final height = (upright.height * scale).round().clamp(1, _canvasHeight);
    final fitted = width == upright.width && height == upright.height
        ? upright
        : img.copyResize(
            upright,
            width: width,
            height: height,
            interpolation: img.Interpolation.cubic,
          );
    final canvas = img.Image(width: _canvasWidth, height: _canvasHeight);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(
      canvas,
      fitted,
      dstX: (_canvasWidth - width) ~/ 2,
      dstY: (_canvasHeight - height) ~/ 2,
    );
    return Uint8List.fromList(img.encodeJpg(canvas, quality: 90));
  }

  /// 仅测试用：把图片铺到笔记画布（同步版）。
  @visibleForTesting
  static Uint8List? renderImagePageForTest(Uint8List bytes) =>
      _renderImagePageSync(bytes);

  static String _timestamp() {
    final n = DateTime.now();
    String p(int v) => v.toString().padLeft(2, '0');
    return '${n.year}-${p(n.month)}-${p(n.day)} '
        '${p(n.hour)}:${p(n.minute)}:${p(n.second)}';
  }

  static void _ensureOk(dynamic data, String message) {
    if (data is Map) {
      final code = data['code'];
      final ok =
          code == null ||
          (code is num ? code.toInt() == 0 : code.toString() == '0');
      if (!ok) throw ApiException('$message：${data['msg'] ?? code}');
    }
  }

  /// 生成自定义 fileId（须 33 位小写字母数字，且含 g-z）
  static String _generateFileId() {
    const chars = '0123456789abcdefghijklmnopqrstuvwxyz';
    final random = Random.secure();
    for (var attempt = 0; attempt < 50; attempt++) {
      final buffer = StringBuffer('h');
      for (var i = 0; i < 32; i++) {
        buffer.write(chars[random.nextInt(chars.length)]);
      }
      final value = buffer.toString();
      if (RegExp(r'[g-z]').hasMatch(value)) return value;
    }
    return 'h${DateTime.now().microsecondsSinceEpoch}'
        .substring(0, 33)
        .padRight(33, '0');
  }

  /// 打开 PDF，失败时给出带文件名的提示。
  static Future<PdfDocument> _openPdf(NoteImportFile file) async {
    try {
      return await PdfDocument.openData(file.bytes);
    } catch (error) {
      throw ApiException('「${file.name}」不是有效的 PDF：$error');
    }
  }

  /// 预检图片文件头：不支持的格式在真正上传前就报错。
  static void _ensureImageReadable(NoteImportFile file) {
    bool readable;
    try {
      readable = img.findDecoderForData(file.bytes) != null;
    } catch (_) {
      readable = false;
    }
    if (!readable) {
      throw ApiException('无法识别图片「${file.name}」，请换一张图片重试');
    }
  }

  /// 把多个 PDF / 图片合并导入成一条云笔记。
  ///
  /// 页面顺序 = 文件顺序；PDF 内部按页展开，图片各占一页。
  static Future<void> importFiles({
    required List<NoteImportFile> files,
    required String noteName,
    required String parentId,
    required void Function(int percent, String text) onProgress,
  }) async {
    final session = SessionManager.instance.session;
    final userId = session.userId;
    if (userId.isEmpty) throw ApiException('无法获取当前用户 ID');
    if (noteName.trim().isEmpty) throw ApiException('请输入笔记名称');
    if (files.isEmpty) throw ApiException('请先选择 PDF 或图片');

    // 先只统计页数：任一文件无法解析时，在还没上传任何资源前就报错。
    onProgress(1, '正在解析文件…');
    final plans = <_FilePlan>[];
    var totalPages = 0;
    for (var index = 0; index < files.length; index++) {
      final file = files[index];
      if (file.isPdf) {
        onProgress(
          1 + (((index + 1) / files.length) * 2).floor(),
          '正在解析文件 ${index + 1}/${files.length}「${file.name}」…',
        );
        final document = await _openPdf(file);
        try {
          final count = document.pagesCount;
          if (count <= 0) throw ApiException('「${file.name}」中没有页面');
          plans.add(_FilePlan.pdf(file, count));
          totalPages += count;
        } finally {
          await document.close();
        }
      } else {
        _ensureImageReadable(file);
        plans.add(_FilePlan.image(file));
        totalPages += 1;
      }
    }

    onProgress(3, '正在加载笔记模板…');
    final templates = await _loadTemplates();

    final uploader = _PageUploader(
      templates: templates,
      fileId: _generateFileId(),
      userId: userId,
      timestamp: _timestamp(),
      totalPages: totalPages,
      onProgress: onProgress,
      startHash: DateTime.now().millisecondsSinceEpoch,
    );

    var pagesDone = 0;
    for (final plan in plans) {
      if (plan.isPdf) {
        final document = await _openPdf(plan.file);
        try {
          for (var index = 0; index < plan.pageCount; index++) {
            final percent = 5 + ((pagesDone / totalPages) * 85).round();
            onProgress(
              percent.clamp(0, 92),
              '正在渲染第 ${pagesDone + 1}/$totalPages 页 · ${plan.file.name}',
            );
            final page = await document.getPage(index + 1);
            Uint8List imageBytes;
            try {
              imageBytes = await _renderPage(page);
            } finally {
              await page.close();
            }
            await uploader.addPage(imageBytes, source: plan.file.name);
            pagesDone++;
          }
        } finally {
          await document.close();
        }
      } else {
        final percent = 5 + ((pagesDone / totalPages) * 85).round();
        onProgress(
          percent.clamp(0, 92),
          '正在处理第 ${pagesDone + 1}/$totalPages 页 · ${plan.file.name}',
        );
        final imageBytes = await _renderImagePage(plan.file);
        await uploader.addPage(imageBytes, source: plan.file.name);
        pagesDone++;
      }
    }

    if (uploader.noteRoot.isEmpty) throw ApiException('没有可上传的页面');

    onProgress(93, '正在保存资源…');
    final resourcesResult = await ApiClient.instance.request(
      '/CloudNotes/api/Resources/AddOrUpdate',
      method: 'POST',
      data: ZyAes.encrypt(jsonEncode(uploader.resources)),
    );
    _ensureOk(resourcesResult, '保存资源失败');

    onProgress(97, '正在保存笔记…');
    final noteResult = await ApiClient.instance.request(
      '/CloudNotes/api/Notes/AddOrUpdate',
      method: 'POST',
      data: ZyAes.encrypt(
        jsonEncode(<String, dynamic>{
          'fileId': uploader.fileId,
          'fileName': noteName.trim(),
          'parentId': parentId.isEmpty ? '0' : parentId,
          'type': '12',
          'fileUrl': uploader.noteRoot,
        }),
      ),
    );
    _ensureOk(noteResult, '保存笔记失败');

    onProgress(100, '导入完成，共 $totalPages 页');
  }
}

/// 文件展开成页后的计划：PDF 记录页数，图片固定一页。
class _FilePlan {
  _FilePlan.pdf(this.file, this.pageCount) : isPdf = true;
  _FilePlan.image(this.file) : isPdf = false, pageCount = 1;

  final NoteImportFile file;
  final bool isPdf;
  final int pageCount;
}

/// 逐页上传并累积 Resources 记录（一条笔记内的页序跨文件连续）。
class _PageUploader {
  _PageUploader({
    required this.templates,
    required this.fileId,
    required this.userId,
    required this.timestamp,
    required this.totalPages,
    required this.onProgress,
    required int startHash,
  }) : _nextHash = startHash;

  final Map<String, Uint8List> templates;
  final String fileId;
  final String userId;
  final String timestamp;
  final int totalPages;
  final void Function(int percent, String text) onProgress;
  final List<Map<String, dynamic>> resources = <Map<String, dynamic>>[];

  int _nextHash;
  int _pagesDone = 0;

  /// 第一条上传成功的资源会带回 OSS 根路径，笔记的 fileUrl 用它。
  String noteRoot = '';

  Future<String> _uploadWithRetry(Future<String> Function() action) async {
    for (var attempt = 1; ; attempt += 1) {
      try {
        return await action();
      } catch (error) {
        final text = error.toString();
        final throttled = text.contains('Throttl') || text.contains('flow control');
        if (!throttled || attempt >= 6) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 1500 * attempt));
      }
    }
  }

  Future<void> addPage(Uint8List imageBytes, {required String source}) async {
    // 必须先加水印再算摘要：descriptor/router 内的 sha256 覆盖的是水印后的
    // 字节，否则笔记打开时校验会对不上。
    final stamped = await WatermarkService.stampJpeg(imageBytes);
    final pageHash = (_nextHash++).toString();
    final pageBase =
        '/storage/emulated/0/Android/data/com.friday.cloudsnote/userNote/'
        '$userId/note/$fileId/$pageHash';
    final pageTemplates = PdfNoteService._preparePageTemplates(
      templates,
      stamped,
    );

    final entries = <({String rel, Uint8List bytes, int type})>[
      for (final rel in PdfNoteService._templateFiles)
        (
          rel: rel,
          bytes: pageTemplates[rel]!,
          type: rel.endsWith('.png') ? 2 : 1,
        ),
      (
        rel: 'res/image/${PdfNoteService._imgFilename}',
        bytes: stamped,
        type: 0,
      ),
    ];

    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final remoteName = entry.type == 0
          ? PdfNoteService._imgFilename
          : entry.rel;
      final url = await _uploadWithRetry(
        () => OssApi.uploadBytes(
          bytes: entry.bytes,
          fileName: '$pageHash/$remoteName',
          userId: userId,
          fc: 'note_v2',
          mime: entry.type == 0
              ? 'image/webp'
              : (entry.rel.endsWith('.png')
                    ? 'image/png'
                    : 'application/octet-stream'),
          nonceInput: fileId,
        ),
      );
      if (noteRoot.isEmpty) {
        final suffix = '$pageHash/$remoteName';
        if (!url.endsWith(suffix)) {
          throw ApiException('上传返回的资源路径无法解析');
        }
        noteRoot = url.substring(0, url.length - suffix.length);
      }
      resources.add(<String, dynamic>{
        'id': '$pageBase/${entry.rel}',
        'fileId': fileId,
        'pageName': pageBase,
        'pageIndex': _pagesDone,
        'md5': PdfNoteService._md5Upper(entry.bytes),
        'resourceType': entry.type,
        'ossImageUrl': url,
        'createTimeStamp': timestamp,
        'updateTimeStamp': timestamp,
        'toBeUploaded': false,
        'wasDeleted': false,
      });
      final percent =
          5 +
          (((_pagesDone + (i + 1) / entries.length) / totalPages) * 85).round();
      onProgress(
        percent.clamp(0, 92),
        '第 ${_pagesDone + 1}/$totalPages 页 · 资源 ${i + 1}/${entries.length} '
        '· $source',
      );
    }
    _pagesDone++;
  }
}

