import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:zhongyu_toolbox/core/storage/session_manager.dart';
import 'package:zhongyu_toolbox/data/models/column.dart';
import 'package:zhongyu_toolbox/features/search/app_feature_catalog.dart';
import 'package:zhongyu_toolbox/features/search/global_search_controller.dart';
import 'package:zhongyu_toolbox/features/search/global_search_host.dart';
import 'package:zhongyu_toolbox/features/search/global_search_index.dart';
import 'package:zhongyu_toolbox/features/search/global_search_models.dart';
import 'package:zhongyu_toolbox/features/search/global_search_overlay.dart';
import 'package:zhongyu_toolbox/features/search/global_search_prefs.dart';

Widget _app({
  required GlobalKey<NavigatorState> navigatorKey,
  required Widget home,
}) {
  final router = GoRouter(
    navigatorKey: navigatorKey,
    initialLocation: '/home',
    routes: [
      GoRoute(path: '/home', builder: (_, __) => home),
      GoRoute(
        path: '/resources',
        builder: (_, __) => const Scaffold(body: Center(child: Text('资源页'))),
      ),
    ],
  );
  return MaterialApp.router(
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
    routerConfig: router,
    builder: (context, child) => GlobalSearchHost(
      navigatorKey: navigatorKey,
      child: child ?? const SizedBox.shrink(),
    ),
  );
}

Future<void> _openWithShortcut(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 320));
}

void main() {
  setUp(() {
    // 让 SessionManager 认为已经登录（GlobalSearchHost 会拦未登录状态）。
    SessionManager.instance.session
      ..token = 'test-token'
      ..tokenExpire = DateTime.now().add(const Duration(hours: 1))
      ..userName = 'tester'
      ..apiBaseUrl = 'http://test.local';
    // 清掉上一个用例留下的索引 / 打开状态。
    GlobalSearchController.instance.close();
    GlobalSearchIndex.instance.resetForAccount('');
    GlobalSearchPrefs.debugGestureOverride = null;
  });

  testWidgets('Ctrl+F 打开遮罩，输入后本地过滤功能入口，点击可跳转', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      _app(
        navigatorKey: navigatorKey,
        home: const Scaffold(
          body: Center(child: TextField(autofocus: true)),
        ),
      ),
    );
    await tester.pump();

    await _openWithShortcut(tester);

    expect(find.byType(GlobalSearchOverlay), findsOneWidget);
    expect(find.text('功能'), findsOneWidget);
    expect(find.text('图库'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byType(GlobalSearchOverlay),
        matching: find.byType(TextField),
      ),
      '图库',
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('图库'), findsWidgets);
    // 只输入「图库」时，功能里应只剩图库等少数入口，不再显示「错题本」。
    expect(find.text('错题本'), findsNothing);

    await tester.tap(find.text('图库').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.pump();

    expect(find.byType(GlobalSearchOverlay), findsNothing);
    expect(find.text('资源页'), findsOneWidget);
  });

  testWidgets('移动端双指下拉（默认）打开全局搜索', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      _app(
        navigatorKey: navigatorKey,
        home: const Scaffold(
          body: Center(child: TextField(autofocus: true)),
        ),
      ),
    );
    await tester.pump();

    const start = Offset(160, 180);
    final first = await tester.startGesture(start, pointer: 1);
    final second = await tester.startGesture(
      start + const Offset(120, 0),
      pointer: 2,
    );
    await tester.pump();
    await first.moveBy(const Offset(0, 90));
    await second.moveBy(const Offset(0, 90));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));

    expect(find.byType(GlobalSearchOverlay), findsOneWidget);

    await first.up();
    await second.up();
    await tester.pump();
  });

  testWidgets('设置成三指下拉后按三指打开', (tester) async {
    GlobalSearchPrefs.debugGestureOverride = MobileSearchGesture.threeFinger;
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      _app(
        navigatorKey: navigatorKey,
        home: const Scaffold(
          body: Center(child: TextField(autofocus: true)),
        ),
      ),
    );
    await tester.pump();

    const start = Offset(220, 200);
    final first = await tester.startGesture(start, pointer: 1);
    final second = await tester.startGesture(
      start + const Offset(80, 0),
      pointer: 2,
    );
    final third = await tester.startGesture(
      start + const Offset(160, 0),
      pointer: 3,
    );
    await tester.pump();
    await first.moveBy(const Offset(0, 90));
    await second.moveBy(const Offset(0, 90));
    await third.moveBy(const Offset(0, 90));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));

    expect(find.byType(GlobalSearchOverlay), findsOneWidget);

    await first.up();
    await second.up();
    await third.up();
    await tester.pump();
    GlobalSearchPrefs.debugGestureOverride = null;
  });

  testWidgets('关闭手势后三指下拉不会打开', (tester) async {
    GlobalSearchPrefs.debugGestureOverride = MobileSearchGesture.off;
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      _app(
        navigatorKey: navigatorKey,
        home: const Scaffold(
          body: Center(child: TextField(autofocus: true)),
        ),
      ),
    );
    await tester.pump();

    const start = Offset(220, 200);
    final first = await tester.startGesture(start, pointer: 1);
    final second = await tester.startGesture(
      start + const Offset(80, 0),
      pointer: 2,
    );
    final third = await tester.startGesture(
      start + const Offset(160, 0),
      pointer: 3,
    );
    await tester.pump();
    await first.moveBy(const Offset(0, 90));
    await second.moveBy(const Offset(0, 90));
    await third.moveBy(const Offset(0, 90));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));

    expect(find.byType(GlobalSearchOverlay), findsNothing);

    await first.up();
    await second.up();
    await third.up();
    await tester.pump();
    GlobalSearchPrefs.debugGestureOverride = null;
  });

  testWidgets('Esc 关闭搜索遮罩', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      _app(
        navigatorKey: navigatorKey,
        home: const Scaffold(
          body: Center(child: TextField(autofocus: true)),
        ),
      ),
    );
    await tester.pump();

    await _openWithShortcut(tester);
    expect(find.byType(GlobalSearchOverlay), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    await tester.pump();

    expect(find.byType(GlobalSearchOverlay), findsNothing);
  });

  testWidgets('输入法保持 composing 时，文字变化仍会刷新结果', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      _app(
        navigatorKey: navigatorKey,
        home: const Scaffold(
          body: Center(child: TextField(autofocus: true)),
        ),
      ),
    );
    await tester.pump();
    await _openWithShortcut(tester);

    final field = find.descendant(
      of: find.byType(GlobalSearchOverlay),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, '问');
    await tester.pump();
    // 「问」能同时匹配问答、问卷调查、问题反馈。
    expect(find.text('问卷调查'), findsOneWidget);

    // 模拟输入法上屏后仍保留 composing 的情况：文字变了，但 composing 仍然有效。
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '问答',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 结果应跟着「问答」收窄，只剩问答入口。
    expect(find.text('问答'), findsWidgets);
    expect(find.text('问卷调查'), findsNothing);

    GlobalSearchController.instance.close();
    await tester.pump();
  });

  test('没有官方搜索接口的分类直接读本地索引', () {
    final index = GlobalSearchIndex.instance;
    final controller = GlobalSearchController.instance;
    controller.open();
    // 模拟后台索引已经建好（不发起任何请求）。
    index.topics.add(
      TopicSpecial(
        topicId: 8,
        topicName: '化学',
        cols: [ColumnSummary(id: 8715, name: '2027届高三化学')],
      ),
    );
    controller.updateQuery('化学');

    final columns = controller.resultsOf(GlobalSearchCategory.column);
    expect(columns, hasLength(1));
    expect(columns.first.title, '2027届高三化学');
    expect(columns.first.route, contains('/column/8715'));
    expect(controller.isPending(GlobalSearchCategory.column), isFalse);

    controller.close();
  });

  test('移动端手势默认双指，并能序列化', () {
    expect(
      GlobalSearchPrefs.instance.mobileGesture,
      MobileSearchGesture.twoFinger,
    );
    expect(
      MobileSearchGesture.fromStorage('two'),
      MobileSearchGesture.twoFinger,
    );
    expect(
      MobileSearchGesture.fromStorage('three'),
      MobileSearchGesture.threeFinger,
    );
    expect(MobileSearchGesture.fromStorage('off'), MobileSearchGesture.off);
    // 未知值 / 首次启动都回到默认值。
    expect(
      MobileSearchGesture.fromStorage(null),
      MobileSearchGesture.twoFinger,
    );
    expect(
      MobileSearchGesture.fromStorage('oops'),
      MobileSearchGesture.twoFinger,
    );
    expect(MobileSearchGesture.threeFinger.fingers, 3);
    expect(MobileSearchGesture.off.fingers, 0);
  });

  test('功能入口按名称与别名匹配', () {
    final gallery = appFeatureEntries.firstWhere(
      (entry) => entry.label == '图库',
    );
    expect(gallery.matches('图库'), isTrue);
    expect(gallery.matches('照片'), isTrue);
    expect(gallery.matches('错题'), isFalse);

    final mistake = appFeatureEntries.firstWhere(
      (entry) => entry.label == '错题本',
    );
    expect(mistake.matches('错题'), isTrue);
    expect(mistake.matches('复习'), isTrue);
  });
}
