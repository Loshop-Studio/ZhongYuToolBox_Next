import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/util/file_saver.dart';
import '../../core/util/urls.dart';
import '../../data/models/teacher_share.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/image_preview.dart';

/// 打开一条「教师分享」内容的统一入口。
///
/// 官方把分享内容分成三类，处理方式也分三类：
///
/// 1. **云笔记**（type 1 / 12）：按页拉 Resources 后预览（见 `teacher_share_note_page.dart`）；
/// 2. **微课**（type 11，`.zip`）：随身答/画板那套 sketch 板式录制包，
///    点开即交给 `BoardZipViewer`（项目里的画板渲染/回放组件）；
/// 3. **源文件**（type 3/4/5/6/7/8/9/10）：
///    - office 先在 OSS 上找同名 `.pdf`（官方也是这样），没有再走
///      `OfficeConvertToPdf` 转换服务；
///    - PDF / 图片 / 视频 / 音频 / 文本各自交给已有的预览页。
Future<void> openTeacherShareFile(
  BuildContext context,
  TeacherShareFile file,
) async {
  if (file.isFolder) {
    showToast(context, '文件夹需要先进入');
    return;
  }
  switch (file.kind) {
    case ShareFileKind.note:
    case ShareFileKind.newNote:
      await context.push(
        '/teacher-share/note?fileId=${Uri.encodeQueryComponent(file.fileId)}'
        '&ownerId=${file.ownerId}'
        '&name=${Uri.encodeQueryComponent(file.fileName)}',
      );
      return;
    case ShareFileKind.microClass:
      // 微课 = 随身答/画板那套 sketch 板式录制包，交给 BoardZipViewer 渲染/回放，
      // 不要走云笔记的本地页面渲染器。
      await context.push(
        '/teacher-share/micro?url=${Uri.encodeQueryComponent(file.absoluteUrl)}'
        '&name=${Uri.encodeQueryComponent(file.fileName)}',
      );
      return;
    case ShareFileKind.pdf:
      await context.push(
        '/file/pdf?url=${Uri.encodeQueryComponent(file.absoluteUrl)}'
        '&name=${Uri.encodeQueryComponent(file.fileName)}',
      );
      return;
    case ShareFileKind.ppt:
      // 原生 .pptx 直接走内置 PPT 渲染；老 .ppt 先转成 PDF 再预览。
      if (file.extension == 'pptx') {
        await context.push(
          '/file/pptx?url=${Uri.encodeQueryComponent(file.absoluteUrl)}'
          '&name=${Uri.encodeQueryComponent(file.fileName)}',
        );
        return;
      }
      await _openOfficeAsPdf(context, file);
      return;
    case ShareFileKind.word:
    case ShareFileKind.excel:
      await _openOfficeAsPdf(context, file);
      return;
    case ShareFileKind.text:
      await context.push(
        '/file/web?url=${Uri.encodeQueryComponent(file.absoluteUrl)}'
        '&name=${Uri.encodeQueryComponent(file.fileName)}',
      );
      return;
    case ShareFileKind.picture:
      await showImagePreview(
        context,
        url: imageDisplayUrl(file.absoluteUrl),
        name: file.fileName,
      );
      return;
    case ShareFileKind.video:
      await context.push(
        '/lesson/video?url=${Uri.encodeQueryComponent(file.absoluteUrl)}'
        '&name=${Uri.encodeQueryComponent(file.fileName)}',
      );
      return;
    case ShareFileKind.audio:
      await context.push(
        '/lesson/audio?url=${Uri.encodeQueryComponent(file.absoluteUrl)}'
        '&name=${Uri.encodeQueryComponent(file.fileName)}',
      );
      return;
    case ShareFileKind.folder:
      return;
    case ShareFileKind.page:
    case ShareFileKind.unknown:
      await context.push(
        '/lesson/viewer?kind=file'
        '&url=${Uri.encodeQueryComponent(file.absoluteUrl)}'
        '&name=${Uri.encodeQueryComponent(file.fileName)}',
      );
      return;
  }
}

/// 保存一条分享内容到本地。云笔记没有直接下载地址，返回 null。
Future<String?> downloadTeacherShareFile(TeacherShareFile file) async {
  final url = file.absoluteUrl;
  if (url.isEmpty) return null;
  final response = await Dio().get<List<int>>(
    imageDisplayUrl(url),
    options: Options(
      responseType: ResponseType.bytes,
      validateStatus: (_) => true,
    ),
  );
  final data = response.data;
  if (data == null || data.isEmpty) throw ApiException('文件为空或无法读取');
  final name = file.fileName.isEmpty ? '分享文件' : file.fileName;
  return FileSaver.save(name, Uint8List.fromList(data));
}

/// Word / Excel / 旧版 PPT：优先用 OSS 上同目录的转换 PDF。
Future<void> _openOfficeAsPdf(
  BuildContext context,
  TeacherShareFile file,
) async {
  String? pdfUrl;
  try {
    pdfUrl = await _withProgress(
      context,
      '正在准备 PDF…',
      () => _resolveOfficePdf(file),
    );
  } catch (error) {
    debugPrint('[openTeacherShareFile] office convert failed: $error');
  }
  if (!context.mounted) return;
  if (pdfUrl == null) {
    showToast(context, '暂时无法转换该文件，请下载后查看');
    await context.push(
      '/lesson/viewer?kind=file'
      '&url=${Uri.encodeQueryComponent(file.absoluteUrl)}'
      '&name=${Uri.encodeQueryComponent(file.fileName)}',
    );
    return;
  }
  final name = file.fileName.contains('.')
      ? '${file.fileName.substring(0, file.fileName.lastIndexOf('.'))}.pdf'
      : '${file.fileName}.pdf';
  await context.push(
    '/file/pdf?url=${Uri.encodeQueryComponent(pdfUrl)}'
    '&name=${Uri.encodeQueryComponent(name)}',
  );
}

/// 官方逻辑：OSS 上的 `<同名>.pdf` 优先；不存在时调用
/// `http://sfs.zykj.org:8085/OfficeConvertToPdf/Convert?pptUrl=<源文件>`，
/// 转换成功后再取同一个 `<同名>.pdf`。
Future<String?> _resolveOfficePdf(TeacherShareFile file) async {
  final candidate = file.convertedPdfUrl;
  if (candidate == null) return null;
  if (await _remoteFileExists(candidate)) return candidate;

  final source = file.absoluteUrl;
  if (source.isEmpty) return null;
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 120),
      validateStatus: (_) => true,
    ),
  );
  final endpoint =
      'http://sfs.zykj.org:8085/OfficeConvertToPdf/Convert'
      '?pptUrl=${Uri.encodeQueryComponent(source)}';
  final response = await dio.get<dynamic>(endpoint);
  final data = response.data;
  final success =
      data is Map && (data['Success'] == true || data['success'] == true);
  if (!success) return null;
  return await _remoteFileExists(candidate) ? candidate : null;
}

Future<bool> _remoteFileExists(String url) async {
  try {
    final response = await Dio().head<dynamic>(
      imageDisplayUrl(url),
      options: Options(validateStatus: (_) => true),
    );
    final status = response.statusCode ?? 0;
    return status >= 200 && status < 400;
  } catch (_) {
    return false;
  }
}

/// 弹一个不可取消的进度对话框，任务结束自动关闭。
Future<T> _withProgress<T>(
  BuildContext context,
  String message,
  Future<T> Function() task,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(width: 16),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    ),
  );
  try {
    return await task();
  } finally {
    if (navigator.canPop()) navigator.pop();
  }
}
