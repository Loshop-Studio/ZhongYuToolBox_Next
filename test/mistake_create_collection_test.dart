import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/assessment/mistake_widgets.dart';

Widget _host() {
  return MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () => createMistakeCollection(context),
            child: const Text('新建'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('移动端新建错题集走底部抽屉', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host());
    await tester.tap(find.text('新建'));
    await tester.pumpAndSettle();

    expect(find.text('添加错题集'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    // 空输入时创建按钮禁用。
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '创建'))
          .onPressed,
      isNull,
    );

    await tester.enterText(find.byType(TextField), '期中错题');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '创建'))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('添加错题集'), findsNothing);
  });

  testWidgets('桌面端新建错题集仍用对话框', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host());
    await tester.tap(find.text('新建'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('添加错题集'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
}
