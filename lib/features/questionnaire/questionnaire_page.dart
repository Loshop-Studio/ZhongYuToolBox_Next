import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/config/app_config.dart';
import '../../core/mcp/mcp_webview_registry.dart';
import '../../core/storage/session_manager.dart';
import '../../core/web/app_webview_environment.dart';
import '../../core/web/js_bridge.dart';
import '../../data/models/session.dart';
import '../../shared/widgets/common.dart';

/// 学校网页端根地址（末尾不带 `/`）。
///
/// 优先用 discovery 返回的 `webServer`；缺失时和旧版满意度 App 一样，
/// 把 `apiHost` 里含 `api` 的那一段换成 `school`
/// （`sxz.api.zykj.org` → `sxz.school.zykj.org`），`dev` / `test`
/// 学校代码走演示环境。
String schoolWebBaseUrl(Session session) {
  final webServer = session.webServer.trim();
  if (webServer.isNotEmpty) {
    return _withScheme(webServer).replaceAll(RegExp(r'/+$'), '');
  }

  final schoolCode = session.schoolCode.trim().toLowerCase();
  if (schoolCode == 'dev' || schoolCode == 'test') {
    return 'http://demo.exam.zykj.org/dev';
  }

  final apiBase = _withScheme(
    session.apiBaseUrl.isNotEmpty
        ? session.apiBaseUrl
        : AppConfig.defaultApiBaseUrl,
  );
  final uri = Uri.tryParse(apiBase);
  final host = uri?.host ?? '';
  if (uri == null || host.isEmpty) return '';

  final parts = host.split('.');
  var index = parts.indexWhere((part) => part.contains('api'));
  if (index < 0) index = parts.length > 1 ? 1 : 0;
  parts[index] = 'school';
  final port = uri.hasPort ? ':${uri.port}' : '';
  return '${uri.scheme}://${parts.join('.')}$port';
}

/// 问卷调查入口（旧版满意度 App `MainActivity.v()` 的同一页面）：
/// `{学校网页根地址}/index.html?time=…&apiHost=…&apiToken=…&schoolCode=…#index/questionnaireQuery`
///
/// `time` 只是缓存戳；`schoolCode` 供网页端区分学校，网页里再取 `apiToken`
/// 调业务接口。带 token 的地址每次进入都重新生成，不落盘、不进历史记录。
String questionnaireEntryUrl(Session session, {DateTime? now}) {
  final base = schoolWebBaseUrl(session);
  final apiHost = session.apiBaseUrl.isNotEmpty
      ? session.apiBaseUrl
      : AppConfig.defaultApiBaseUrl;
  final entry = Uri.parse('$base/index.html').replace(
    queryParameters: <String, String>{
      'time': '${(now ?? DateTime.now()).millisecondsSinceEpoch}',
      'apiHost': apiHost,
      'apiToken': session.token,
      if (session.schoolCode.isNotEmpty) 'schoolCode': session.schoolCode,
    },
  );
  return '$entry#index/questionnaireQuery';
}

String _withScheme(String url) {
  final value = url.trim();
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return value;
  }
  return 'http://$value';
}

/// 入口地址构造器；测试可注入假实现。
typedef QuestionnaireEntryLoader = String Function();

/// 问卷调查（官方网页端）。
///
/// 页面本身是一个 SPA：地址里带 `apiHost` / `apiToken` / `schoolCode`，
/// 网页用它直接请求学校接口。token 过期时网页会调
/// `window.JsToJava.refreshToken()`（旧版满意度 App 的桥），原生侧刷新登录态
/// 后用新 token 重新加载当前地址。
///
/// 该路由由学校配置 `studentSatisfaction` 控制，未开启的学校网页端会显示
/// 兜底页；App 侧不额外做开关，和「选课」等入口保持一致。
class QuestionnairePage extends StatefulWidget {
  const QuestionnairePage({super.key, this.loadEntry});

  /// 取入口地址；为空时用 [questionnaireEntryUrl]。
  final QuestionnaireEntryLoader? loadEntry;

  @override
  State<QuestionnairePage> createState() => _QuestionnairePageState();
}

class _QuestionnairePageState extends State<QuestionnairePage> {
  final SessionManager _session = SessionManager.instance;

  InAppWebViewController? _controller;

  /// 当前正在加载（或准备加载）的入口地址。
  String _entryUrl = '';

  /// 入口地址不合法（例如学校地址缺协议）。
  String? _entryError;

  /// 网页加载失败（主框架）。
  String? _pageError;

  bool _loading = true;
  bool _canGoBack = false;

  /// 正在刷新登录态，避免网页重复调用时并发刷新。
  bool _refreshing = false;

  /// 自动重载次数：网页一直报登录失效时不要无限循环。
  int _refreshReloads = 0;

  int _webViewKey = 0;

  @override
  void initState() {
    super.initState();
    _prepareEntry();
  }

  String _buildEntry() =>
      widget.loadEntry?.call() ?? questionnaireEntryUrl(_session.session);

  void _prepareEntry() {
    final url = _buildEntry();
    final uri = Uri.tryParse(url);
    final valid =
        uri != null &&
        (uri.isScheme('http') || uri.isScheme('https')) &&
        uri.host.isNotEmpty;
    _entryUrl = url;
    _entryError = valid ? null : '问卷调查入口地址无效：$url';
    _pageError = null;
    _loading = valid;
    _canGoBack = false;
  }

  /// 重新按当前登录态生成地址并加载（入口无效 / 页面加载失败时重试）。
  void _retryEntry() {
    setState(() {
      _prepareEntry();
      _webViewKey++;
    });
  }

  /// 刷新：保留网页当前路由，只把地址里的 token 换成最新的。
  Future<void> _refresh() async {
    final controller = _controller;
    if (controller == null || _entryError != null) {
      _retryEntry();
      return;
    }
    WebUri? current;
    try {
      current = await controller.getUrl();
    } catch (_) {
      current = null;
    }
    final target = _withFreshToken(current?.toString() ?? _entryUrl);
    if (!mounted) return;
    setState(() {
      _loading = true;
      _pageError = null;
    });
    try {
      await controller.loadUrl(urlRequest: URLRequest(url: WebUri(target)));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _pageError = '页面加载失败：$error';
      });
    }
  }

  /// 把地址里的学校接口参数换成当前会话的最新值。
  ///
  /// 只在同一个学校域名内替换：网页若跳到外部站点，刷新只重载原地址，
  /// 不把 token 拼到别人的 URL 上。
  String _withFreshToken(String url) {
    final uri = Uri.tryParse(url);
    final entry = Uri.tryParse(_entryUrl);
    if (uri == null ||
        entry == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.host != entry.host) {
      return _entryUrl;
    }
    final session = _session.session;
    final params = <String, String>{
      ...uri.queryParameters,
      'time': '${DateTime.now().millisecondsSinceEpoch}',
      'apiHost': session.apiBaseUrl.isNotEmpty
          ? session.apiBaseUrl
          : AppConfig.defaultApiBaseUrl,
      'apiToken': session.token,
      if (session.schoolCode.isNotEmpty) 'schoolCode': session.schoolCode,
    };
    return uri.replace(queryParameters: params).toString();
  }

  /// 网页调 `window.JsToJava.refreshToken()`：刷新登录态后带新 token 重载。
  Future<void> _handleRefreshToken() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      // 与 ApiClient 的 401 恢复一致：先 refreshToken，失败再本地凭据重登。
      final recovered = await _session.recoverSession();
      if (!mounted) return;
      if (!recovered) {
        showToast(context, '登录状态已失效，请返回后重新登录');
        return;
      }
      if (_refreshReloads >= 2) {
        showToast(context, '网页仍提示登录失效，请返回后重新登录');
        return;
      }
      _refreshReloads += 1;
      await _refresh();
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final webViewError = AppWebViewEnvironment.initializationError;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('问卷调查'),
        actions: [
          IconButton(
            tooltip: '页面后退',
            onPressed: _canGoBack ? () => _controller?.goBack() : null,
            icon: const Icon(Icons.arrow_back_ios_new, size: 18),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _entryError == null ? _refresh : null,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: webViewError != null
          ? ErrorView(message: webViewError)
          : _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_entryError != null) {
      return ErrorView(message: _entryError!, onRetry: _retryEntry);
    }

    final overlayColor = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      children: [
        Positioned.fill(child: _buildWebView()),
        if (_loading)
          Positioned.fill(
            child: ColoredBox(
              color: overlayColor,
              child: const LoadingView(text: '正在加载问卷调查…'),
            ),
          ),
        if (_pageError != null)
          Positioned.fill(
            child: ColoredBox(
              color: overlayColor,
              child: ErrorView(message: _pageError!, onRetry: _retryEntry),
            ),
          ),
      ],
    );
  }

  Widget _buildWebView() {
    return InAppWebView(
      key: ValueKey<int>(_webViewKey),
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
          source: questionnaireRefreshTokenScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
      ]),
      onWebViewCreated: (controller) {
        _controller = controller;
        McpWebViewRegistry.instance.attach(
          controller,
          kind: 'questionnaire',
          title: '问卷调查',
          url: _entryUrl,
        );
        controller.addJavaScriptHandler(
          handlerName: questionnaireRefreshTokenHandler,
          callback: (_) async {
            await _handleRefreshToken();
            return null;
          },
        );
      },
      onConsoleMessage: (controller, message) {
        if (!message.message.contains('JsToJava')) return;
        debugPrint('[Questionnaire][js] ${message.message}');
      },
      onLoadStop: (controller, url) async {
        McpWebViewRegistry.instance.markLoaded(controller, url: url);
        final canGoBack = await controller.canGoBack();
        if (!mounted) return;
        setState(() {
          _loading = false;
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
          _loading = false;
          _pageError = '页面加载失败：${error.description}';
        });
      },
      onReceivedHttpError: (controller, request, response) {
        if (request.isForMainFrame != true) return;
        final status = response.statusCode ?? 0;
        if (status < 400) return;
        if (!mounted) return;
        setState(() {
          _loading = false;
          _pageError = '页面加载失败（HTTP $status）';
        });
      },
    );
  }
}
