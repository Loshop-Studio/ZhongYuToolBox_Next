import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/assessment/exam_question_view.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(height: 460, child: child)),
);

void main() {
  testWidgets('未作答：头部标「未作答」，每空显示占位和得分', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          detail: {
            'examAnswered': false,
            'totalScore': 5.0,
            'totalAnswerScore': 0.0,
            'qstFlows': [
              {'uuid': 'u1', 'number': 1, 'score': 5.0, 'getScore': 0.0},
            ],
            'answerList': <Map<String, dynamic>>[],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('我的答案'), findsOneWidget);
    expect(find.text('未作答'), findsOneWidget);
    // 整题没作答，答案 / 订正答案那一块不显示
    expect(find.text('—'), findsNothing);
    expect(find.text('答案'), findsNothing);
  });

  testWidgets('选择题：显示完整选项与得分', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          detail: {
            'examAnswered': true,
            'totalScore': 6.0,
            'totalAnswerScore': 6.0,
            'qstFlows': [
              {
                'uuid': 'u1',
                'number': 1,
                'score': 6.0,
                'getScore': 6.0,
                'options': ['A', 'B', 'C', 'D'],
              },
            ],
            'answerList': [
              {
                'uuid': 'u1',
                'number': 1,
                'examAnswers': ['A', 'C', 'D'],
                'score': 6.0,
                'result': 1,
              },
            ],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
    expect(find.text('D'), findsOneWidget);
    expect(find.text('6 / 6'), findsWidgets);
    expect(find.text('未作答'), findsNothing);
  });

  testWidgets('订正过的题：答案与订正答案两段都显示', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          detail: {
            'examAnswered': true,
            'revisingAnswerd': true,
            'totalScore': 2.0,
            'totalAnswerScore': 0.0,
            'qstFlows': [
              {
                'uuid': 'u1',
                'number': 1,
                'score': 2.0,
                'getScore': 0.0,
                'options': ['A', 'B', 'C', 'D'],
              },
            ],
            'answerList': [
              {
                'uuid': 'u1',
                'number': 1,
                'examAnswers': ['C'],
                'examComments': ['A'],
                'revisingAnswers': ['A'],
                'revisingComments': ['A'],
                'score': 0.0,
                'result': 4,
              },
            ],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('答案'), findsOneWidget);
    expect(find.text('订正答案'), findsOneWidget);
    // 正确答案 A 在「答案」里标一次，订正答案又是 A
    expect(find.text('A'), findsNWidgets(2));
    expect(find.text('C'), findsOneWidget);
  });

  testWidgets('解答题：两空分别计分，未作答的空显示占位', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          detail: {
            'examAnswered': true,
            'totalScore': 12.0,
            'totalAnswerScore': 6.0,
            'qstFlows': [
              {'uuid': 'u1', 'number': 1, 'score': 6.0, 'getScore': 6.0},
              {'uuid': 'u2', 'number': 2, 'score': 6.0, 'getScore': 0.0},
            ],
            'answerList': [
              {
                'uuid': 'u1',
                'number': 1,
                'examAnswers': [
                  'http://ezy-sxz.oss-cn-hangzhou.aliyuncs.com/answer.webp',
                ],
                'score': 6.0,
                'result': 1,
              },
              {
                'uuid': 'u2',
                'number': 2,
                'examAnswers': <String>[],
                'score': 0.0,
                'result': 3,
              },
            ],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('第 1 问'), findsOneWidget);
    expect(find.text('第 2 问'), findsOneWidget);
    expect(find.text('6 / 6'), findsWidgets);
    expect(find.text('0 / 6'), findsWidgets);
  });

  testWidgets('判断题：接口给 ["√","×"] 时两项都显示', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          detail: {
            'examAnswered': true,
            'totalScore': 1.0,
            'totalAnswerScore': 1.0,
            'qstFlows': [
              {
                'uuid': 'u1',
                'number': 1,
                'score': 1.0,
                'getScore': 1.0,
                'qstType': 0,
                'options': ['√', '×'],
              },
            ],
            'answerList': [
              {
                'uuid': 'u1',
                'number': 1,
                'examAnswers': ['√'],
                'examComments': ['√'],
                'score': 1.0,
              },
            ],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('√'), findsWidgets);
    expect(find.text('×'), findsOneWidget);
  });

  testWidgets('answerList 缺失时用 qstAnswers 兜底', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          detail: {
            'examAnswered': true,
            'qstFlows': [
              {
                'uuid': 'u1',
                'number': 1,
                'score': 5.0,
                'qstType': 0,
                'options': ['A', 'B', 'C', 'D'],
              },
            ],
            'answerList': <Map<String, dynamic>>[],
            'qstAnswers': [
              {'uuid': 'u1', 'answers': ['C'], 'pid': null},
            ],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final option in const ['A', 'B', 'C', 'D']) {
      expect(find.text(option), findsOneWidget);
    }
    expect(find.text('未作答'), findsNothing);
  });

  testWidgets('taskState=toDo 时即使有作答数据也按未作答显示', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          taskState: 0,
          detail: {
            'examAnswered': true,
            'totalScore': 5.0,
            'totalAnswerScore': 0.0,
            'qstFlows': [
              {'uuid': 'u1', 'number': 1, 'score': 5.0, 'getScore': 0.0},
            ],
            'answerList': [
              {
                'uuid': 'u1',
                'number': 1,
                'examAnswers': ['我的笔答'],
                'score': 0.0,
              },
            ],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('未作答'), findsOneWidget);
    expect(find.text('我的笔答'), findsNothing);
  });

  testWidgets('草稿：为空时显示空态，有内容时按段展示', (tester) async {
    await tester.pumpWidget(
      _host(const ExamDraftView(examDraft: '', revisingDraft: '')),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂无草稿'), findsOneWidget);

    await tester.pumpWidget(
      _host(
        const ExamDraftView(
          examDraft: '第一问写了一半',
          revisingDraft: '',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('作答草稿'), findsOneWidget);
    expect(find.text('第一问写了一半'), findsOneWidget);
    expect(find.text('订正草稿'), findsNothing);
  });

  testWidgets('未交卷的选择题显示作答区（完成本题 + 求讲解）', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          taskId: 23315692,
          questionId: 2467265,
          taskState: 0,
          detail: {
            'examAnswered': false,
            'askForHelp': false,
            'qstFlows': [
              {
                'uuid': 'u1',
                'number': 1,
                'score': 5.0,
                'qstType': 0,
                'options': ['A', 'B', 'C', 'D'],
              },
            ],
            'answerList': <Map<String, dynamic>>[],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('作答'), findsOneWidget);
    expect(find.text('完成本题'), findsOneWidget);
    expect(find.byIcon(Icons.live_help_outlined), findsOneWidget);
  });

  testWidgets('未交卷的解答题显示图片作答（选择作答图片）', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          taskId: 23315692,
          questionId: 2467278,
          taskState: 0,
          detail: {
            'examAnswered': false,
            'qstFlows': [
              {'uuid': 'u2', 'number': 1, 'score': 5.0, 'qstType': 3},
            ],
            'answerList': <Map<String, dynamic>>[],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('作答'), findsOneWidget);
    expect(find.text('选择作答图片'), findsOneWidget);
    expect(find.text('完成本题'), findsOneWidget);
    expect(find.byType(FilterChip), findsNothing);
  });

  testWidgets('未交卷但接口已有作答时，作答区回填选中', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          taskId: 23315692,
          questionId: 2467265,
          taskState: 0,
          detail: {
            'examAnswered': false,
            'qstFlows': [
              {
                'uuid': 'u1',
                'number': 1,
                'score': 5.0,
                'qstType': 0,
                'options': ['A', 'B', 'C', 'D'],
              },
            ],
            'answerList': <Map<String, dynamic>>[],
            'qstAnswers': [
              {'uuid': 'u1', 'answers': ['C'], 'pid': null},
            ],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'C'),
    );
    expect(chip.selected, isTrue);
  });

  testWidgets('已交卷不再显示作答区', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          taskId: 23315692,
          questionId: 2467265,
          taskState: 6,
          detail: {
            'examAnswered': true,
            'qstFlows': [
              {
                'uuid': 'u1',
                'number': 1,
                'score': 5.0,
                'qstType': 0,
                'options': ['A', 'B', 'C', 'D'],
              },
            ],
            'answerList': [
              {
                'uuid': 'u1',
                'number': 1,
                'examAnswers': ['B'],
                'examComments': ['B'],
                'score': 5.0,
              },
            ],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('完成本题'), findsNothing);
  });

  testWidgets('面板很矮时作答区可滚动，不溢出', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 380,
            height: 120,
            child: ExamAnswerView(
              taskId: 23315692,
              questionId: 2467278,
              taskState: 0,
              detail: {
                'examAnswered': false,
                'qstFlows': [
                  {'uuid': 'u2', 'number': 1, 'score': 5.0, 'qstType': 3},
                ],
                'answerList': <Map<String, dynamic>>[],
              },
              loading: false,
              error: null,
              onRetry: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('解答题作答挂在 subQuestions.uuid 上时也能显示', (tester) async {
    Map<String, dynamic> flow(int n) => {
      'uuid': 'f$n',
      'number': n,
      'score': 5.0,
      'getScore': 0.0,
      'qstType': 0,
      'options': null,
      'subQuestions': [
        {'uuid': 's$n', 'number': 1, 'score': 5.0, 'getScore': 5.0},
      ],
    };
    Map<String, dynamic> answer(int n) => {
      'uuid': 's$n',
      'number': 1,
      'examAnswers': ['http://ezy-sxz.oss-cn-hangzhou.aliyuncs.com/a$n.webp'],
      'examComments': ['corrected'],
      'score': 5.0,
      'result': 1,
    };

    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          taskId: 23315692,
          questionId: 2467278,
          taskState: 2,
          detail: {
            'examAnswered': true,
            'totalScore': 10.0,
            'totalAnswerScore': 10.0,
            'qstFlows': [flow(1), flow(2)],
            'answerList': [answer(1), answer(2)],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('第 1 问'), findsOneWidget);
    expect(find.text('第 2 问'), findsOneWidget);
    expect(find.text('5 / 5'), findsWidgets);
    expect(find.text('未作答'), findsNothing);
  });

  testWidgets('草稿字段是图片 URL 时按图片渲染', (tester) async {
    await tester.pumpWidget(
      _host(
        const ExamDraftView(
          examDraft:
              'http://ezy-sxz.oss-cn-hangzhou.aliyuncs.com/eval_v2/res/a/draft_x.webp',
          revisingDraft: '',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('作答草稿'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
  });

  test('解答题提交用子题 uuid，选择题用 flow uuid', () {
    expect(
      ExamAnswerView.answerUuid({
        'uuid': 'flow-uuid',
        'subQuestions': [
          {'uuid': 'sub-uuid'},
        ],
      }),
      'sub-uuid',
    );
    expect(
      ExamAnswerView.answerUuid({'uuid': 'flow-uuid', 'subQuestions': null}),
      'flow-uuid',
    );
    expect(ExamAnswerView.answerUuid(null), '');
  });

  testWidgets('填空题：一题多空，每空各自上传一张作答图', (tester) async {
    final flows = [
      for (var i = 1; i <= 3; i++)
        {
          'uuid': 'u$i',
          'number': i,
          'score': 5.0,
          'qstType': 4,
          'options': null,
          'subQuestions': null,
        },
    ];
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          taskId: 23315692,
          questionId: 2607311,
          taskState: 0,
          detail: {
            'examAnswered': false,
            'itemType': 4,
            'qstFlows': flows,
            'answerList': <Map<String, dynamic>>[],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('第 1 空'), findsOneWidget);
    expect(find.text('第 3 空'), findsOneWidget);
    // 每个小问各自一个上传入口
    expect(find.text('上传作答图'), findsNWidgets(3));
  });

  testWidgets('订正模式：已作答也显示订正作答区', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          taskId: 23315692,
          questionId: 2467265,
          taskState: 3,
          detail: {
            'examAnswered': true,
            'qstFlows': [
              {
                'uuid': 'u1',
                'number': 1,
                'score': 5.0,
                'qstType': 0,
                'options': ['A', 'B', 'C', 'D'],
              },
            ],
            'answerList': [
              {
                'uuid': 'u1',
                'number': 1,
                'examAnswers': ['C'],
                'examComments': ['A'],
                'score': 0.0,
              },
            ],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 订正模式下文案换成「订正 / 完成订正」
    expect(find.text('订正'), findsOneWidget);
    expect(find.text('完成订正'), findsOneWidget);
    expect(find.text('作答'), findsNothing);
    expect(find.byType(FilterChip), findsNWidgets(4));
  });

  testWidgets('订正模式：满分的题不显示订正区', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          taskId: 23315692,
          questionId: 2467273,
          taskState: 3,
          detail: {
            'examAnswered': true,
            'totalScore': 3.0,
            'totalAnswerScore': 3.0,
            'qstFlows': [
              {
                'uuid': 'u1',
                'number': 1,
                'score': 3.0,
                'qstType': 0,
                'options': ['A', 'B', 'C', 'D'],
              },
            ],
            'answerList': [
              {
                'uuid': 'u1',
                'number': 1,
                'examAnswers': ['C'],
                'examComments': ['C'],
                'score': 3.0,
              },
            ],
          },
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('完成订正'), findsNothing);
    expect(find.text('订正'), findsNothing);
  });

  testWidgets('没有作答数据时显示空态', (tester) async {
    await tester.pumpWidget(
      _host(
        ExamAnswerView(
          detail: null,
          loading: false,
          error: null,
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂无作答记录'), findsOneWidget);
  });
}
