/// 题型（对应 APK `com.zykj.evaluation.bean.constant.QuestionTypeEnum`，
/// 也就是接口里的 `itemType`）。
abstract final class ExamQuestionType {
  /// 单选
  static const int single = 1;

  /// 多选
  static const int multiple = 2;

  /// 判断
  static const int trueOrFalse = 3;

  /// 填空
  static const int fillInBlank = 4;

  /// 问答 / 解答
  static const int questionAndAnswer = 5;

  static const int reading = 6;
  static const int writing = 7;
  static const int listening = 8;
  static const int comprehension = 9;

  /// 七选五
  static const int sevenChoicesFive = 10;
  static const int composition = 11;
  static const int correction = 12;

  /// 点选项作答的题型（单选 / 多选 / 判断）。
  static bool isChoice(int itemType) =>
      itemType == single || itemType == multiple || itemType == trueOrFalse;
}

/// 测评状态（对应 APK `com.zykj.evaluation.bean.ExamState`）。
abstract final class ExamState {
  /// 进行中
  static const int doing = 0;

  /// 已结束
  static const int done = 1;

  /// 作废（客户端原先没有判断，这类任务不该显示）
  static const int quash = 2;
}

/// 学生任务进度（对应 APK `com.zykj.evaluation.bean.TaskState`）。
abstract final class TaskState {
  /// 作业数据处理中（本地态，服务端一般不下发）
  static const int handling = -1;

  static const int toDo = 0;
  static const int waitCorrect = 1;
  static const int correcting = 2;

  /// 待订正
  static const int toCorrect = 3;

  /// 订正待批
  static const int waitRevise = 4;

  /// 订正批改中
  static const int revising = 5;

  /// 已完成
  static const int done = 6;
}

/// 测评任务（字段名各校/各版本略有差异，统一从 raw 里兜底取）
class ExamTask {
  ExamTask({
    required this.id,
    required this.name,
    required this.state,
    required this.raw,
  });

  final int id;
  final String name;

  /// 测评状态 `examState`，取值见 [ExamState]
  /// （0 进行中 / 1 已结束 / 2 作废）。
  final int state;
  final Map<String, dynamic> raw;

  /// 测评已结束。接口里 `examState` 只有 1 表示结束，
  /// 客户端也是拿 `examState == 1` 判断的。
  bool get finished => state == ExamState.done;

  /// 测评已作废（`examState == 2`），列表里应直接隐藏。
  bool get isQuashed => state == ExamState.quash;

  /// 学生任务进度 `taskState`，取值见 [TaskState]；接口没给时返回 -1。
  int get taskState =>
      (raw['taskState'] as num?)?.toInt() ?? TaskState.handling;

  /// 测评（试卷）id，取题目详情接口要用它。
  int get examId => (raw['examId'] as num?)?.toInt() ?? 0;

  /// 是否已收藏（列表里的 `isCollect`）。
  bool get isCollect => raw['isCollect'] == true;

  /// 列表展示用的有效状态。对应 APK 里的
  /// `taskState = examState == Done ? 6 : taskState`：测评已结束时一律按已完成算。
  int get effectiveTaskState => finished ? TaskState.done : taskState;

  String get createTime =>
      (raw['creationTime'] ?? raw['createTime'] ?? raw['publishTime'] ?? '')
          .toString();

  String get subject =>
      (raw['subjectName'] ?? raw['subject'] ?? raw['courseName'] ?? '')
          .toString();

  factory ExamTask.fromJson(Map<String, dynamic> json) {
    final rawId =
        json['examTaskId'] ??
        json['testPagerId'] ??
        json['examId'] ??
        json['id'] ??
        0;
    return ExamTask(
      id: rawId is num ? rawId.toInt() : int.tryParse(rawId.toString()) ?? 0,
      name: (json['examName'] ?? json['name'] ?? json['title'] ?? '未命名测评')
          .toString(),
      state:
          (json['examState'] as num?)?.toInt() ??
          (json['state'] as num?)?.toInt() ??
          0,
      raw: json,
    );
  }
}

/// 题目（从 examTask.groups[].questions[] 中拍平）
class ExamQuestion {
  ExamQuestion({required this.id, required this.raw});

  final int id;
  final Map<String, dynamic> raw;

  /// 大题内的小题号（1、2、3…）
  int get number => (raw['number'] as num?)?.toInt() ?? 0;

  /// 本题分值
  double get score => (raw['score'] as num?)?.toDouble() ?? 0;

  /// 是否已作答（接口里的 `completed`）
  bool get completed => raw['completed'] == true;

  /// 这道题有没有求讲解（题目列表左上角打标记）。
  bool get askForHelp => raw['askForHelp'] == true;

  /// 订正模式下是否需要订正（`GetRevisingTaskAsync` 的 `needRevise`）。
  bool get needRevise => raw['needRevise'] == true;

  /// 订正结果：0 未订正，>0 表示已订正过。
  int get revisingResult => (raw['revisingResult'] as num?)?.toInt() ?? 0;

  /// 题型，见 [ExamQuestionType]（接口字段 `itemType`）
  int get itemType => (raw['itemType'] as num?)?.toInt() ?? 0;

  factory ExamQuestion.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'] ?? json['qstId'] ?? 0;
    return ExamQuestion(
      id: rawId is num ? rawId.toInt() : int.tryParse(rawId.toString()) ?? 0,
      raw: json,
    );
  }
}

/// 大题（`groups[]`），含小题结构。
class ExamGroup {
  ExamGroup({
    required this.number,
    required this.name,
    required this.score,
    required this.questions,
    required this.raw,
  });

  final int number;
  final String name;
  final double score;
  final List<ExamQuestion> questions;
  final Map<String, dynamic> raw;

  int get count => questions.length;

  factory ExamGroup.fromJson(Map<String, dynamic> json) {
    final rawQuestions = json['questions'];
    final questions = rawQuestions is List
        ? rawQuestions
              .whereType<Map>()
              .map((e) => ExamQuestion.fromJson(Map<String, dynamic>.from(e)))
              .where((question) => question.id > 0)
              .toList()
        : <ExamQuestion>[];
    return ExamGroup(
      number: (json['number'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString(),
      score: (json['score'] as num?)?.toDouble() ?? 0,
      questions: questions,
      raw: json,
    );
  }
}
