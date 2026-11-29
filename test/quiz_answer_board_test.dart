import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/study/quiz_answer_board_page.dart';

void main() {
  testWidgets('答题画板：手写、撤销、清空', (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: QuizAnswerBoardPage()));
    await tester.pumpAndSettle();

    expect(find.text('画板作答'), findsOneWidget);
    final board = find.byKey(const ValueKey<String>('quiz-answer-board'));
    expect(board, findsOneWidget);

    IconButton undoButton() =>
        tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.undo));
    IconButton clearButton() => tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.delete_outline),
    );

    // 没有笔迹时撤销 / 清空不可用。
    expect(undoButton().onPressed, isNull);
    expect(clearButton().onPressed, isNull);

    await tester.drag(board, const Offset(160, 120));
    await tester.pumpAndSettle();
    expect(undoButton().onPressed, isNotNull);
    expect(clearButton().onPressed, isNotNull);

    await tester.tap(find.byTooltip('撤销'));
    await tester.pumpAndSettle();
    expect(undoButton().onPressed, isNull);

    await tester.drag(board, const Offset(80, 60));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('清空'));
    await tester.pumpAndSettle();
    expect(undoButton().onPressed, isNull);
    expect(clearButton().onPressed, isNull);
  });
}
