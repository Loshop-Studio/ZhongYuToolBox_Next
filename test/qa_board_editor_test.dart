import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/board_editor_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpEditor(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: BoardEditorPage(sessionId: '1191113')),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('desktop layout keeps the tools on the left and no top bar', (
    tester,
  ) async {
    await pumpEditor(tester, const Size(1280, 900));

    expect(find.byKey(const ValueKey('board-tools-side')), findsOneWidget);
    expect(find.byKey(const ValueKey('board-tools-bottom')), findsNothing);
    expect(find.byType(AppBar), findsNothing);

    final back = tester.getCenter(find.byKey(const ValueKey('board-back')));
    final save = tester.getCenter(find.byKey(const ValueKey('board-save')));
    expect(back.dx, lessThan(80));
    expect(back.dy, lessThan(80));
    expect(save.dx, greaterThan(1280 - 80));
    expect(save.dy, lessThan(80));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('board-tools-side'))).dx,
      lessThan(80),
    );
  });

  testWidgets('phone portrait puts the tools at the bottom', (tester) async {
    await pumpEditor(tester, const Size(390, 844));

    expect(find.byKey(const ValueKey('board-tools-bottom')), findsOneWidget);
    expect(find.byKey(const ValueKey('board-tools-side')), findsNothing);
    final save = tester.getCenter(find.byKey(const ValueKey('board-save')));
    expect(save.dx, greaterThan(390 - 80));
    expect(save.dy, lessThan(80));
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('board-tools-bottom'))).dy,
      greaterThan(844 - 100),
    );
  });

  testWidgets('phone landscape uses the desktop side toolbar', (tester) async {
    await pumpEditor(tester, const Size(844, 390));
    expect(find.byKey(const ValueKey('board-tools-side')), findsOneWidget);
    expect(find.byKey(const ValueKey('board-tools-bottom')), findsNothing);
  });

  testWidgets('tablet portrait also counts as desktop', (tester) async {
    await pumpEditor(tester, const Size(768, 1024));
    expect(find.byKey(const ValueKey('board-tools-side')), findsOneWidget);
  });

  testWidgets('small phone keeps every bottom control on screen', (
    tester,
  ) async {
    await pumpEditor(tester, const Size(360, 640));
    expect(find.byKey(const ValueKey('board-tools-bottom')), findsOneWidget);
    expect(find.byTooltip('撤销'), findsOneWidget);
    expect(find.byTooltip('裁剪'), findsOneWidget);
    expect(find.byTooltip('录制'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drawing replaces the empty hint and supports undo', (
    tester,
  ) async {
    await pumpEditor(tester, const Size(1280, 900));
    expect(find.text('在这里写下你的问题'), findsOneWidget);

    final gesture = await tester.startGesture(const Offset(300, 300));
    await tester.pump();
    await gesture.moveTo(const Offset(360, 340));
    await tester.pump();
    await gesture.moveTo(const Offset(420, 320));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('在这里写下你的问题'), findsNothing);
    await tester.tap(find.byTooltip('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('在这里写下你的问题'), findsOneWidget);
  });

  testWidgets('saving an empty board explains instead of writing a ZIP', (
    tester,
  ) async {
    await pumpEditor(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('board-save')));
    await tester.pumpAndSettle();
    expect(find.text('画板还是空的，先写点什么吧'), findsOneWidget);
  });

  testWidgets('submit mode uses the 提交 action', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: BoardEditorPage(
          sessionId: '8872',
          submit: BoardSubmitRequest(onSubmit: (zip, png) async => null),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('提交'), findsOneWidget);
    expect(find.text('保存'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('board-save')));
    await tester.pumpAndSettle();
    expect(find.text('画板还是空的，先写点什么吧'), findsOneWidget);
  });

  testWidgets('selecting an object shows the action list under it', (
    tester,
  ) async {
    await pumpEditor(tester, const Size(1280, 900));
    final gesture = await tester.startGesture(const Offset(600, 300));
    await tester.pump();
    await gesture.moveTo(const Offset(760, 360));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('选择'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(680, 330));
    await tester.pumpAndSettle();

    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('在这里写下你的问题'), findsOneWidget);
  });
}
