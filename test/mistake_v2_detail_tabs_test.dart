import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/assessment/mistake_v2_detail_view.dart';

Future<void> _pump(WidgetTester tester, Map<String, dynamic> detail) async {
  tester.view.physicalSize = const Size(600, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MistakeV2DetailView(
          itemId: '1451622',
          custom: true,
          detailLoader: (itemId, custom) async => detail,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('详情上下分栏：我的答案 / 补充讲解 / 笔记', (tester) async {
    await _pump(tester, {
      'questionId': 0,
      'qstPath': '/Question/View/0',
      'extraStems': <String>[],
      'note': '',
      'pictureNote': <String>[],
      'answerInfos': [
        {
          'number': 1,
          'examAnswers': ['A'],
          'examComments': ['B'],
          'revisingAnswers': ['C'],
          'revisingComments': ['D'],
        },
      ],
      'microClassToQuestionList': [
        {
          'name': '孙美华微课',
          'address': 'https://example.com/micro.zip',
          'snapshot': '',
        },
      ],
      'microClassToStudentList': <Map<String, dynamic>>[],
      'typicalRightAnswers': [
        {
          'answers': ['E'],
          'comments': ['思路清晰'],
          'fullname': '吴翌轩',
        },
      ],
      'typicalErrorAnswers': [
        {
          'answers': ['F'],
          'comments': ['概念混淆'],
        },
      ],
    });

    // 三个 tab 始终存在，且不是占满宽度的整行 tab。
    expect(find.text('我的答案'), findsOneWidget);
    expect(find.text('补充讲解'), findsOneWidget);
    expect(find.text('笔记'), findsOneWidget);
    // 自定义错题没有题目页，上半部分展示题干图片占位。
    expect(find.text('暂无题目图片'), findsOneWidget);

    // 我的答案：答案 / 订正答案 + 草稿字段。
    expect(find.text('答案'), findsOneWidget);
    expect(find.text('订正答案'), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
    expect(find.text('D'), findsOneWidget);

    await tester.tap(find.text('补充讲解'));
    await tester.pumpAndSettle();
    expect(find.text('微课'), findsOneWidget);
    expect(find.text('孙美华微课'), findsOneWidget);
    expect(find.text('优秀解答'), findsOneWidget);
    expect(find.text('吴翌轩'), findsOneWidget);
    expect(find.text('思路清晰'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('典型错误'),
      160,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('典型错误'), findsOneWidget);
    expect(find.text('概念混淆'), findsOneWidget);

    await tester.tap(find.text('笔记'));
    await tester.pumpAndSettle();
    expect(find.text('暂无笔记'), findsOneWidget);
  });

  testWidgets('选择题展示完整选项，用勾叉表示批改', (tester) async {
    await _pump(tester, {
      'questionId': 0,
      'qstPath': '/Question/View/0',
      'extraStems': <String>[],
      'note': '',
      'pictureNote': <String>[],
      'qstFlows': [
        {
          'number': 1,
          'qstType': 1,
          'options': ['A', 'B', 'C', 'D'],
        },
      ],
      'answerInfos': [
        {
          'number': 1,
          'examAnswers': ['A'],
          'examComments': ['B'],
          'revisingAnswers': ['B'],
          'revisingComments': ['B'],
        },
      ],
      'microClassToQuestionList': <Map<String, dynamic>>[],
      'microClassToStudentList': <Map<String, dynamic>>[],
      'typicalRightAnswers': <Map<String, dynamic>>[],
      'typicalErrorAnswers': <Map<String, dynamic>>[],
    });

    // 没选的 C、D 也要显示。
    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsNWidgets(2));
    expect(find.text('C'), findsOneWidget);
    expect(find.text('D'), findsOneWidget);
    // 选择题不再单独显示「批改」段。
    expect(find.text('批改'), findsNothing);
    // 答案 A 错：叉；正确答案 B 与订正 B：勾。
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
  });

  testWidgets('没有补充讲解时显示空态', (tester) async {
    await _pump(tester, {
      'questionId': 0,
      'qstPath': '/Question/View/0',
      'extraStems': <String>[],
      'note': '',
      'pictureNote': <String>[],
      'answerInfos': <Map<String, dynamic>>[],
      'microClassToQuestionList': <Map<String, dynamic>>[],
      'microClassToStudentList': <Map<String, dynamic>>[],
      'typicalRightAnswers': <Map<String, dynamic>>[],
      'typicalErrorAnswers': <Map<String, dynamic>>[],
    });

    await tester.tap(find.text('补充讲解'));
    await tester.pumpAndSettle();
    expect(find.text('这道题暂无补充讲解'), findsOneWidget);

    await tester.tap(find.text('我的答案'));
    await tester.pumpAndSettle();
    expect(find.text('这道题还没有作答记录'), findsOneWidget);
  });
}
