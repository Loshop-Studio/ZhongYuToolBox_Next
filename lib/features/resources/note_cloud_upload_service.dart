import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pointycastle/export.dart' as pc;

import '../../core/crypto/zy_aes.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/storage/session_manager.dart';
import '../../data/api/note_api.dart';
import '../../data/api/oss_api.dart';
import '../note_editor/mdb/note_mdb_exporter.dart';
import '../note_editor/note_editor_controller.dart';

/// Uploads a local cloud-note directory (the ObjectBox mdb layout) and
/// registers it through the same resources/notes APIs used by PDF import.
///
/// Local editing and [NoteMdbExporter] never depend on the network; the FAB
/// "新建笔记" flow uses this service only when the user publishes the note.
class NoteCloudUploadService {
  NoteCloudUploadService._();

  static const String _noteRootPrefix =
      '/storage/emulated/0/Android/data/com.friday.cloudsnote/userNote';

  static Future<void> upload({
    required String notePath,
    required String noteName,
    required String parentId,
    required void Function(int percent, String text) onProgress,
  }) async {
    final trimmedName = noteName.trim();
    if (trimmedName.isEmpty) throw ApiException('笔记名称不能为空');
    final userId = SessionManager.instance.session.userId;
    if (userId.isEmpty) throw ApiException('无法获取当前用户 ID');
    final noteDir = Directory(notePath);
    if (!await noteDir.exists()) throw ApiException('本地笔记目录不存在');
    final fileId = noteDir.path
        .split(RegExp(r'[\\/]'))
        .where((part) => part.isNotEmpty)
        .last;
    if (fileId.isEmpty) throw ApiException('无法解析笔记 ID');

    onProgress(1, '正在读取本地页面…');
    final pages = await _readPages(noteDir);
    if (pages.isEmpty) throw ApiException('笔记中没有可上传的页面');

    final timestamp = _timestamp();
    final noteBase = '$_noteRootPrefix/$userId/note/$fileId';
    final resourceList = <Map<String, dynamic>>[];
    var noteRoot = '';
    var done = 0;
    final total = pages.fold<int>(0, (sum, page) => sum + page.files.length);
    final totalBytes = pages.fold<int>(
      0,
      (sum, page) =>
          sum + page.files.fold<int>(0, (acc, file) => acc + file.bytes.length),
    );
    var uploadedBytes = 0;

    for (final page in pages) {
      for (final file in page.files) {
        final relative = '${page.versionId}/${file.relativePath}';
        final url = await OssApi.uploadBytes(
          bytes: file.bytes,
          fileName: relative,
          userId: userId,
          fc: 'note_v2',
          mime: _mimeOf(file.relativePath),
          nonceInput: fileId,
          // 按字节推进，避免整页传完才跳一次百分比。
          onProgress: (sent, chunkTotal) {
            final fraction = chunkTotal <= 0
                ? 0.0
                : (sent / chunkTotal).clamp(0.0, 1.0);
            final overall = totalBytes == 0
                ? 0.0
                : (uploadedBytes + fraction * file.bytes.length) / totalBytes;
            onProgress(
              (1 + overall * 88).round().clamp(1, 89),
              '上传中 ${done + 1}/$total',
            );
          },
        );
        if (noteRoot.isEmpty) {
          final suffix = '/$relative';
          if (!url.endsWith(suffix)) {
            throw ApiException('上传返回的资源路径无法解析');
          }
          noteRoot = url.substring(0, url.length - suffix.length);
        }
        resourceList.add(<String, dynamic>{
          'id': '$noteBase/$relative',
          'fileId': fileId,
          'pageName': '$noteBase/${page.versionId}',
          'pageIndex': page.pageIndex,
          'md5': _md5Upper(file.bytes),
          'resourceType': _resourceType(file.relativePath),
          'ossImageUrl': url,
          'createTimeStamp': timestamp,
          'updateTimeStamp': timestamp,
          'toBeUploaded': false,
          'wasDeleted': false,
        });
        done++;
        uploadedBytes += file.bytes.length;
        onProgress(
          totalBytes == 0
              ? 89
              : (1 + uploadedBytes / totalBytes * 88).round().clamp(1, 89),
          '上传中 $done/$total',
        );
      }
    }

    if (noteRoot.isEmpty) throw ApiException('没有可上传的资源');
    onProgress(93, '正在保存资源…');
    final resourcesResult = await ApiClient.instance.request(
      '/CloudNotes/api/Resources/AddOrUpdate',
      method: 'POST',
      data: ZyAes.encrypt(jsonEncode(resourceList)),
    );
    _ensureOk(resourcesResult, '保存资源失败');

    onProgress(97, '正在保存笔记…');
    final noteResult = await ApiClient.instance.request(
      '/CloudNotes/api/Notes/AddOrUpdate',
      method: 'POST',
      data: ZyAes.encrypt(
        jsonEncode(<String, dynamic>{
          'fileId': fileId,
          'fileName': trimmedName,
          'parentId': parentId.isEmpty ? '0' : parentId,
          'type': '12',
          'fileUrl': noteRoot,
        }),
      ),
    );
    _ensureOk(noteResult, '保存笔记失败');
    onProgress(100, '上传完成');
  }

  /// Creates a local blank mdb note that can be opened by the editor.
  static Future<NoteMdbSaveResult> createLocalDraft() async {
    return NoteMdbExporter.save(
      pages: NoteEditorController().pages,
      fileId: NoteApi.generateFileId(),
    );
  }

  static Future<List<_UploadPage>> _readPages(Directory noteDir) async {
    final pageIndices = <String, int>{};
    final indexFile = File(
      '${noteDir.path}${Platform.pathSeparator}'
      '.cloud_note_resource_index.json',
    );
    if (await indexFile.exists()) {
      try {
        final json = jsonDecode(await indexFile.readAsString());
        if (json is Map && json['pages'] is List) {
          for (final item in json['pages'] as List) {
            if (item is Map) {
              final versionId = (item['versionId'] ?? '').toString();
              final pageIndex = (item['pageIndex'] as num?)?.toInt();
              if (versionId.isNotEmpty && pageIndex != null) {
                pageIndices[versionId] = pageIndex;
              }
            }
          }
        }
      } catch (_) {
        // Fall back to sorted version directories below.
      }
    }

    final versions = <Directory>[];
    await for (final entry in noteDir.list()) {
      if (entry is Directory) {
        final name = entry.path.split(Platform.pathSeparator).last;
        if (RegExp(r'^\d+$').hasMatch(name)) versions.add(entry);
      }
    }
    versions.sort(
      (a, b) => a.path
          .split(Platform.pathSeparator)
          .last
          .compareTo(b.path.split(Platform.pathSeparator).last),
    );

    final result = <_UploadPage>[];
    var fallbackIndex = pageIndices.isEmpty
        ? 0
        : pageIndices.values.reduce((a, b) => a > b ? a : b) + 1;
    for (final version in versions) {
      final versionId = version.path.split(Platform.pathSeparator).last;
      final files = <_UploadFile>[];
      await for (final entity in version.list(recursive: true)) {
        if (entity is! File) continue;
        final relative = entity.path
            .substring(version.path.length)
            .replaceAll('\\', '/')
            .replaceFirst(RegExp(r'^/+'), '');
        if (relative.isEmpty) continue;
        if (relative.toLowerCase().endsWith('/lock.mdb') ||
            relative.toLowerCase() == 'page_mdb/lock.mdb') {
          continue;
        }
        files.add(
          _UploadFile(
            relativePath: relative,
            bytes: await entity.readAsBytes(),
          ),
        );
      }
      if (files.isEmpty) continue;
      result.add(
        _UploadPage(
          versionId: versionId,
          pageIndex: pageIndices[versionId] ?? fallbackIndex++,
          files: files,
        ),
      );
    }
    return result;
  }

  static int _resourceType(String relativePath) {
    final lower = relativePath.replaceAll('\\', '/').toLowerCase();
    if (lower.endsWith('/screenshot.png') || lower == 'screenshot.png') {
      return 2;
    }
    if (lower.contains('/res/image/') || lower.startsWith('res/image/')) {
      return 0;
    }
    return 1;
  }

  static String _mimeOf(String relativePath) {
    final lower = relativePath.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'application/octet-stream';
  }

  static String _md5Upper(Uint8List bytes) {
    final digest = pc.Digest('MD5').process(bytes);
    return digest
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
  }

  static String _timestamp() {
    final now = DateTime.now();
    String p(int value) => value.toString().padLeft(2, '0');
    return '${now.year}-${p(now.month)}-${p(now.day)} '
        '${p(now.hour)}:${p(now.minute)}:${p(now.second)}';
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
}

class _UploadPage {
  _UploadPage({
    required this.versionId,
    required this.pageIndex,
    required this.files,
  });

  final String versionId;
  final int pageIndex;
  final List<_UploadFile> files;
}

class _UploadFile {
  _UploadFile({required this.relativePath, required this.bytes});

  final String relativePath;
  final Uint8List bytes;
}
