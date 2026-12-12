import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/mcp/mcp_webview_registry.dart';
import '../../core/storage/session_manager.dart';
import '../../core/web/app_webview_environment.dart';
import '../../core/web/image_preview_bridge.dart';
import '../../core/web/js_bridge.dart';
import '../../shared/widgets/common.dart';
import 'attachment_opener.dart';

/// 官方专栏文章页地址（webview 内打开）。
///
/// 供文章整页、桌面端右侧预览栏共用。
String articleEntryUrl(int pageId) {
  final session = SessionManager.instance.session;
  final webServer = session.webServer.isNotEmpty
      ? session.webServer
      : 'http://sxz.school.zykj.org';
  final apiHost = session.apiBaseUrl.isNotEmpty
      ? session.apiBaseUrl
      : AppConfig.defaultApiBaseUrl;
  final base = webServer.replaceAll(RegExp(r'/+$'), '');
  final entry = Uri.parse(
    '$base/navPage.html',
  ).replace(queryParameters: {'apiHost': apiHost, 'apiToken': session.token});
  return '$entry#/ArticlePage?id=$pageId';
}

/// 用系统浏览器打开文章。
Future<void> openArticleInBrowser(BuildContext context, int pageId) async {
  final uri = Uri.tryParse(articleEntryUrl(pageId));
  if (uri == null) {
    if (context.mounted) showToast(context, '链接地址无效');
    return;
  }
  final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!opened && context.mounted) {
    showToast(context, '无法打开链接，请检查默认浏览器设置');
  }
}

/// 文章 webview 正文（不含 AppBar）。
///
/// 移动端由 [ArticlePage] 套一层 Scaffold，桌面端学习页把它嵌在右侧预览栏。
class ArticleWebView extends StatefulWidget {
  const ArticleWebView({
    super.key,
    required this.pageId,
    this.colId = 0,
    this.colName = '',
  });

  final int pageId;
  final int colId;
  final String colName;

  @override
  State<ArticleWebView> createState() => _ArticleWebViewState();
}

class _ArticleWebViewState extends State<ArticleWebView> {
  bool _loading = true;
  bool _openingComments = false;
  String? _error;
  int _reloadKey = 0;

  String get _entryUrl => articleEntryUrl(widget.pageId);

  @override
  Widget build(BuildContext context) {
    final webViewError = AppWebViewEnvironment.initializationError;
    if (webViewError != null) {
      if (const bool.fromEnvironment('WIN7_BUILD')) {
        return Center(
          child: OutlinedButton(
            onPressed: () => openArticleInBrowser(context, widget.pageId),
            child: const Text('在系统浏览器打开文章'),
          ),
        );
      }
      return ErrorView(message: webViewError);
    }
    return Stack(
      children: [
        Positioned.fill(child: _buildWebView()),
        if (_loading)
          const Positioned.fill(
            child: ColoredBox(
              color: Colors.white,
              child: LoadingView(text: '正在加载文章…'),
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
        supportZoom: false,
        mediaPlaybackRequiresUserGesture: false,
        transparentBackground: false,
      ),
      initialUserScripts: UnmodifiableListView<UserScript>([
        UserScript(
          source: jsToJavaBridgeScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
        UserScript(
          source: imagePreviewScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
        // 专栏里的 <video> 换成官方附件卡片，点击走 open_file → 原生播放
        UserScript(
          source: columnVideoReplaceScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
        ),
        // 隐藏官方自带的顶栏（标题 / 作者 / 返回箭头）和底栏（更新时间 / 互动按钮），
        // 顶栏改由原生 AppBar 接管。
        UserScript(
          source: columnHideOfficialChromeScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
        UserScript(
          source: columnCommentTakeoverScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
      ]),
      onWebViewCreated: (controller) {
        registerAttachmentHandlers(controller, context, 'ArticlePage');
        registerImagePreviewHandler(controller, context, tag: 'ArticlePage');
        McpWebViewRegistry.instance.attach(
          controller,
          kind: 'article',
          title: '专栏文章',
          url: _entryUrl,
        );
        controller.addJavaScriptHandler(
          handlerName: 'open_article_comments',
          callback: (_) async {
            if (_openingComments || !mounted) return null;
            _openingComments = true;
            try {
              await context.push('/article/${widget.pageId}/comments');
            } finally {
              _openingComments = false;
            }
            return null;
          },
        );
      },
      onConsoleMessage: (controller, message) {
        if (!message.message.contains('JsToJava')) return;
        debugPrint('[ArticlePage][js] ${message.message}');
      },
      onLoadStop: (controller, url) async {
        McpWebViewRegistry.instance.markLoaded(controller, url: url);
        // 兜底再跑一次：异步渲染出来的 video 也要换成附件卡片
        await controller.evaluateJavascript(source: columnVideoReplaceScript);
        // 兜底隐藏官方顶栏 / 底栏（SPA 可能晚于首次渲染才插入）
        await controller.evaluateJavascript(
          source: columnHideOfficialChromeScript,
        );
        // 接管网页评论入口，统一进入 Flutter 评论页
        await controller.evaluateJavascript(
          source: columnCommentTakeoverScript,
        );
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = null;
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
