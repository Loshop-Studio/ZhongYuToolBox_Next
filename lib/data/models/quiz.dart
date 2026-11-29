import 'dart:convert';

/// 习题题目。
///
/// 优客畅学接口里 `questionType`：
/// - `0` 选择题（`answer` 是 JSON 数组，如 `["C"]`）；
/// - `2` 大题（`answer` 是参考答案 HTML，作答用画板图片 `answer`/`answerEx`）。
class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.questionType,
    required this.content,
    required this.answer,
    required this.analysis,
    required this.extra,
    required this.status,
    required this.correct,
    required this.answerSubmited,
    required this.answerEx,
  });

  /// 题目 id（`id` / `questionId`）。
  final String id;

  final int questionType;
  final String content;

  /// 选择题是正确答案 JSON（`["C"]`）；大题是参考答案 HTML。
  final String answer;

  final String analysis;

  /// 附加信息 JSON，选择题里有 `options`。
  final String extra;

  /// 0 未作答，1 已作答。
  final int status;
  final bool correct;

  /// 已提交的答案（选择题是选项字母）。
  final String answerSubmited;

  /// 大题作答图片地址。
  final String answerEx;

  bool get isChoice => questionType == 0;

  bool get isEssay => !isChoice;

  bool get answered => status == 1;

  /// 选择题选项标签；优先用 `extra.options`，其次从题干 `data-label` 兜底。
  List<String> get optionLabels {
    final rawExtra = extra.trim();
    if (rawExtra.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawExtra);
        if (decoded is Map) {
          final options = decoded['options'];
          if (options is List) {
            final labels = options
                .map((value) => value.toString().trim())
                .where((value) => value.isNotEmpty)
                .toList();
            if (labels.isNotEmpty) return labels;
          }
        }
      } catch (_) {
        // extra 不是合法 JSON 时继续从题干里找。
      }
    }
    final labels = <String>[];
    final matches = RegExp(
      r'''data-label\s*=\s*["']([^"']+)["']''',
    ).allMatches(content);
    for (final match in matches) {
      final label = (match.group(1) ?? '').trim();
      if (label.isNotEmpty && !labels.contains(label)) labels.add(label);
    }
    return labels.isEmpty ? const <String>['A', 'B', 'C', 'D'] : labels;
  }

  /// 选择题正确答案（支持多选）。
  List<String> get correctChoices => _choiceLabels(answer);

  /// 本题已提交的选项。
  List<String> get submittedChoices => _choiceLabels(answerSubmited);

  static List<String> _choiceLabels(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return const <String>[];
    try {
      final decoded = jsonDecode(value);
      if (decoded is List) {
        return decoded
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList();
      }
      if (decoded is String) return _splitChoiceText(decoded);
    } catch (_) {
      // 不是 JSON：按普通文本拆分。
    }
    return _splitChoiceText(value);
  }

  static List<String> _splitChoiceText(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'''[\s\[\]"']'''), '').trim();
    if (cleaned.isEmpty) return const <String>[];
    if (cleaned.contains(',') ||
        cleaned.contains('，') ||
        cleaned.contains('、')) {
      return cleaned
          .split(RegExp(r'[,，、]'))
          .where((item) => item.isNotEmpty)
          .toList();
    }
    if (cleaned.length > 1 && RegExp(r'^[A-Za-z]+$').hasMatch(cleaned)) {
      return cleaned.split('').map((item) => item.toUpperCase()).toList();
    }
    return <String>[cleaned];
  }

  QuizQuestion copyWith({
    int? status,
    bool? correct,
    String? answerSubmited,
    String? answerEx,
  }) {
    return QuizQuestion(
      id: id,
      questionType: questionType,
      content: content,
      answer: answer,
      analysis: analysis,
      extra: extra,
      status: status ?? this.status,
      correct: correct ?? this.correct,
      answerSubmited: answerSubmited ?? this.answerSubmited,
      answerEx: answerEx ?? this.answerEx,
    );
  }

  factory QuizQuestion.fromJson(Map<String, dynamic> json) {
    return QuizQuestion(
      id: (json['id'] ?? json['questionId'] ?? '').toString(),
      questionType: (json['questionType'] as num?)?.toInt() ?? 0,
      content: (json['content'] ?? '').toString(),
      answer: (json['answer'] ?? '').toString(),
      analysis: (json['analysis'] ?? '').toString(),
      extra: (json['extra'] ?? '').toString(),
      status: (json['status'] as num?)?.toInt() ?? 0,
      correct: json['correct'] == true,
      answerSubmited: (json['answerSubmited'] ?? '').toString(),
      answerEx: (json['answerEx'] ?? '').toString(),
    );
  }
}

/// 一次习题（一组题目）的详情。
class QuizDetail {
  const QuizDetail({
    required this.quizId,
    required this.groupId,
    required this.title,
    required this.questions,
    required this.score,
    required this.updateTime,
  });

  final int quizId;
  final int groupId;
  final String title;
  final List<QuizQuestion> questions;

  /// 服务端给的完成度百分比（已答题数 / 总题数）。
  final int score;

  final String updateTime;

  int get total => questions.length;

  int get answeredCount => questions.where((q) => q.answered).length;

  int get correctCount =>
      questions.where((q) => q.answered && q.correct).length;

  QuizDetail copyWith({List<QuizQuestion>? questions, int? score}) {
    return QuizDetail(
      quizId: quizId,
      groupId: groupId,
      title: title,
      questions: questions ?? this.questions,
      score: score ?? this.score,
      updateTime: updateTime,
    );
  }

  factory QuizDetail.fromJson(Map<String, dynamic> json) {
    final rawQuestions = json['questions'];
    return QuizDetail(
      quizId: (json['quizId'] as num?)?.toInt() ?? 0,
      groupId: (json['groupId'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '').toString(),
      questions: rawQuestions is List
          ? rawQuestions
                .whereType<Map>()
                .map((e) => QuizQuestion.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : <QuizQuestion>[],
      score: (json['score'] as num?)?.toInt() ?? 0,
      updateTime: (json['updateTime'] ?? '').toString(),
    );
  }
}

/// 单题完成状态（`CompleteQuiz` 返回值）。
class QuizQuestionProgress {
  const QuizQuestionProgress({
    required this.questionId,
    required this.status,
    required this.correct,
    required this.answer,
    required this.answerEx,
  });

  final String questionId;
  final int status;
  final bool correct;

  /// 已提交的选择题答案。
  final String answer;

  /// 已提交的大题图片。
  final String answerEx;

  factory QuizQuestionProgress.fromJson(Map<String, dynamic> json) {
    return QuizQuestionProgress(
      questionId: (json['questionId'] ?? json['id'] ?? '').toString(),
      status: (json['status'] as num?)?.toInt() ?? 0,
      correct: json['correct'] == true,
      answer: (json['answer'] ?? '').toString(),
      answerEx: (json['answerEx'] ?? '').toString(),
    );
  }
}

/// `CompleteQuiz` 返回值：完成度 + 每题最终状态。
class QuizProgress {
  const QuizProgress({
    required this.quizId,
    required this.groupId,
    required this.progress,
    required this.questions,
  });

  final int quizId;
  final int groupId;
  final int progress;
  final List<QuizQuestionProgress> questions;

  factory QuizProgress.fromJson(Map<String, dynamic> json) {
    final rawQuestions = json['questions'];
    return QuizProgress(
      quizId: (json['quizId'] as num?)?.toInt() ?? 0,
      groupId: (json['groupId'] as num?)?.toInt() ?? 0,
      progress: (json['progress'] as num?)?.toInt() ?? 0,
      questions: rawQuestions is List
          ? rawQuestions
                .whereType<Map>()
                .map(
                  (e) => QuizQuestionProgress.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : <QuizQuestionProgress>[],
    );
  }
}

/// 完成习题后回传给课程 webview 的数据。
///
/// 官方页面据此把「立即做题」换成「查看习题」并显示正确率，
/// 对应页面里的 `window.updateExercise(...)`。
class QuizCompletion {
  const QuizCompletion({
    required this.groupId,
    required this.progress,
    this.status = 2,
  });

  final int groupId;
  final int progress;
  final int status;
}
