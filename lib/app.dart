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
import 'core/web/app_webview_environment.dart';
import 'core/web/webview_prefs.dart';
import 'data/api/tb_api.dart';
import 'features/about/force_update_page.dart';
import 'features/auth/block_page.dart';
import 'features/resources/cloud_note_text_font.dart';
import 'router.dart';
import 'core/plugins/runtime/plugin_injection_host.dart';

class ZhongYuApp extends StatefulWidget {
  const ZhongYuApp({super.key});

  @override
  State<ZhongYuApp> createState() => _ZhongYuAppState();
}

class _ZhongYuAppState extends State<ZhongYuApp> {
  bool _ready = false;
  ForceUpdateInfo? _forceUpdate;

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
    _bootstrap();
  }

  @override
  void dispose() {
    ThemePrefs.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _bootstrap() async {
    // These were awaited in main() before the first frame; doing them here
    // lets the branded splash render immediately on every platform.
    await AppWebViewEnvironment.initialize();
    await CloudNoteTextFonts.ensureLoaded();

    final session = SessionManager.instance;
    await session.bootstrap();
    // 代理配置要早于任何接口请求读取，登录页 / 首页请求才会走代理。
    await ProxySettings.instance.init();
    await ThemePrefs.instance.init();
    await WebViewPrefs.instance.init();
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

    // 启动时静默检查一次：只有管理端把该平台标记为「强制更新」时才拦截，
    // 普通更新留给「关于」页手动检查（弹窗可「暂不」）。
    // 检测失败不拦截，保证服务异常时仍可正常使用。
    try {
      final result = await TbApi.checkUpdate(current: AppConfig.appVersion);
      if (result.latest.hasUpdate && result.latest.force) {
        _forceUpdate = ForceUpdateInfo(
          result.latest.version,
          result.latest.changelog,
          result: result,
        );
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.light(ThemePrefs.instance.seedColor);
    if (!_ready) {
      return MaterialApp(
        title: AppConfig.brandName,
        debugShowCheckedModeBanner: false,
        theme: theme,
        locale: _locale,
        supportedLocales: const [_locale],
        localizationsDelegates: _delegates,
        home: const _SplashPage(),
      );
    }
    // 强制更新优先于一切：不可关闭，只能前往更新。
    if (_forceUpdate != null) {
      return MaterialApp(
        title: AppConfig.brandName,
        debugShowCheckedModeBanner: false,
        theme: theme,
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
          locale: _locale,
          supportedLocales: const [_locale],
          localizationsDelegates: _delegates,
          routerConfig: appRouter,
          builder: (context, child) =>
              PluginInjectionHost(child: child ?? const SizedBox.shrink()),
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
