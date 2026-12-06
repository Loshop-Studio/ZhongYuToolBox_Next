import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/assessment/exam_paper_answer_page.dart';

void main() {
  final paper = <String, dynamic>{
    'groupDetails': [
      {
        'groupId': 1,
        'number': '一',
        'title': '单选题',
        'questionDetails': [
          {
            'questionId': 11,
            'number': '1',
            'score': 5.0,
            'gotScore': 0.0,
            'studentAnswers': [
              {
                'uuid': 'u1',
                'number': '1',
                'result': 3,
                'answers': ['D'],
                'comments': ['corrected'],
              },
            ],
            'standardAnswers': [
              {
                'uuid': 'u1',
                'number': '1',
                'answers': ['C'],
              },
            ],
            'revisingAnswers': [
              {
                'uuid': 'u1',
                'number': '1',
                'answers': ['C'],
              },
            ],
          },
          {
            'questionId': 12,
            'number': '2',
            'score': 5.0,
            'gotScore': 5.0,
            'studentAnswers': [
              {
                'uuid': 'u2',
                'number': '1',
                'result': 1,
                'answers': ['√'],
                'comments': ['√'],
              },
            ],
            'standardAnswers': <Map<String, dynamic>>[],
            'revisingAnswers': <Map<String, dynamic>>[],
          },
        ],
      },
      {
        'groupId': 2,
        'number': '二',
        'title': '判断题',
        'questionDetails': [
          {
            'questionId': 13,
            'number': '3',
            'score': 5.0,
            'gotScore': 5.0,
            'studentAnswers': [
              {
                'uuid': 'u3',
                'number': '1',
                'result': 1,
                'answers': ['×'],
                'comments': ['×'],
              },
            ],
            'standardAnswers': <Map<String, dynamic>>[],
            'revisingAnswers': <Map<String, dynamic>>[],
          },
        ],
      },
    ],
  };

  Widget host(Map<String, dynamic> data) => MaterialApp(
    home: ExamStudentPaperPage(
      examId: 1,
      studentId: 2,
      title: '张三 的答卷',
      initialPaper: data,
    ),
  );

  testWidgets('大题标题只出现一次，答案直接铺开', (tester) async {
    await tester.pumpWidget(host(paper));
    await tester.pumpAndSettle();

    expect(find.text('一、单选题'), findsOneWidget);
    expect(find.text('二、判断题'), findsOneWidget);
    expect(find.text('第 1 题'), findsOneWidget);
    expect(find.text('第 2 题'), findsOneWidget);
    expect(find.text('第 3 题'), findsOneWidget);

    // 答案在列表里直接显示，不再进二级页面
    expect(find.text('我的答案'), findsNWidgets(3));
    expect(find.text('标准答案'), findsOneWidget);
    expect(find.text('订正答案'), findsOneWidget);
    expect(find.text('D'), findsOneWidget);
    expect(find.text('C'), findsWidgets);
  });

  testWidgets('空答卷显示提示', (tester) async {
    await tester.pumpWidget(host(const <String, dynamic>{}));
    await tester.pumpAndSettle();
    expect(find.textContaining('接口没有返回这位学生的答卷'), findsOneWidget);
  });
}
