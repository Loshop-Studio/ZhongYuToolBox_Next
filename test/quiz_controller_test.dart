import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/network/api_exception.dart';
import 'package:zhongyu_toolbox/data/models/quiz.dart';
import 'package:zhongyu_toolbox/features/study/quiz_controller.dart';

QuizQuestion _choice({
  String id = 'q1',
  int status = 0,
  bool correct = false,
  String submitted = '',
}) {
  return QuizQuestion(
    id: id,
    questionType: 0,
    content: '<p>下列物质不能用化合反应制得的是</p>',
    answer: '["C"]',
    analysis: '<p>解析</p>',
    extra: '{"options":["A","B","C","D"]}',
    status: status,
    correct: correct,
    answerSubmited: submitted,
    answerEx: '',
  );
}

QuizQuestion _essay({
  String id = 'q2',
  int status = 0,
  bool correct = false,
  String answerEx = '',
}) {
  return QuizQuestion(
    id: id,
    questionType: 2,
    content: '<p>写出化学方程式</p>',
    answer: '<p>2FeCl2+Cl2=2FeCl3</p>',
    analysis: '<p></p>',
    extra: '{}',
    status: status,
    correct: correct,
    answerSubmited: '',
    answerEx: answerEx,
  );
}

QuizDetail _detail(List<QuizQuestion> questions, {int score = 0}) {
  return QuizDetail(
    quizId: 1,
    groupId: 2651,
    title: '11',
    questions: questions,
    score: score,
    updateTime: '2026-11-29T01:33:12',
  );
}

class _FakeQuizApi extends QuizApi {
  _FakeQuizApi({
    required this.startDetail,
    QuizDetail? showDetail,
    QuizProgress? completeResult,
    this.showThrows = false,
  }) : showDetail = showDetail ?? startDetail,
       completeResult =
           completeResult ??
           const QuizProgress(
             quizId: 1,
             groupId: 2651,
             progress: 100,
             questions: <QuizQuestionProgress>[],
           );

  QuizDetail startDetail;
  QuizDetail showDetail;
  QuizProgress completeResult;
  bool showThrows;

  final List<String> calls = <String>[];
  final List<Map<String, dynamic>> updates = <Map<String, dynamic>>[];

  @override
  Future<QuizDetail> startQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
  }) async {
    calls.add('start');
    return startDetail;
  }

  @override
  Future<QuizDetail> showQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
  }) async {
    calls.add('show');
    if (showThrows) throw ApiException('暂无作答记录');
    return showDetail;
  }

  @override
  Future<void> updateQuiz({
    required int quizId,
    required int groupId,
    required String questionId,
    required bool correct,
    String? answer,
    String? answerEx,
  }) async {
    calls.add('update');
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
  }) async {
    calls.add('complete');
    return completeResult;
  }
}

void main() {
  test('做题模式从第一道未答题开始，选择题按答案自动判分', () async {
    final api = _FakeQuizApi(
      startDetail: _detail(<QuizQuestion>[
        _choice(id: 'q1'),
        _choice(id: 'q3', status: 1, correct: false, submitted: 'A'),
      ]),
    );
    final controller = QuizController(
      courseId: 603,
      catalogId: 20190,
      groupId: 2651,
      api: api,
    );
    await controller.load();

    expect(api.calls, <String>['start']);
    expect(controller.mode, QuizMode.practice);
    expect(controller.currentIndex, 0);
    expect(controller.revealAnswer, isTrue);
    expect(controller.quiz?.questions.first.optionLabels, hasLength(4));

    controller.selectChoice(controller.currentQuestion!, 'C');
    expect(controller.selectedChoices(controller.currentQuestion!), {'C'});
    final correct = await controller.submitChoice(controller.currentQuestion!);

    expect(correct, isTrue);
    expect(api.updates.single['answer'], 'C');
    expect(api.updates.single['correct'], isTrue);
    expect(controller.quiz?.questions.first.status, 1);
    expect(controller.quiz?.questions.first.correct, isTrue);
    expect(controller.quiz?.answeredCount, 2);
    controller.dispose();
  });

  test('选择题选错时提交 correct=false', () async {
    final api = _FakeQuizApi(startDetail: _detail(<QuizQuestion>[_choice()]));
    final controller = QuizController(
      courseId: 603,
      catalogId: 20190,
      groupId: 2651,
      api: api,
    );
    await controller.load();
    controller.selectChoice(controller.currentQuestion!, 'A');
    final correct = await controller.submitChoice(controller.currentQuestion!);

    expect(correct, isFalse);
    expect(api.updates.single['answer'], 'A');
    expect(api.updates.single['correct'], isFalse);
    expect(controller.quiz?.questions.first.correct, isFalse);
    controller.dispose();
  });

  test('大题提交画板图片和自评结果；未选画板不能提交', () async {
    final api = _FakeQuizApi(startDetail: _detail(<QuizQuestion>[_essay()]));
    final controller = QuizController(
      courseId: 603,
      catalogId: 20190,
      groupId: 2651,
      api: api,
    );
    await controller.load();

    await expectLater(
      controller.submitEssay(
        controller.currentQuestion!,
        answerEx: '',
        correct: true,
      ),
      throwsA(isA<ApiException>()),
    );

    controller.setEssayCorrect(controller.currentQuestion!, false);
    await controller.submitEssay(
      controller.currentQuestion!,
      answerEx: 'http://example.com/answer.png',
      correct: controller.essayCorrectFor(controller.currentQuestion!),
    );

    expect(api.updates.single['answerEx'], 'http://example.com/answer.png');
    expect(api.updates.single['correct'], isFalse);
    expect(controller.quiz?.questions.first.status, 1);
    expect(
      controller.quiz?.questions.first.answerEx,
      'http://example.com/answer.png',
    );
    controller.dispose();
  });

  test('重新作答会清掉本地提交状态', () async {
    final api = _FakeQuizApi(startDetail: _detail(<QuizQuestion>[_choice()]));
    final controller = QuizController(
      courseId: 603,
      catalogId: 20190,
      groupId: 2651,
      api: api,
    );
    await controller.load();
    controller.selectChoice(controller.currentQuestion!, 'C');
    await controller.submitChoice(controller.currentQuestion!);

    controller.resetQuestion(controller.currentQuestion!);
    expect(controller.quiz?.questions.first.status, 0);
    expect(controller.selectedChoices(controller.currentQuestion!), isEmpty);
    controller.dispose();
  });

  test('查看模式直接调用 showQuiz，并始终展开答案', () async {
    final api = _FakeQuizApi(
      startDetail: _detail(<QuizQuestion>[_choice()]),
      showDetail: _detail(<QuizQuestion>[
        _choice(status: 1, correct: false, submitted: 'A'),
      ], score: 100),
    );
    final controller = QuizController(
      courseId: 603,
      catalogId: 20190,
      groupId: 2651,
      mode: QuizMode.review,
      api: api,
    );
    await controller.load();

    expect(api.calls, <String>['show']);
    expect(controller.mode, QuizMode.review);
    expect(controller.revealAnswer, isTrue);
    controller.toggleAnswer();
    expect(controller.revealAnswer, isTrue);
    controller.dispose();
  });

  test('showQuiz 无数据时回退 startQuiz 做只读展示', () async {
    final api = _FakeQuizApi(
      startDetail: _detail(<QuizQuestion>[_choice()]),
      showThrows: true,
    );
    final controller = QuizController(
      courseId: 603,
      catalogId: 20190,
      groupId: 2651,
      mode: QuizMode.review,
      api: api,
    );
    await controller.load();

    expect(api.calls, <String>['show', 'start']);
    expect(controller.quiz, isNotNull);
    expect(controller.mode, QuizMode.review);
    controller.dispose();
  });

  test('完成习题后切到查看模式并同步服务端状态', () async {
    final startDetail = _detail(<QuizQuestion>[_choice(), _essay(id: 'q2')]);
    final showDetail = _detail(<QuizQuestion>[
      _choice(status: 1, correct: true, submitted: 'C'),
      _essay(id: 'q2', status: 1, correct: true, answerEx: 'http://x/a.png'),
    ], score: 100);
    final api = _FakeQuizApi(
      startDetail: startDetail,
      showDetail: showDetail,
      completeResult: QuizProgress(
        quizId: 1,
        groupId: 2651,
        progress: 100,
        questions: const <QuizQuestionProgress>[
          QuizQuestionProgress(
            questionId: 'q1',
            status: 1,
            correct: true,
            answer: 'C',
            answerEx: '',
          ),
          QuizQuestionProgress(
            questionId: 'q2',
            status: 1,
            correct: true,
            answer: '',
            answerEx: 'http://x/a.png',
          ),
        ],
      ),
    );
    final controller = QuizController(
      courseId: 603,
      catalogId: 20190,
      groupId: 2651,
      api: api,
    );
    await controller.load();
    controller.selectChoice(controller.currentQuestion!, 'C');
    await controller.submitChoice(controller.currentQuestion!);

    final progress = await controller.complete();

    expect(progress.progress, 100);
    expect(api.calls, containsAllInOrder(<String>['complete', 'show']));
    expect(controller.mode, QuizMode.review);
    expect(controller.completed, isTrue);
    expect(controller.progress, 100);
    expect(controller.quiz?.score, 100);
    expect(controller.quiz?.questions[1].answerEx, 'http://x/a.png');
    controller.dispose();
  });

  test('做题模式下全部题目已答时自动进入查看模式', () async {
    final api = _FakeQuizApi(
      startDetail: _detail(<QuizQuestion>[
        _choice(status: 1, correct: true, submitted: 'C'),
      ]),
    );
    final controller = QuizController(
      courseId: 603,
      catalogId: 20190,
      groupId: 2651,
      api: api,
    );
    await controller.load();

    expect(api.calls, <String>['start']);
    expect(controller.mode, QuizMode.review);
    expect(controller.completed, isTrue);
    controller.dispose();
  });
}
