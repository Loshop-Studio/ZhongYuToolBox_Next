import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:go_router/go_router.dart';

import '../../core/html/column_content.dart';
import '../../core/network/api_exception.dart';
import '../../core/util/file_saver.dart';
import '../../core/util/urls.dart';
import '../../data/models/quiz.dart';
import '../../shared/widgets/image_preview.dart';

/// 附件统一分发：
/// - `.pdf`   → 原生 PDF 预览
/// - `.pptx`  → App 内 PPT 预览（内置 pptx 渲染引擎）
/// - `.html`  → 内置浏览器直接打开
/// - 视频     → 内嵌播放器
/// - 其它     → App 内文件信息页（下载，不再自动跳浏览器）
///
/// 入参既可能是网页 `window.JsToJava.open_file(url)` 的裸地址，
/// 也可能是文章里的 `zyattachment://open?...` 包装链接。
void openAttachment(BuildContext context, String rawUrl, {String? forceKind}) {
  final raw = rawUrl.trim();
  if (raw.isEmpty) {
    debugPrint('[openAttachment] 参数为空，忽略');
    return;
  }

  final link = ColumnContentProcessor.parseUri(raw);
  final url = (link != null && link.url.isNotEmpty) ? link.url : raw;
  final declaredKind = (forceKind != null && forceKind.isNotEmpty)
      ? forceKind
      : (link?.kind ?? '');
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  final name = link != null && link.name.isNotEmpty
      ? link.name
      : _fileNameOf(url);
  debugPrint(
    '[openAttachment] raw=$raw\n'
    '  url=$url\n'
    '  kind=${declaredKind.isEmpty ? "(按后缀判断)" : declaredKind} '
    'path=$path name=$name',
  );

  if (declaredKind == 'pdf' || path.endsWith('.pdf')) {
    debugPrint('[openAttachment] -> PDF 原生预览页');
    context.push(
      '/file/pdf?url=${Uri.encodeQueryComponent(url)}'
      '&name=${Uri.encodeQueryComponent(name)}',
    );
    return;
  }
  if (declaredKind == 'ppt' ||
      declaredKind == 'pptx' ||
      path.endsWith('.pptx') ||
      path.endsWith('.ppt')) {
    debugPrint('[openAttachment] -> PPT 预览页');
    context.push(
      '/file/pptx?url=${Uri.encodeQueryComponent(url)}'
      '&name=${Uri.encodeQueryComponent(name)}',
    );
    return;
  }
  if (declaredKind == 'html' ||
      path.endsWith('.html') ||
      path.endsWith('.htm')) {
    debugPrint('[openAttachment] -> HTML 内置浏览器');
    context.push(
      '/file/web?url=${Uri.encodeQueryComponent(url)}'
      '&name=${Uri.encodeQueryComponent(name)}',
    );
    return;
  }
  if (declaredKind == 'image' ||
      path.endsWith('.png') ||
      path.endsWith('.jpg') ||
      path.endsWith('.jpeg') ||
      path.endsWith('.gif') ||
      path.endsWith('.webp') ||
      path.endsWith('.bmp')) {
    debugPrint('[openAttachment] -> 通用图片预览');
    unawaited(showImagePreview(context, url: url, name: name));
    return;
  }
  if (declaredKind == 'video' ||
      path.endsWith('.mp4') ||
      path.endsWith('.m3u8') ||
      path.endsWith('.mov')) {
    debugPrint('[openAttachment] -> 原生视频播放器');
    context.push(
      '/lesson/video?url=${Uri.encodeQueryComponent(url)}'
      '&name=${Uri.encodeQueryComponent(name)}',
    );
    return;
  }
  if (declaredKind == 'audio' ||
      path.endsWith('.mp3') ||
      path.endsWith('.m4a') ||
      path.endsWith('.wav') ||
      path.endsWith('.aac') ||
      path.endsWith('.ogg') ||
      path.endsWith('.flac')) {
    debugPrint('[openAttachment] -> 原生音频预览页');
    context.push(
      '/lesson/audio?url=${Uri.encodeQueryComponent(url)}'
      '&name=${Uri.encodeQueryComponent(name)}',
    );
    return;
  }
  debugPrint('[openAttachment] -> 未知文件下载页');
  context.push(
    '/lesson/viewer?kind=file'
    '&url=${Uri.encodeQueryComponent(url)}'
    '&name=${Uri.encodeQueryComponent(name)}',
  );
}

/// 给 WebView 注册 JS 桥的接收端。
///
/// 官方页面按类型分发调用（`open_html` / `open_pdf` / `open_video` / `open_file`），
/// 必须逐个注册同名 handler，否则 JS 侧调用到未注册的名字会抛异常，
/// 页面上的 fallback 分支也不会执行。
void registerAttachmentHandlers(
  InAppWebViewController controller,
  BuildContext context,
  String tag,
) {
  const handlers = <String, String?>{
    'open_file': null,
    'open_html': 'html',
    'open_pdf': 'pdf',
    'open_ppt': 'ppt',
    'open_video': 'video',
    'open_audio': 'audio',
  };
  for (final entry in handlers.entries) {
    controller.addJavaScriptHandler(
      handlerName: entry.key,
      callback: (args) {
        debugPrint('[$tag] JsToJava.${entry.key} args=$args');
        if (args.isEmpty) return null;
        openAttachment(context, args.first.toString(), forceKind: entry.value);
        return null;
      },
    );
  }
}

/// 优客畅学（平板端 Web）的旧式桥 handler。
///
/// 页面通过 `window.flutter_inappwebview._callHandler(name, func, JSON.stringify(args))`
/// 调用这些名字，其中视频/附件复用统一分发，
/// `exercise` / `exercise_view` / `exercise_statistic` 进入原生习题页。
void registerLessonHandlers(
  InAppWebViewController controller,
  BuildContext context, {
  required void Function(String label) onUnsupported,
}) {
  void reg(String name, void Function(List<dynamic> args) onArgs) {
    controller.addJavaScriptHandler(
      handlerName: name,
      callback: (args) {
        debugPrint('[LessonWeb] $name args=$args');
        onArgs(args);
        return null;
      },
    );
  }

  reg('video_play', (args) {
    final url = args.isNotEmpty ? args.first.toString() : '';
    if (url.isEmpty) return;
    openAttachment(context, url, forceKind: 'video');
  });

  reg('micro_play', (args) {
    final url = args.isNotEmpty ? args.first.toString() : '';
    if (url.isEmpty) return;
    openAttachment(context, url, forceKind: 'video');
  });

  /// 页面里的参数顺序：`[courseId, catalogId, groupId, status]`。
  void openExercise(
    List<dynamic> args, {
    required bool forceView,
    bool statistic = false,
  }) {
    if (args.length < 3) {
      onUnsupported('习题');
      return;
    }
    final courseId = _asInt(args[0]);
    final catalogId = _asInt(args[1]);
    final groupId = _asInt(args[2]);
    if (courseId <= 0 || catalogId <= 0 || groupId <= 0) {
      onUnsupported('习题');
      return;
    }
    // status=2 表示已经做完；exercise_view 是作者视角的只读入口。
    final status = args.length > 3 ? _asInt(args[3]) : null;
    final review = forceView || status == 2;
    final location =
        '/lesson/quiz?courseId=$courseId&catalogId=$catalogId'
        '&groupId=$groupId&mode=${review ? 'view' : 'do'}'
        '${statistic ? '&statistic=1' : ''}';
    unawaited(
      context.push<void>(
        location,
        extra: (QuizCompletion completion) {
          // 完成后同步官方页面的按钮状态：立即做题 → 查看习题 + 正确率。
          unawaited(_updateExerciseInWebView(controller, completion));
        },
      ),
    );
  }

  reg('exercise', (args) => openExercise(args, forceView: false));
  reg('exercise_view', (args) => openExercise(args, forceView: true));
  reg(
    'exercise_statistic',
    (args) => openExercise(args, forceView: true, statistic: true),
  );
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

/// 调用官方页面里的 `window.updateExercise(...)`。
///
/// 参数必须是 JSON 字符串（页面内部会 `JSON.parse`），
/// 例如 `{"groupId":2651,"progress":19,"status":2}`。
Future<void> _updateExerciseInWebView(
  InAppWebViewController controller,
  QuizCompletion completion,
) async {
  final payload = jsonEncode(<String, dynamic>{
    'groupId': completion.groupId,
    'progress': completion.progress,
    'status': completion.status,
  });
  try {
    await controller.evaluateJavascript(
      source:
          'window.updateExercise && window.updateExercise(${jsonEncode(payload)})',
    );
  } catch (e) {
    debugPrint('[LessonWeb] updateExercise failed: $e');
  }
}

String _fileNameOf(String url) {
  final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
  return segments.isEmpty ? '附件' : segments.last;
}

/// 下载附件到本地（PDF 预览页与附件查看器共用），返回保存路径
Future<String?> downloadAttachment(String rawUrl, String name) async {
  final displayUrl = imageDisplayUrl(absoluteOssUrl(rawUrl));
  final response = await Dio().get<dynamic>(
    displayUrl,
    options: Options(
      responseType: ResponseType.bytes,
      validateStatus: (_) => true,
    ),
  );
  final data = response.data;
  if (data is! List<int> || data.isEmpty) {
    throw ApiException('附件为空或无法读取');
  }
  final fileName = name.isNotEmpty ? name : _fileNameOf(displayUrl);
  return FileSaver.save(fileName, Uint8List.fromList(data));
}
