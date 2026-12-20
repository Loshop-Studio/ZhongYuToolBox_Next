import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/config/app_config.dart';
import 'core/mcp/mcp_navigation.dart';
import 'core/mcp/mcp_service.dart';
import 'core/network/proxy_settings.dart';
import 'core/plugins/plugin_manager.dart';
import 'core/storage/session_manager.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_prefs.dart';
import 'core/theme/window_theme.dart';
import 'core/web/app_webview_environment.dart';
import 'core/web/webview_prefs.dart';
import 'data/api/tb_api.dart';
import 'features/about/force_update_page.dart';
import 'features/about/update_prompt.dart';
import 'features/about/update_service.dart';
import 'features/auth/block_page.dart';
import 'features/auth/toolbox_closed_page.dart';
import 'core/util/feature_access.dart';
import 'features/oobe/oobe_store.dart';
import 'features/resources/cloud_note_text_font.dart';
import 'features/search/global_search_host.dart';
import 'features/search/global_search_index.dart';
import 'features/search/global_search_prefs.dart';
import 'router.dart';
import 'core/plugins/runtime/plugin_injection_host.dart';

class ZhongYuApp extends StatefulWidget {
  const ZhongYuApp({super.key});

  @override
  State<ZhongYuApp> createState() => _ZhongYuAppState();
}

class _ZhongYuAppState extends State<ZhongYuApp> with WidgetsBindingObserver {
  bool _ready = false;

  /// TBT 全局开关「启用 Toolbox」；关闭时只显示拦截页。
  bool _toolboxEnabled = true;
  ForceUpdateInfo? _forceUpdate;

  /// 可选更新：不拦截，但会弹一次「下载更新 / 暂不」的对话框
  TbUpdateResult? _optionalUpdate;
  bool _optionalUpdateShown = false;

  /// 上次自更新没生效（更新器没跑起来 / 被 UAC 拦下 / 文件没替换）
  bool _failedUpdateHint = false;

  /// 全局搜索索引是否已随登录态启动（避免重复启动 / 重复停止）。
  bool _searchIndexRunning = false;

  /// 当前索引所属账号；切换账号时立即清空重建。
  String _searchIndexAccountKey = '';

  static const Locale _locale = Locale('zh', 'CN');
  static const List<LocalizationsDelegate<dynamic>> _delegates = [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  @override
  void initState() {
    super.initState();
    ThemePrefs.instance.addListener(_onThemeChanged);
    WidgetsBinding.instance.addObserver(this);
    // 登录后启动全局搜索的后台索引（每 5 分钟刷新一次）。
    SessionManager.instance.addListener(_syncSearchIndexRefresh);
    _bootstrap();
    // 首帧后再同步窗口外观，此时引擎与平台通道已就绪。
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_syncWindowTheme()),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ThemePrefs.instance.removeListener(_onThemeChanged);
    SessionManager.instance.removeListener(_syncSearchIndexRefresh);
    GlobalSearchIndex.instance.stopAutoRefresh();
    super.dispose();
  }

  /// 登录态变化时启停后台索引刷新。
  void _syncSearchIndexRefresh() {
    final session = SessionManager.instance;
    final loggedIn = session.isLoggedIn;
    final accountKey = session.accountKey;
    if (!loggedIn) {
      if (!_searchIndexRunning) return;
      _searchIndexRunning = false;
      _searchIndexAccountKey = accountKey;
      GlobalSearchIndex.instance.stopAutoRefresh();
      return;
    }
    if (!_searchIndexRunning) {
      _searchIndexRunning = true;
      _searchIndexAccountKey = accountKey;
      GlobalSearchIndex.instance.startAutoRefresh();
      return;
    }
    if (accountKey != _searchIndexAccountKey) {
      _searchIndexAccountKey = accountKey;
      // 换账号：先清空旧索引，再立刻重建，不等下一个 5 分钟。
      GlobalSearchIndex.instance.resetForAccount(accountKey);
      unawaited(GlobalSearchIndex.instance.refreshAll());
    }
  }

  /// 系统亮暗变化：跟随系统时要同步原生窗口标题栏。
  @override
  void didChangePlatformBrightness() {
    unawaited(_syncWindowTheme());
    if (mounted) setState(() {});
  }

  void _onThemeChanged() {
    unawaited(_syncWindowTheme());
    if (mounted) setState(() {});
  }

  /// 当前实际生效的亮度（把「跟随系统」解析成具体值）。
  Brightness get _effectiveBrightness => switch (ThemePrefs.instance.themeMode) {
    ThemeMode.light => Brightness.light,
    ThemeMode.dark => Brightness.dark,
    ThemeMode.system =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness,
  };

  Future<void> _syncWindowTheme() =>
      WindowTheme.apply(_effectiveBrightness);

  Future<void> _bootstrap() async {
    // These were awaited in main() before the first frame; doing them here
    // lets the branded splash render immediately on every platform.
    await AppWebViewEnvironment.initialize();
    await CloudNoteTextFonts.ensureLoaded();

    final session = SessionManager.instance;
    await session.bootstrap();
    await _refreshToolboxConfig();
    // 代理配置要早于任何接口请求读取，登录页 / 首页请求才会走代理。
    await ProxySettings.instance.init();
    await ThemePrefs.instance.init();
    // 首次启动的新手引导状态：门禁（redirect）要用它，必须在首帧前读好。
    await OobeStore.instance.init();
    await WebViewPrefs.instance.init();
    await GlobalSearchPrefs.instance.init();
    await PluginManager.instance.init();

    // MCP 工具里的页面跳转统一走 go_router。
    McpNavigation.go = (location, {replace = false}) {
      if (replace) {
        appRouter.go(location);
      } else {
        appRouter.push(location);
      }
    };
    McpNavigation.back = () {
      if (!appRouter.canPop()) return false;
      appRouter.pop();
      return true;
    };
    // 读取本地设置；若上次开启了 MCP，则随 App 自动启动本地服务。
    try {
      await McpService.instance.init();
    } catch (error) {
      debugPrint('[MCP] 初始化失败: $error');
    }

    // 上次自更新有没有真的生效（Windows）：更新器没跑起来 / 被 UAC 拦下 /
    // 文件没替换，都会留下标记，这里读一次并清掉。
    try {
      _failedUpdateHint = await UpdateService.consumeFailedUpdateMarker();
      if (_failedUpdateHint) {
        // 记到本次会话：下次点更新时直接改用安装包，不再重复失败一次
        UpdateService.lastAutoUpdateFailed = true;
      }
    } catch (_) {
      /* 忽略 */
    }

    // 启动时检查一次更新：
    // - force=true → 不可关闭的拦截页；
    // - force=false → 首帧后弹一次「下载更新 / 暂不」的对话框（不阻塞使用）。
    // 检测失败不影响启动。
    try {
      final result = await TbApi.checkUpdate(current: AppConfig.effectiveVersion);
      if (result.latest.hasUpdate) {
        if (result.latest.force) {
          _forceUpdate = ForceUpdateInfo(
            result.latest.version,
            result.latest.changelog,
            result: result,
          );
        } else {
          _optionalUpdate = result;
        }
      }
    } catch (_) {
      /* 忽略，不拦截 */
    }

    // 打开应用即用本地凭据静默登录
    if (session.currentAccount != null && !session.isLoggedIn) {
      await session.autoLogin();
    }
    if (mounted) {
      setState(() => _ready = true);
      // 首帧后再补一次安卓前台保活：App 冷启动时引擎可能还未进入前台，
      // Android 12+ 会拒绝此时启动前台服务。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(McpService.instance.ensureAndroidForeground());
      });
      _scheduleOptionalUpdatePrompt();
      _scheduleFailedUpdateNotice();
    }
  }

  /// 拉取 TBT 的全局配置：启用开关 + 上传功能白名单。
  /// 失败不拦（沿用上次的状态，默认开启）。
  Future<void> _refreshToolboxConfig() async {
    try {
      final cfg = await TbApi.getAppConfig();
      final enabled = cfg['toolboxEnabled'] != false;
      final raw = cfg['uploadWhitelist'];
      if (raw is List) {
        FeatureAccess.configure(raw.map((e) => e.toString()));
      }
      if (!mounted) {
        _toolboxEnabled = enabled;
        return;
      }
      if (enabled != _toolboxEnabled) {
        setState(() => _toolboxEnabled = enabled);
      }
    } catch (_) {
      /* 网络失败不拦截 */
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshToolboxConfig());
    }
  }

  /// 上次更新没生效时提示一次，并引导去官网手动覆盖安装。
  void _scheduleFailedUpdateNotice() {
    if (!_failedUpdateHint) return;
    _failedUpdateHint = false;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (var i = 0; i < 30 && mounted; i++) {
        final navContext = rootNavigatorKey.currentContext;
        if (navContext != null) {
          final logTail = UpdateService.readUpdaterLogTail();
          final pending = _optionalUpdate;
          // navContext 是本轮刚取的，下面没有跨 await 使用
          await showDialog<void>(
            // ignore: use_build_context_synchronously
            context: navContext,
            builder: (dialogContext) => AlertDialog(
              title: const Text('上次更新没有完成'),
              content: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      '更新包已经下载，但文件没有被替换。常见原因：安装目录需要管理员权限，'
                      '或者更新过程被安全软件拦截。',
                    ),
                    if (pending != null) ...[
                      const SizedBox(height: 8),
                      const Text('可以再试一次（这次会改用安装包静默安装）。'),
                    ],
                    if (logTail.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        '更新器日志',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        logTail.join('\n'),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('知道了'),
                ),
                FilledButton(
                  onPressed: () async {
                    Navigator.of(dialogContext).pop();
                    if (pending != null) {
                      await UpdatePrompt.apply(navContext, pending);
                    } else {
                      await UpdatePrompt.openDownloadPage();
                    }
                  },
                  child: Text(pending != null ? '重试更新' : '前往官网下载'),
                ),
              ],
            ),
          );
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
  }

  /// 可选更新：进入主界面后弹一次「下载更新 / 暂不」，本会话不重复弹。
  void _scheduleOptionalUpdatePrompt() {
    final update = _optionalUpdate;
    if (update == null || _optionalUpdateShown || _forceUpdate != null) return;
    // 上次更新失败时先弹那个，避免两个对话框叠在一起
    if (_failedUpdateHint) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // 路由可能还没挂上，最多等 3 秒拿 navigator 的 context
      for (var i = 0; i < 30 && mounted; i++) {
        final navContext = rootNavigatorKey.currentContext;
        if (navContext != null) {
          _optionalUpdateShown = true;
          // navContext 是本轮刚取的，且下面没有跨 await 使用
          // ignore: use_build_context_synchronously
          await UpdatePrompt.show(navContext, update);
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // 亮色 / 深色两套主题共用同一主题色种子，themeMode 决定实际生效的一套。
    final seed = ThemePrefs.instance.seedColor;
    final theme = AppTheme.light(seed);
    final darkTheme = AppTheme.dark(seed);
    final themeMode = ThemePrefs.instance.themeMode;
    if (!_ready) {
      return MaterialApp(
        title: AppConfig.brandName,
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: darkTheme,
        themeMode: themeMode,
        locale: _locale,
        supportedLocales: const [_locale],
        localizationsDelegates: _delegates,
        home: const _SplashPage(),
      );
    }
    // 全局开关关闭：直接拦截，任何页面都进不去。
    if (!_toolboxEnabled) {
      return MaterialApp(
        title: AppConfig.brandName,
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: darkTheme,
        themeMode: themeMode,
        locale: _locale,
        supportedLocales: const [_locale],
        localizationsDelegates: _delegates,
        home: ToolboxClosedPage(
          onRetry: () => unawaited(_refreshToolboxConfig()),
        ),
      );
    }
    // 强制更新优先于一切：不可关闭，只能前往更新。
    if (_forceUpdate != null) {
      return MaterialApp(
        title: AppConfig.brandName,
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: darkTheme,
        themeMode: themeMode,
        locale: _locale,
        supportedLocales: const [_locale],
        localizationsDelegates: _delegates,
        home: ForceUpdatePage(info: _forceUpdate!),
      );
    }
    return ListenableBuilder(
      listenable: SessionManager.instance,
      builder: (context, _) {
        final block = SessionManager.instance.blockMessage;
        if (block != null) {
          return MaterialApp(
            title: AppConfig.brandName,
            debugShowCheckedModeBanner: false,
            theme: theme,
            darkTheme: darkTheme,
            themeMode: themeMode,
            locale: _locale,
            supportedLocales: const [_locale],
            localizationsDelegates: _delegates,
            home: BlockPage(message: block),
          );
        }
        return MaterialApp.router(
          title: AppConfig.brandName,
          debugShowCheckedModeBanner: false,
          theme: theme,
          darkTheme: darkTheme,
          themeMode: themeMode,
          locale: _locale,
          supportedLocales: const [_locale],
          localizationsDelegates: _delegates,
          routerConfig: appRouter,
          builder: (context, child) {
            // 没有 AppBar 的页面也要正确显示状态栏 / 导航栏图标。
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: AppTheme.overlayStyle(Theme.of(context).colorScheme),
              child: GlobalSearchHost(
                navigatorKey: rootNavigatorKey,
                child: PluginInjectionHost(
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SplashPage extends StatelessWidget {
  const _SplashPage();

  static const Color _splashColor = Color(0xFF3B88C3);

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: _splashColor,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/splash/splash.png',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, error, stackTrace) => const ColoredBox(
                color: _splashColor,
                child: Center(
                  child: Icon(
                    Icons.school_outlined,
                    size: 72,
                    color: Colors.white70,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 40 + bottomInset,
              child: const Center(
                child: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white70,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
