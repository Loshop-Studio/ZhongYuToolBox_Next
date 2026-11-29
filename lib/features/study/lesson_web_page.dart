import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/mcp/mcp_webview_registry.dart';
import '../../core/storage/session_manager.dart';
import '../../core/web/app_webview_environment.dart';
import '../../core/web/image_preview_bridge.dart';
import '../../core/web/js_bridge.dart';
import '../../core/web/webview_prefs.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/web_view_browser_button.dart';
import 'attachment_opener.dart';

/// 优客畅学（平板端 Web）
///
/// 官方地址形如：
/// `http://ykcx-pad.school.zykj.org/?token=<jwt>&url=<apiHost>#/?entry=study&catalogId=..&courseId=..`
///
/// 章节内容直接用官方页面渲染，视频、互动题、附件都跟官方一致；
/// 不带 catalogId 时打开课程列表首页（`#/`）。
String lessonEntryUrl({int courseId = 0, String catalogId = ''}) {
  final session = SessionManager.instance.session;
  final apiHost = session.apiBaseUrl.isNotEmpty
      ? session.apiBaseUrl
      : AppConfig.defaultApiBaseUrl;
  final base = Uri.parse(AppConfig.lessonPadBase);
  final entry = base.replace(
    queryParameters: {'token': session.token, 'url': apiHost},
    fragment: courseId > 0 && catalogId.isNotEmpty
        ? '/?entry=study&catalogId=${Uri.encodeComponent(catalogId)}&courseId=$courseId'
        : '/',
  );
  return entry.toString();
}

/// 用系统浏览器打开优客畅学页面。
Future<void> openLessonInBrowser(
  BuildContext context, {
  int courseId = 0,
  String catalogId = '',
}) async {
  final uri = Uri.parse(
    lessonEntryUrl(courseId: courseId, catalogId: catalogId),
  );
  final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!opened && context.mounted) {
    showToast(context, '无法打开链接，请检查默认浏览器设置');
  }
}

class LessonWebPage extends StatefulWidget {
  const LessonWebPage({
    super.key,
    this.courseId = 0,
    this.catalogId = '',
    this.title = '',
    this.embedded = false,
  });

  final int courseId;
  final String catalogId;
  final String title;

  /// 嵌在桌面端右栏预览时去掉 Scaffold / AppBar，只保留 webview 正文。
  final bool embedded;

  @override
  State<LessonWebPage> createState() => _LessonWebPageState();
}

class _LessonWebPageState extends State<LessonWebPage> {
  InAppWebViewController? _controller;
  bool _loading = true;
  bool _canGoBack = false;
  String? _error;
  int _reloadKey = 0;

  String get _entryUrl =>
      lessonEntryUrl(courseId: widget.courseId, catalogId: widget.catalogId);

  @override
  Widget build(BuildContext context) {
    final webViewError = AppWebViewEnvironment.initializationError;
    final body = webViewError != null
        ? ErrorView(message: webViewError)
        : Stack(
            children: [
              Positioned.fill(child: _buildWebView()),
              if (_loading)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Colors.white,
                    child: LoadingView(text: '正在加载课程内容…'),
                  ),
                ),
              if (_error != null)
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.white,
                    child: ErrorView(
                      message: _error!,
                      onRetry: () => setState(() {
                        _error = null;
                        _loading = true;
                        _reloadKey++;
                      }),
                    ),
                  ),
                ),
            ],
          );
    if (widget.embedded) return body;
    final title = widget.title.isNotEmpty
        ? widget.title
        : (widget.catalogId.isEmpty ? '优客畅学' : '章节内容');
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: '页面后退',
            onPressed: _canGoBack ? () => _controller?.goBack() : null,
            icon: const Icon(Icons.arrow_back_ios_new, size: 18),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: () => _controller?.reload(),
            icon: const Icon(Icons.refresh),
          ),
          WebViewBrowserButton(
            target: WebViewBrowserTarget.lesson,
            onPressed: () => openLessonInBrowser(
              context,
              courseId: widget.courseId,
              catalogId: widget.catalogId,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: body,
    );
  }

  Widget _buildWebView() {
    return InAppWebView(
      key: ValueKey<int>(_reloadKey),
      webViewEnvironment: AppWebViewEnvironment.instance,
      initialUrlRequest: URLRequest(url: WebUri(_entryUrl)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        supportZoom: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
      ),
      initialUserScripts: UnmodifiableListView<UserScript>([
        UserScript(
          source: legacyBridgeScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
        UserScript(
          source: jsToJavaBridgeScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
        // 课程列表页的封面不参与图片预览，只有进入章节后才注入。
        if (widget.catalogId.isNotEmpty)
          UserScript(
            source: imagePreviewScript,
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          ),
      ]),
      onWebViewCreated: (controller) {
        _controller = controller;
        McpWebViewRegistry.instance.attach(
          controller,
          kind: 'lesson',
          title: widget.title.isNotEmpty
              ? widget.title
              : (widget.catalogId.isEmpty ? '优客畅学' : '章节内容'),
          url: _entryUrl,
        );
        registerAttachmentHandlers(controller, context, 'LessonWeb');
        registerImagePreviewHandler(controller, context, tag: 'LessonWeb');
        registerLessonHandlers(
          controller,
          context,
          onUnsupported: (label) => showToast(context, '$label将在后续版本提供'),
        );
      },
      onLoadStop: (controller, url) async {
        McpWebViewRegistry.instance.markLoaded(controller, url: url);
        final canGoBack = await controller.canGoBack();
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = null;
          _canGoBack = canGoBack;
        });
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame != true) return;
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = '页面加载失败：${error.description}';
        });
      },
      onReceivedHttpError: (controller, request, response) {
        if (request.isForMainFrame != true) return;
        final status = response.statusCode ?? 0;
        if (status < 400) return;
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = '页面加载失败（HTTP $status）';
        });
      },
    );
  }
}
