import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quiz.dart';
import 'package:zhongyu_toolbox/features/study/quiz_controller.dart';
import 'package:zhongyu_toolbox/features/study/quiz_page.dart';

QuizQuestion _choice({
  int status = 0,
  bool correct = false,
  String submitted = '',
}) {
  return QuizQuestion(
    id: 'q1',
    questionType: 0,
    // 空题干 / 答案解析，测试里不挂 WebView。
    content: '',
    answer: '["C"]',
    analysis: '',
    extra: '{"options":["A","B","C","D"]}',
    status: status,
    correct: correct,
    answerSubmited: submitted,
    answerEx: '',
  );
}

QuizQuestion _essay({int status = 0, bool correct = false}) {
  return QuizQuestion(
    id: 'q2',
    questionType: 2,
    content: '',
    answer: '',
    analysis: '',
    extra: '{}',
    status: status,
    correct: correct,
    answerSubmited: '',
    answerEx: '',
  );
}

QuizDetail _detail(List<QuizQuestion> questions, {int score = 0}) {
  return QuizDetail(
    quizId: 1,
    groupId: 2651,
    title: '11',
    questions: questions,
    score: score,
    updateTime: '',
  );
}

class _FakeQuizApi extends QuizApi {
  _FakeQuizApi({
    required this.startDetail,
    QuizDetail? showDetail,
    this.completeResult = const QuizProgress(
      quizId: 1,
      groupId: 2651,
      progress: 100,
      questions: <QuizQuestionProgress>[],
    ),
  }) : showDetail = showDetail ?? startDetail;

  QuizDetail startDetail;
  QuizDetail showDetail;
  QuizProgress completeResult;
  final List<Map<String, dynamic>> updates = <Map<String, dynamic>>[];

  @override
  Future<QuizDetail> startQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
  }) async => startDetail;

  @override
  Future<QuizDetail> showQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
  }) async => showDetail;

  @override
  Future<void> updateQuiz({
    required int quizId,
    required int groupId,
    required String questionId,
    required bool correct,
    String? answer,
    String? answerEx,
  }) async {
    updates.add(<String, dynamic>{
      'quizId': quizId,
      'groupId': groupId,
      'questionId': questionId,
      'correct': correct,
      'answer': answer,
      'answerEx': answerEx,
    });
  }

  @override
  Future<QuizProgress> completeQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
    required int quizId,
  }) async => completeResult;
}

Widget _host({
  required _FakeQuizApi api,
  QuizMode mode = QuizMode.practice,
  bool statistic = false,
  ValueChanged<QuizCompletion>? onCompleted,
}) {
  return MaterialApp(
    home: QuizPage(
      courseId: 603,
      catalogId: 20190,
      groupId: 2651,
      initialMode: mode,
      statistic: statistic,
      api: api,
      onCompleted: onCompleted,
    ),
  );
}

void main() {
  testWidgets('做题页：答案显示 / 隐藏，选择题提交后自动判分', (tester) async {
    final api = _FakeQuizApi(startDetail: _detail(<QuizQuestion>[_choice()]));
    await tester.pumpWidget(_host(api: api));
    await tester.pumpAndSettle();

    expect(find.text('习题'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
    expect(find.text('参考答案'), findsOneWidget);
    expect(find.text('正确选项：C'), findsOneWidget);
    expect(find.text('第 1 / 1 题'), findsOneWidget);

    // 默认显示答案，可切换隐藏。
    await tester.tap(find.text('隐藏答案'));
    await tester.pumpAndSettle();
    expect(find.text('参考答案'), findsNothing);
    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();
    expect(find.text('参考答案'), findsOneWidget);

    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('提交答案'));
    await tester.pumpAndSettle();

    expect(api.updates, hasLength(1));
    expect(api.updates.single['answer'], 'A');
    expect(api.updates.single['correct'], isFalse);
    expect(find.byIcon(Icons.cancel), findsOneWidget);
    expect(find.text('重新作答'), findsOneWidget);
  });

  testWidgets('做题页：切换到大题时画板 / 自评 / 提交按钮可见', (tester) async {
    final api = _FakeQuizApi(
      startDetail: _detail(<QuizQuestion>[_choice(), _essay()]),
    );
    await tester.pumpWidget(_host(api: api));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('下一题'));
    await tester.pumpAndSettle();

    expect(find.text('在画板作答'), findsOneWidget);
    expect(find.text('做对了'), findsOneWidget);
    expect(find.text('做错了'), findsOneWidget);
    final submit = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '提交作答'),
    );
    expect(submit.onPressed, isNull);
    expect(find.text('第 2 / 2 题'), findsOneWidget);
  });

  testWidgets('完成练习后进入查看模式并回调完成数据', (tester) async {
    QuizCompletion? completion;
    final api = _FakeQuizApi(
      startDetail: _detail(<QuizQuestion>[_choice()]),
      showDetail: _detail(<QuizQuestion>[
        _choice(status: 1, correct: true, submitted: 'C'),
      ], score: 100),
      completeResult: const QuizProgress(
        quizId: 1,
        groupId: 2651,
        progress: 100,
        questions: <QuizQuestionProgress>[
          QuizQuestionProgress(
            questionId: 'q1',
            status: 1,
            correct: true,
            answer: 'C',
            answerEx: '',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      _host(api: api, onCompleted: (value) => completion = value),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('C'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('提交答案'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    // 等提交成功的 SnackBar 消失，避免挡住底部完成按钮。
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成练习'));
    await tester.pumpAndSettle();

    expect(completion, isNotNull);
    expect(completion!.groupId, 2651);
    expect(completion!.progress, 100);
    expect(completion!.status, 2);
    expect(find.text('习题解析'), findsOneWidget);
    expect(find.text('隐藏答案'), findsNothing);
    expect(find.text('完成练习'), findsNothing);
    expect(find.text('重新作答'), findsNothing);
    expect(find.text('参考答案'), findsOneWidget);
  });

  testWidgets('查看习题：直接展开答案，习题分析标题', (tester) async {
    final api = _FakeQuizApi(
      startDetail: _detail(<QuizQuestion>[_choice()]),
      showDetail: _detail(<QuizQuestion>[
        _choice(status: 1, correct: false, submitted: 'A'),
      ], score: 100),
    );
    await tester.pumpWidget(
      _host(api: api, mode: QuizMode.review, statistic: true),
    );
    await tester.pumpAndSettle();

    expect(find.text('习题分析'), findsOneWidget);
    expect(find.byIcon(Icons.cancel), findsOneWidget);
    expect(find.text('参考答案'), findsOneWidget);
    expect(find.text('显示答案'), findsNothing);
    expect(find.text('完成练习'), findsNothing);
    expect(find.text('重新作答'), findsNothing);
  });

  testWidgets('桌面端查看习题分两栏：左题目解析，右我的作答', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final api = _FakeQuizApi(
      startDetail: _detail(<QuizQuestion>[_choice()]),
      showDetail: _detail(<QuizQuestion>[
        _choice(status: 1, correct: false, submitted: 'A'),
      ], score: 100),
    );
    await tester.pumpWidget(_host(api: api, mode: QuizMode.review));
    await tester.pumpAndSettle();

    final left = find.byKey(const ValueKey<String>('quiz-desktop-question'));
    final right = find.byKey(const ValueKey<String>('quiz-desktop-answer'));
    expect(left, findsOneWidget);
    expect(right, findsOneWidget);
    expect(find.text('参考答案'), findsOneWidget);
    expect(find.text('我的作答'), findsOneWidget);
    expect(find.text('已提交：A'), findsOneWidget);
    // 左右两栏并排，右栏在左栏右侧。
    expect(tester.getCenter(right).dx, greaterThan(tester.getCenter(left).dx));
  });
}
