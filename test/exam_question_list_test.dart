import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/api/exam_api.dart';
import 'package:zhongyu_toolbox/data/models/exam.dart';
import 'package:zhongyu_toolbox/features/assessment/exam_question_view.dart';

Map<String, dynamic> _question(int id, int number, {double score = 5}) => {
  'id': id,
  'number': number,
  'score': score,
};

Map<String, dynamic> _task() => {
  'groups': [
    {
      'number': 1,
      'name': '单选题',
      'score': 10.0,
      'questions': [_question(101, 1), _question(102, 2)],
    },
    {
      'number': 2,
      'name': '解答题',
      'score': 25.0,
      'questions': [_question(201, 3, score: 25)],
    },
    {
      'number': 3,
      'name': '空大题',
      'score': 0.0,
      'questions': <Map<String, dynamic>>[],
    },
  ],
};

void main() {
  group('ExamApi.groupsOf', () {
    test('按大题分组，丢掉空大题', () {
      final groups = ExamApi.groupsOf(_task());
      expect(groups.length, 2);
      expect(groups.first.name, '单选题');
      expect(groups.first.count, 2);
      expect(groups.first.questions.first.number, 1);
      expect(groups.first.questions.first.score, 5);
      expect(groups.last.questions.single.id, 201);
    });

    test('没有 groups 时返回空列表', () {
      expect(ExamApi.groupsOf(<String, dynamic>{}), isEmpty);
      expect(ExamApi.groupsOf({'groups': 'oops'}), isEmpty);
    });
  });

  testWidgets('渲染「一、单选题（共2题，共10.0分）」和题号气泡', (tester) async {
    final selected = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExamGroupedQuestionList(
            groups: ExamApi.groupsOf(_task()),
            onSelect: selected.add,
            wrongIds: const {102},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('一、单选题（共2题，共10.0分）'), findsOneWidget);
    expect(find.text('二、解答题（共1题，共25.0分）'), findsOneWidget);
    expect(find.text('空大题'), findsNothing);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.text('2'));
    expect(selected, [102]);
  });

  testWidgets('开启答案标注时，题号下方显示灰色答案', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExamGroupedQuestionList(
            groups: ExamApi.groupsOf(_task()),
            onSelect: (_) {},
            answers: const {101: 'B', 102: 'A、C'},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('B'), findsOneWidget);
    expect(find.text('A、C'), findsOneWidget);
  });

  testWidgets('求过讲解的题在左下角打标记', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExamGroupedQuestionList(
            groups: ExamApi.groupsOf(_task()),
            onSelect: (_) {},
            helpIds: const {101},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('?'), findsOneWidget);
  });

  testWidgets('待订正的题在左上角打「订」标记', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExamGroupedQuestionList(
            groups: ExamApi.groupsOf(_task()),
            onSelect: (_) {},
            reviseIds: const {101},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('订'), findsOneWidget);
  });

  testWidgets('已订正的题左上角打勾，不再显示「订」', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExamGroupedQuestionList(
            groups: ExamApi.groupsOf(_task()),
            onSelect: (_) {},
            reviseIds: const {101},
            revisedIds: const {101},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(find.text('订'), findsNothing);
  });

  testWidgets('没有题目时显示空态', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExamGroupedQuestionList(
            groups: const <ExamGroup>[],
            onSelect: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂无题目'), findsOneWidget);
  });
}
