import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/account.dart';
import 'package:zhongyu_toolbox/features/auth/account_tile.dart';
import 'package:zhongyu_toolbox/shared/widgets/app_actions.dart';

/// 平板横屏宽度（1280）已超过桌面断点 900，但输入方式还是触摸：
/// 长按必须能弹出菜单，而且用的是移动端底部抽屉，不是桌面锚点浮层。
Widget _actionsHost() {
  return MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () => showAppActions(
              context,
              title: '图片操作',
              anchor: const Offset(24, 24),
              actions: const [
                AppAction(
                  value: 'delete',
                  label: '移入回收站',
                  icon: Icons.delete_outline,
                ),
              ],
            ),
            child: const Text('打开'),
          ),
        ),
      ),
    ),
  );
}

Widget _accountHost(void Function(Offset?) onMore) {
  return MaterialApp(
    home: Scaffold(
      body: AccountTile(
        account: Account(
          schoolCode: 'sxz',
          schoolName: '测试中学',
          userName: 'tester',
          password: 'secret',
          apiBaseUrl: 'https://example.com',
        ),
        active: false,
        busy: false,
        onTap: () {},
        onMore: onMore,
      ),
    ),
  );
}

/// 在指定目标平台上跑测试；[debugDefaultTargetPlatformOverride] 必须在
/// 测试体结束前复位，否则框架会判定测试污染了 debug 变量。
Future<void> _withPlatform(
  TargetPlatform platform,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

void main() {
  testWidgets('平板横屏的长按菜单用底部抽屉', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _withPlatform(TargetPlatform.android, () async {
      await tester.pumpWidget(_actionsHost());
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(PopupMenuItem<String>), findsNothing);
    });
  });

  testWidgets('平板横屏长按账号卡片能打开操作菜单', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _withPlatform(TargetPlatform.android, () async {
      var longPresses = 0;
      await tester.pumpWidget(_accountHost((_) => longPresses++));
      await tester.longPress(find.byType(Card));
      await tester.pump();

      // 长按来自触摸，没有鼠标位置。
      expect(longPresses, 1);
    });
  });

  testWidgets('桌面平台宽窗口仍用锚点浮层菜单', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _withPlatform(TargetPlatform.windows, () async {
      await tester.pumpWidget(_actionsHost());
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();

      expect(find.byType(PopupMenuItem<String>), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
    });
  });
}
