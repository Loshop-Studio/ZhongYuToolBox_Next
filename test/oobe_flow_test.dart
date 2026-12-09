import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:zhongyu_toolbox/core/config/app_config.dart';
import 'package:zhongyu_toolbox/core/theme/app_theme.dart';
import 'package:zhongyu_toolbox/core/theme/theme_prefs.dart';
import 'package:zhongyu_toolbox/features/oobe/oobe_agreement.dart';
import 'package:zhongyu_toolbox/features/oobe/oobe_page.dart';
import 'package:zhongyu_toolbox/features/oobe/oobe_store.dart';

/// 引导页的完整走查：只有第 2 步（协议）不可跳过，其余都能往下走。
Widget _host({required OobeStore store, required ThemePrefs prefs}) {
  final router = GoRouter(
    initialLocation: '/oobe',
    routes: [
      GoRoute(
        path: '/oobe',
        builder: (_, __) => OobePage(store: store, prefs: prefs),
      ),
      GoRoute(
        path: '/oobe/agreement',
        builder: (_, __) => const AgreementPage(),
      ),
      GoRoute(
        path: '/add-account',
        builder: (_, __) => const Scaffold(body: Text('ADD_ACCOUNT')),
      ),
      GoRoute(
        path: '/home',
        builder: (_, __) => const Scaffold(body: Text('HOME')),
      ),
      GoRoute(
        path: '/login',
        builder: (_, __) => const Scaffold(body: Text('LOGIN')),
      ),
    ],
  );
  return MaterialApp.router(
    theme: AppTheme.light(),
    routerConfig: router,
    // 引导页里有常驻旋转的 M3E 形状，关掉动画后 pumpAndSettle 才能收尾。
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required OobeStore store,
  required ThemePrefs prefs,
}) async {
  tester.view.physicalSize = const Size(900, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_host(store: store, prefs: prefs));
  await tester.pumpAndSettle();
}

FilledButton _primaryButton(WidgetTester tester, String label) {
  return tester.widget<FilledButton>(
    find.widgetWithText(FilledButton, label),
  );
}

void main() {
  // 协议是 asset：先在真实事件循环里读一次，后续页面直接命中缓存，
  // 免得 widget 测试的假时钟里卡在加载动画上。
  setUpAll(() async {
    await OobeAgreement.load();
  });

  testWidgets('六步走完：协议必答，账号可暂不，功能可跳过', (tester) async {
    final store = OobeStore.inMemory();
    final prefs = ThemePrefs.inMemory();
    await _pump(tester, store: store, prefs: prefs);

    // 1 你好
    expect(find.text('欢迎使用${AppConfig.brandName}'), findsOneWidget);
    await tester.tap(find.text('开始'));
    await tester.pumpAndSettle();

    // 2 协议：没勾选时不能继续
    expect(find.text('请阅读并同意用户协议'), findsOneWidget);
    expect(_primaryButton(tester, '同意并继续').onPressed, isNull);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(store.agreementAccepted, isTrue);
    expect(_primaryButton(tester, '同意并继续').onPressed, isNotNull);

    await tester.tap(find.text('同意并继续'));
    await tester.pumpAndSettle();

    // 3 加群
    expect(find.text('加入交流群'), findsOneWidget);
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();

    // 4 账号：暂不
    expect(find.text('添加你的学校账号'), findsOneWidget);
    await tester.tap(find.text('暂不'));
    await tester.pumpAndSettle();

    // 5 主题：切深色立刻生效
    expect(find.text('挑一个顺眼的主题'), findsOneWidget);
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(prefs.brightnessMode, ThemeBrightnessMode.dark);
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();

    // 6 功能 → 完成
    expect(find.text('这些功能你可能用得上'), findsOneWidget);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(store.completed, isTrue);
    expect(find.text('LOGIN'), findsOneWidget, reason: '没登录时落到登录页');
  });

  testWidgets('第 6 步的「跳过」也能完成引导', (tester) async {
    final store = OobeStore.inMemory();
    final prefs = ThemePrefs.inMemory();
    await _pump(tester, store: store, prefs: prefs);

    // 直接一路点到最后一页
    await tester.tap(find.text('开始'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('同意并继续'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('暂不'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();

    expect(find.text('这些功能你可能用得上'), findsOneWidget);
    await tester.tap(find.text('跳过'));
    await tester.pumpAndSettle();

    expect(store.completed, isTrue);
    expect(find.text('LOGIN'), findsOneWidget);
  });

  testWidgets('上一步能回到上一屏，第 1 步没有上一步', (tester) async {
    final store = OobeStore.inMemory();
    final prefs = ThemePrefs.inMemory();
    await _pump(tester, store: store, prefs: prefs);

    expect(find.text('上一步'), findsNothing);

    await tester.tap(find.text('开始'));
    await tester.pumpAndSettle();
    expect(find.text('上一步'), findsOneWidget);

    await tester.tap(find.text('上一步'));
    await tester.pumpAndSettle();
    expect(find.text('欢迎使用${AppConfig.brandName}'), findsOneWidget);
  });

  testWidgets('重新回看时第 1 步就显示上一步', (tester) async {
    final store = OobeStore.inMemory();
    final prefs = ThemePrefs.inMemory();
    await store.acceptAgreement();
    await store.complete();
    tester.view.physicalSize = const Size(900, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/oobe?replay=1',
      routes: [
        GoRoute(
          path: '/oobe',
          builder: (_, state) => OobePage(
            store: store,
            prefs: prefs,
            replay: state.uri.queryParameters['replay'] == '1',
          ),
        ),
        GoRoute(
          path: '/home',
          builder: (_, __) => const Scaffold(body: Text('HOME')),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 已经同意过：勾选框是勾上的，可以直接往下
    expect(find.text('上一步'), findsOneWidget);
    expect(_primaryButton(tester, '开始').onPressed, isNotNull);
  });
}
