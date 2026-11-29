import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import '../../data/api/lesson_api.dart';
import '../../data/models/quiz.dart';

/// 习题页面模式：做题 / 查看已完成的习题。
enum QuizMode { practice, review }

/// 习题数据源（测试可替换）。
class QuizApi {
  const QuizApi();

  Future<QuizDetail> startQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
  }) => LessonApi.startQuiz(
    courseId: courseId,
    catalogId: catalogId,
    groupId: groupId,
  );

  Future<QuizDetail> showQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
  }) => LessonApi.showQuiz(
    courseId: courseId,
    catalogId: catalogId,
    groupId: groupId,
  );

  Future<void> updateQuiz({
    required int quizId,
    required int groupId,
    required String questionId,
    required bool correct,
    String? answer,
    String? answerEx,
  }) => LessonApi.updateQuiz(
    quizId: quizId,
    groupId: groupId,
    questionId: questionId,
    correct: correct,
    answer: answer,
    answerEx: answerEx,
  );

  Future<QuizProgress> completeQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
    required int quizId,
  }) => LessonApi.completeQuiz(
    courseId: courseId,
    catalogId: catalogId,
    groupId: groupId,
    quizId: quizId,
  );
}

/// 习题状态机：加载、切题、作答、完成。
///
/// 选择题的 `correct` 是客户端按 `answer`（JSON 数组）判定的；大题没有自动
/// 判分，由学生对照参考答案自评后随 `answerEx` 一起提交。
class QuizController extends ChangeNotifier {
  QuizController({
    required this.courseId,
    required this.catalogId,
    required this.groupId,
    QuizMode mode = QuizMode.practice,
    QuizApi api = const QuizApi(),
  }) : _mode = mode,
       _api = api;

  final int courseId;
  final int catalogId;
  final int groupId;
  final QuizApi _api;

  QuizMode _mode;
  QuizDetail? _quiz;
  bool _loading = false;
  bool _disposed = false;
  String? _error;
  bool _submitting = false;
  bool _completing = false;
  bool _completed = false;
  bool _showAnswer = true;
  int _currentIndex = 0;
  int _progress = 0;

  final Map<String, Set<String>> _selectedChoices = <String, Set<String>>{};
  final Map<String, bool> _essayCorrect = <String, bool>{};

  Future<void>? _loadInFlight;

  QuizMode get mode => _mode;
  QuizDetail? get quiz => _quiz;
  bool get loading => _loading;
  String? get error => _error;
  bool get submitting => _submitting;
  bool get completing => _completing;
  bool get completed => _completed;
  bool get showAnswer => _showAnswer;

  /// 查看模式始终展开答案；做题模式跟随按钮。
  bool get revealAnswer => _mode == QuizMode.review || _showAnswer;

  int get currentIndex => _currentIndex;
  int get progress => _progress;

  QuizQuestion? get currentQuestion {
    final questions = _quiz?.questions ?? const <QuizQuestion>[];
    if (questions.isEmpty) return null;
    if (_currentIndex < 0 || _currentIndex >= questions.length) return null;
    return questions[_currentIndex];
  }

  Set<String> selectedChoices(QuizQuestion question) =>
      _selectedChoices[question.id] ?? const <String>{};

  bool essayCorrectFor(QuizQuestion question) =>
      _essayCorrect[question.id] ?? true;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  Future<void> load() {
    final running = _loadInFlight;
    if (running != null) return running;
    return _startLoad();
  }

  Future<void> _startLoad() {
    final future = _load();
    _loadInFlight = future;
    future.whenComplete(() {
      if (identical(_loadInFlight, future)) _loadInFlight = null;
    });
    return future;
  }

  Future<void> _load() async {
    if (_disposed) return;
    _loading = true;
    _error = null;
    _notify();
    try {
      QuizDetail detail;
      try {
        detail = _mode == QuizMode.review
            ? await _api.showQuiz(
                courseId: courseId,
                catalogId: catalogId,
                groupId: groupId,
              )
            : await _api.startQuiz(
                courseId: courseId,
                catalogId: catalogId,
                groupId: groupId,
              );
      } catch (_) {
        if (_mode != QuizMode.review) rethrow;
        // 作者预览 / 从未作答时 showQuiz 可能没有数据，退回题目内容做只读展示。
        detail = await _api.startQuiz(
          courseId: courseId,
          catalogId: catalogId,
          groupId: groupId,
        );
      }
      if (_disposed) return;
      _quiz = detail;
      _progress = detail.score;
      _completed = _mode == QuizMode.review;
      // 做题模式但所有题都已作答：直接进入查看态，避免出现「做完了还能做」。
      if (_mode == QuizMode.practice &&
          detail.total > 0 &&
          detail.answeredCount == detail.total) {
        _mode = QuizMode.review;
        _completed = true;
        _showAnswer = true;
      }
      if (_mode == QuizMode.review) {
        _showAnswer = true;
        if (_currentIndex >= detail.total) _currentIndex = 0;
      } else {
        final firstUnanswered = detail.questions.indexWhere(
          (question) => !question.answered,
        );
        _currentIndex = firstUnanswered < 0 ? 0 : firstUnanswered;
      }
      _selectedChoices.clear();
      for (final question in detail.questions) {
        _selectedChoices[question.id] = question.submittedChoices.toSet();
      }
      _error = null;
    } catch (e) {
      if (_disposed) return;
      if (_quiz == null) _error = errorText(e);
    } finally {
      if (!_disposed) {
        _loading = false;
        _notify();
      }
    }
  }

  void setCurrentIndex(int index) {
    final total = _quiz?.total ?? 0;
    if (total == 0) return;
    final next = index.clamp(0, total - 1);
    if (next == _currentIndex) return;
    _currentIndex = next;
    _notify();
  }

  void toggleAnswer() {
    if (_mode == QuizMode.review) return;
    _showAnswer = !_showAnswer;
    _notify();
  }

  void selectChoice(QuizQuestion question, String label) {
    if (question.answered) return;
    final selected = _selectedChoices.putIfAbsent(
      question.id,
      () => <String>{},
    );
    if (!selected.remove(label)) selected.add(label);
    _notify();
  }

  void setEssayCorrect(QuizQuestion question, bool correct) {
    _essayCorrect[question.id] = correct;
    _notify();
  }

  /// 提交选择题；返回是否答对。
  Future<bool> submitChoice(QuizQuestion question) async {
    final quiz = _quiz;
    if (quiz == null) throw ApiException('习题尚未加载');
    if (_submitting) return false;
    final selected = _selectedChoices[question.id] ?? const <String>{};
    if (selected.isEmpty) throw ApiException('请先选择答案');

    // 按选项顺序拼接，和后端保存的字母顺序保持一致。
    final ordered = question.optionLabels
        .where(selected.contains)
        .toList(growable: false);
    final correctAnswers = question.correctChoices;
    final isCorrect =
        ordered.length == correctAnswers.length &&
        ordered.toSet().containsAll(correctAnswers);

    _submitting = true;
    _notify();
    try {
      await _api.updateQuiz(
        quizId: quiz.quizId,
        groupId: quiz.groupId,
        questionId: question.id,
        correct: isCorrect,
        answer: ordered.join(),
      );
      _replaceQuestion(
        question.copyWith(
          status: 1,
          correct: isCorrect,
          answerSubmited: ordered.join(),
        ),
      );
      return isCorrect;
    } finally {
      _submitting = false;
      _notify();
    }
  }

  /// 提交大题作答（画板图片 + 自评结果）。
  Future<void> submitEssay(
    QuizQuestion question, {
    required String answerEx,
    required bool correct,
  }) async {
    final quiz = _quiz;
    if (quiz == null) throw ApiException('习题尚未加载');
    if (_submitting) return;
    if (answerEx.trim().isEmpty) throw ApiException('请先在画板上作答');

    _submitting = true;
    _notify();
    try {
      await _api.updateQuiz(
        quizId: quiz.quizId,
        groupId: quiz.groupId,
        questionId: question.id,
        correct: correct,
        answerEx: answerEx,
      );
      _replaceQuestion(
        question.copyWith(
          status: 1,
          correct: correct,
          answerEx: answerEx,
          answerSubmited: '',
        ),
      );
    } finally {
      _submitting = false;
      _notify();
    }
  }

  /// 重新作答：清掉本地已提交状态，下一次提交会再次调用 updateQuiz。
  void resetQuestion(QuizQuestion question) {
    _selectedChoices[question.id] = <String>{};
    _replaceQuestion(
      question.copyWith(
        status: 0,
        correct: false,
        answerSubmited: '',
        answerEx: '',
      ),
    );
  }

  /// 完成习题；返回服务端最终完成度。
  Future<QuizProgress> complete() async {
    final quiz = _quiz;
    if (quiz == null) throw ApiException('习题尚未加载');
    if (_completing) throw ApiException('正在完成习题，请稍候');

    _completing = true;
    _notify();
    try {
      final result = await _api.completeQuiz(
        courseId: courseId,
        catalogId: catalogId,
        groupId: quiz.groupId,
        quizId: quiz.quizId,
      );
      _completed = true;
      _mode = QuizMode.review;
      _showAnswer = true;
      _progress = result.progress;
      _mergeProgress(quiz, result);
      _notify();
      // 后台补一次 showQuiz，拿到服务端最终数据；失败时保留上面的合并结果。
      try {
        final detail = await _api.showQuiz(
          courseId: courseId,
          catalogId: catalogId,
          groupId: quiz.groupId,
        );
        if (_disposed) return result;
        _quiz = detail;
        _progress = detail.score;
        if (_currentIndex >= detail.total) _currentIndex = 0;
        _selectedChoices.clear();
        for (final question in detail.questions) {
          _selectedChoices[question.id] = question.submittedChoices.toSet();
        }
      } catch (_) {
        // 本地已经有逐题状态，不因刷新失败打断完成流程。
      }
      return result;
    } finally {
      _completing = false;
      _notify();
    }
  }

  void _mergeProgress(QuizDetail quiz, QuizProgress result) {
    final byId = <String, QuizQuestionProgress>{
      for (final item in result.questions) item.questionId: item,
    };
    final merged = quiz.questions.map((question) {
      final progress = byId[question.id];
      if (progress == null) return question;
      return question.copyWith(
        status: progress.status,
        correct: progress.correct,
        answerSubmited: progress.answer.isNotEmpty
            ? progress.answer
            : question.answerSubmited,
        answerEx: progress.answerEx.isNotEmpty
            ? progress.answerEx
            : question.answerEx,
      );
    }).toList();
    _quiz = quiz.copyWith(questions: merged, score: result.progress);
  }

  void _replaceQuestion(QuizQuestion updated) {
    final quiz = _quiz;
    if (quiz == null) return;
    final questions = quiz.questions
        .map((question) => question.id == updated.id ? updated : question)
        .toList();
    _quiz = quiz.copyWith(questions: questions);
    _notify();
  }
}
