import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/mcp/mcp_webview_registry.dart';
import '../../core/network/api_exception.dart';
import '../../core/web/app_webview_environment.dart';
import '../../data/api/net_read_api.dart';
import '../../shared/widgets/common.dart';

/// 入口地址的获取方式：正常走 [NetReadApi.getDnUrl]，测试可注入假实现。
typedef NetReadEntryLoader = Future<String> Function();

/// 网阅联考（东泥）。
///
/// 页面本身不渲染考试列表：先调 `GetDnUrl` 换一个带 JWT 的免登录地址，
/// 再用 WebView 打开官方移动端。入口地址里的 token 会过期，所以加载失败时
/// 重试是「重新取地址」，而不是刷新刚才那个失效链接。
class NetReadPage extends StatefulWidget {
  const NetReadPage({super.key, this.loadEntry});

  /// 取入口地址；为空时使用 [NetReadApi.getDnUrl]。
  final NetReadEntryLoader? loadEntry;

  @override
  State<NetReadPage> createState() => _NetReadPageState();
}

class _NetReadPageState extends State<NetReadPage> {
  InAppWebViewController? _controller;

  /// 正在向服务端请求入口地址。
  bool _fetching = true;

  /// 入口地址获取失败（含地址格式不合法）。
  String? _entryError;

  /// WebView 打开网页失败。
  String? _pageError;

  String _url = '';
  bool _pageLoading = false;
  bool _canGoBack = false;
  int _webViewKey = 0;

  NetReadEntryLoader get _loader => widget.loadEntry ?? NetReadApi.getDnUrl;

  @override
  void initState() {
    super.initState();
    _loadEntry();
  }

  Future<void> _loadEntry() async {
    setState(() {
      _fetching = true;
      _entryError = null;
      _pageError = null;
    });
    try {
      final url = await _loader();
      if (!mounted) return;
      final uri = Uri.tryParse(url);
      if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
        setState(() {
          _fetching = false;
          _entryError = '网阅联考入口地址无效：$url';
        });
        return;
      }
      setState(() {
        _fetching = false;
        _url = url;
        _pageError = null;
        _pageLoading = true;
        _canGoBack = false;
        _webViewKey++;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _fetching = false;
        _entryError = errorText(error);
      });
    }
  }

  /// 刷新：地址还没拿到或上一次失败时重新取，正常时只重载当前网页。
  void _reload() {
    if (_fetching) return;
    if (_url.isEmpty || _entryError != null || _pageError != null) {
      _loadEntry();
      return;
    }
    setState(() => _pageLoading = true);
    _controller?.reload();
  }

  Future<void> _openInBrowser() async {
    final uri = Uri.tryParse(_url);
    if (uri == null) return;
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) showToast(context, '无法打开系统浏览器');
  }

  @override
  Widget build(BuildContext context) {
    final webViewError = AppWebViewEnvironment.initializationError;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('网阅联考'),
        actions: [
          IconButton(
            tooltip: '页面后退',
            onPressed: _canGoBack ? () => _controller?.goBack() : null,
            icon: const Icon(Icons.arrow_back_ios_new, size: 18),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _fetching ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
          if (_url.isNotEmpty && _entryError == null)
            IconButton(
              tooltip: '浏览器打开',
              onPressed: _openInBrowser,
              icon: const Icon(Icons.open_in_browser),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: _buildBody(webViewError),
    );
  }

  Widget _buildBody(String? webViewError) {
    if (webViewError != null) return ErrorView(message: webViewError);
    if (_fetching) return const LoadingView(text: '正在获取网阅联考入口…');
    if (_entryError != null) {
      return ErrorView(message: _entryError!, onRetry: _loadEntry);
    }

    final overlayColor = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      children: [
        Positioned.fill(child: _buildWebView()),
        if (_pageLoading)
          Positioned.fill(
            child: ColoredBox(
              color: overlayColor,
              child: const LoadingView(text: '正在打开网阅联考…'),
            ),
          ),
        if (_pageError != null)
          Positioned.fill(
            child: ColoredBox(
              color: overlayColor,
              child: ErrorView(message: _pageError!, onRetry: _loadEntry),
            ),
          ),
      ],
    );
  }

  Widget _buildWebView() {
    return InAppWebView(
      key: ValueKey<int>(_webViewKey),
      webViewEnvironment: AppWebViewEnvironment.instance,
      initialUrlRequest: URLRequest(url: WebUri(_url)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        supportZoom: true,
        mediaPlaybackRequiresUserGesture: false,
        transparentBackground: false,
      ),
      onWebViewCreated: (controller) {
        _controller = controller;
        McpWebViewRegistry.instance.attach(
          controller,
          kind: 'net-read',
          title: '网阅联考',
          url: _url,
        );
      },
      onLoadStop: (controller, url) async {
        McpWebViewRegistry.instance.markLoaded(controller, url: url);
        final canGoBack = await controller.canGoBack();
        if (!mounted) return;
        setState(() {
          _pageLoading = false;
          _pageError = null;
          _canGoBack = canGoBack;
        });
      },
      onUpdateVisitedHistory: (controller, url, isReload) async {
        final canGoBack = await controller.canGoBack();
        if (!mounted) return;
        setState(() => _canGoBack = canGoBack);
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame != true) return;
        if (!mounted) return;
        setState(() {
          _pageLoading = false;
          _pageError = '页面加载失败：${error.description}';
        });
      },
      onReceivedHttpError: (controller, request, response) {
        if (request.isForMainFrame != true) return;
        final status = response.statusCode ?? 0;
        if (status < 400) return;
        if (!mounted) return;
        setState(() {
          _pageLoading = false;
          _pageError = '页面加载失败（HTTP $status）';
        });
      },
    );
  }
}
