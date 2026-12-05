/// 新版错题本 · 复习（记忆曲线）相关模型。
///
/// 字段与官方 APK `com.zykj.mistake.entity.resp.Review*` 保持一致：
/// - `GetReviewHomeAsync` → [ReviewHome]
/// - `StartReviewSessionAsync` → [ReviewSession]
/// - `GetNextReviewQuestionAsync` → [ReviewQuestion]
/// - `SubmitReviewResultAsync` → [ReviewSubmitResult]
/// - `FinishReviewSessionAsync` → [ReviewFinishResult]
library;

int _asInt(Object? value) => (value as num?)?.toInt() ?? 0;

String _asString(Object? value) => value?.toString() ?? '';

Map<String, dynamic>? _asMap(Object? value) {
  if (value is! Map) return null;
  return Map<String, dynamic>.from(value);
}

/// 一种复习模式（推荐练习 / 待加强 / 巩固中 / 已掌握）。
class ReviewMode {
  const ReviewMode({
    required this.mode,
    required this.name,
    required this.description,
    required this.count,
    required this.canPractice,
  });

  /// 1 推荐练习、2 待加强、3 巩固中、4 已掌握。
  final int mode;
  final String name;
  final String description;
  final int count;
  final bool canPractice;

  bool get hasQuestions => count > 0;
  bool get canStart => canPractice && count > 0;

  factory ReviewMode.fromJson(Map<String, dynamic>? json) {
    final map = json ?? const <String, dynamic>{};
    return ReviewMode(
      mode: _asInt(map['mode']),
      name: _asString(map['name']),
      description: _asString(map['description']),
      count: _asInt(map['count']),
      canPractice: map['canPractice'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'mode': mode,
    'name': name,
    'description': description,
    'count': count,
    'canPractice': canPractice,
  };
}

/// 近七天数据表现。
class ReviewPerformance {
  const ReviewPerformance({
    required this.summaryText,
    required this.newMistakeCount,
    required this.practiceQuestionCount,
    required this.practiceDayCount,
    required this.consolidatingItemCount,
    required this.masteredItemCount,
    required this.continuousReviewDays,
  });

  /// 服务端文案，可能含 `*xxx*` 粗体标记。
  final String summaryText;
  final int newMistakeCount;
  final int practiceQuestionCount;
  final int practiceDayCount;
  final int consolidatingItemCount;
  final int masteredItemCount;
  final int continuousReviewDays;

  factory ReviewPerformance.fromJson(Map<String, dynamic>? json) {
    final map = json ?? const <String, dynamic>{};
    return ReviewPerformance(
      summaryText: _asString(map['summaryText']),
      newMistakeCount: _asInt(map['newMistakeCount']),
      practiceQuestionCount: _asInt(map['practiceQuestionCount']),
      practiceDayCount: _asInt(map['practiceDayCount']),
      consolidatingItemCount: _asInt(map['consolidatingItemCount']),
      masteredItemCount: _asInt(map['masteredItemCount']),
      continuousReviewDays: _asInt(map['continuousReviewDays']),
    );
  }

  Map<String, dynamic> toJson() => {
    'summaryText': summaryText,
    'newMistakeCount': newMistakeCount,
    'practiceQuestionCount': practiceQuestionCount,
    'practiceDayCount': practiceDayCount,
    'consolidatingItemCount': consolidatingItemCount,
    'masteredItemCount': masteredItemCount,
    'continuousReviewDays': continuousReviewDays,
  };
}

/// 复习主页数据。
class ReviewHome {
  const ReviewHome({
    required this.recommendCount,
    required this.shouldDefaultReviewTab,
    required this.recommend,
    required this.needStrengthen,
    required this.consolidating,
    required this.mastered,
    required this.performance,
  });

  final int recommendCount;
  final bool shouldDefaultReviewTab;
  final ReviewMode recommend;
  final ReviewMode needStrengthen;
  final ReviewMode consolidating;
  final ReviewMode mastered;
  final ReviewPerformance performance;

  /// 除推荐练习外的三种模式，按首页展示顺序返回。
  List<ReviewMode> get poolModes => [needStrengthen, consolidating, mastered];

  factory ReviewHome.fromJson(Map<String, dynamic>? json) {
    final map = json ?? const <String, dynamic>{};
    return ReviewHome(
      recommendCount: _asInt(map['recommendCount']),
      shouldDefaultReviewTab: map['shouldDefaultReviewTab'] == true,
      recommend: ReviewMode.fromJson(_asMap(map['recommend'])),
      needStrengthen: ReviewMode.fromJson(_asMap(map['needStrengthen'])),
      consolidating: ReviewMode.fromJson(_asMap(map['consolidating'])),
      mastered: ReviewMode.fromJson(_asMap(map['mastered'])),
      performance: ReviewPerformance.fromJson(_asMap(map['performance'])),
    );
  }

  Map<String, dynamic> toJson() => {
    'recommendCount': recommendCount,
    'shouldDefaultReviewTab': shouldDefaultReviewTab,
    'recommend': recommend.toJson(),
    'needStrengthen': needStrengthen.toJson(),
    'consolidating': consolidating.toJson(),
    'mastered': mastered.toJson(),
    'performance': performance.toJson(),
  };
}

/// 练习会话（开始练习的返回）。
class ReviewSession {
  const ReviewSession({
    required this.sessionId,
    required this.mode,
    required this.totalCount,
    required this.needStrengthenCount,
    required this.consolidatingCount,
    required this.masteredCount,
    required this.hasQuestion,
  });

  final int sessionId;
  final int mode;
  final int totalCount;
  final int needStrengthenCount;
  final int consolidatingCount;
  final int masteredCount;
  final bool hasQuestion;

  factory ReviewSession.fromJson(Map<String, dynamic>? json) {
    final map = json ?? const <String, dynamic>{};
    return ReviewSession(
      sessionId: _asInt(map['sessionId']),
      mode: _asInt(map['mode']),
      totalCount: _asInt(map['totalCount']),
      needStrengthenCount: _asInt(map['needStrengthenCount']),
      consolidatingCount: _asInt(map['consolidatingCount']),
      masteredCount: _asInt(map['masteredCount']),
      hasQuestion: map['hasQuestion'] == true,
    );
  }
}

/// 一次练习的累计结果。
class ReviewSummary {
  const ReviewSummary({
    required this.totalCount,
    required this.submittedCount,
    required this.rightCount,
    required this.wrongCount,
    required this.promotedCount,
    required this.masteredCount,
    required this.hasPromoted,
    required this.hasMastered,
  });

  final int totalCount;
  final int submittedCount;
  final int rightCount;
  final int wrongCount;
  final int promotedCount;
  final int masteredCount;
  final bool hasPromoted;
  final bool hasMastered;

  static const empty = ReviewSummary(
    totalCount: 0,
    submittedCount: 0,
    rightCount: 0,
    wrongCount: 0,
    promotedCount: 0,
    masteredCount: 0,
    hasPromoted: false,
    hasMastered: false,
  );

  factory ReviewSummary.fromJson(Map<String, dynamic>? json) {
    final map = json ?? const <String, dynamic>{};
    return ReviewSummary(
      totalCount: _asInt(map['totalCount']),
      submittedCount: _asInt(map['submittedCount']),
      rightCount: _asInt(map['rightCount']),
      wrongCount: _asInt(map['wrongCount']),
      promotedCount: _asInt(map['promotedCount']),
      masteredCount: _asInt(map['masteredCount']),
      hasPromoted: map['hasPromoted'] == true,
      hasMastered: map['hasMastered'] == true,
    );
  }
}

/// 下一道复习题（含当前会话进度）。
class ReviewQuestion {
  const ReviewQuestion({
    required this.sessionId,
    required this.mode,
    required this.itemId,
    required this.isRelatedQstGroup,
    required this.title,
    required this.source,
    required this.examName,
    required this.number,
    required this.topicId,
    required this.topicName,
    required this.hasStem,
    required this.stemShoot,
    required this.questionDetail,
    required this.questionDetails,
    required this.totalCount,
    required this.submittedCount,
    required this.remainingCount,
    required this.currentRoundSubmittedCount,
    required this.currentRoundRemainingCount,
    required this.isCurrentRoundCompleted,
    required this.isAllCompleted,
    required this.hasMoreAvailableAfterBatch,
    required this.canContinue,
    required this.message,
    required this.summary,
  });

  final int sessionId;
  final int mode;
  final int itemId;
  final bool isRelatedQstGroup;
  final String? title;
  final String? source;
  final String? examName;
  final String? number;
  final int topicId;
  final String topicName;
  final bool hasStem;
  final String stemShoot;

  /// 原始题目详情（直接给 [MistakeV2DetailView] 使用）。
  final Map<String, dynamic>? questionDetail;
  final List<Map<String, dynamic>> questionDetails;

  final int totalCount;
  final int submittedCount;
  final int remainingCount;
  final int currentRoundSubmittedCount;
  final int currentRoundRemainingCount;
  final bool isCurrentRoundCompleted;
  final bool isAllCompleted;
  final bool hasMoreAvailableAfterBatch;
  final bool canContinue;
  final String? message;
  final ReviewSummary summary;

  bool get hasQuestion => itemId > 0;

  /// 自定义错题（拍照上传）没有题干页，itemType 为 0。
  bool get isCustom {
    final itemType = _asInt(questionDetail?['itemType']);
    return itemType == 0 || (source?.trim().isEmpty ?? true);
  }

  String get displayTitle {
    final t = title?.trim() ?? '';
    if (t.isNotEmpty) return t;
    final s = source?.trim() ?? '';
    if (s.isNotEmpty) return s;
    return '自定义错题';
  }

  int get itemType => _asInt(questionDetail?['itemType']);

  factory ReviewQuestion.fromJson(Map<String, dynamic>? json) {
    final map = json ?? const <String, dynamic>{};
    final detailsRaw = map['questionDetails'];
    return ReviewQuestion(
      sessionId: _asInt(map['sessionId']),
      mode: _asInt(map['mode']),
      itemId: _asInt(map['itemId']),
      isRelatedQstGroup: map['isRelatedQstGroup'] == true,
      title: map['title']?.toString(),
      source: map['source']?.toString(),
      examName: map['examName']?.toString(),
      number: map['number']?.toString(),
      topicId: _asInt(map['topicId']),
      topicName: _asString(map['topicName']),
      hasStem: map['hasStem'] == true,
      stemShoot: _asString(map['stemShoot']),
      questionDetail: _asMap(map['questionDetail']),
      questionDetails: detailsRaw is List
          ? detailsRaw
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : const <Map<String, dynamic>>[],
      totalCount: _asInt(map['totalCount']),
      submittedCount: _asInt(map['submittedCount']),
      remainingCount: _asInt(map['remainingCount']),
      currentRoundSubmittedCount: _asInt(map['currentRoundSubmittedCount']),
      currentRoundRemainingCount: _asInt(map['currentRoundRemainingCount']),
      isCurrentRoundCompleted: map['isCurrentRoundCompleted'] == true,
      isAllCompleted: map['isAllCompleted'] == true,
      hasMoreAvailableAfterBatch: map['hasMoreAvailableAfterBatch'] == true,
      canContinue: map['canContinue'] == true,
      message: map['message']?.toString(),
      summary: ReviewSummary.fromJson(_asMap(map['summary'])),
    );
  }
}

/// 提交一道题的作答结果。
class ReviewSubmitResult {
  const ReviewSubmitResult({
    required this.reviewRecordId,
    required this.itemId,
    required this.isCorrect,
    required this.beforeStage,
    required this.afterStage,
    required this.beforeNextReviewTime,
    required this.afterNextReviewTime,
    required this.isConsecutiveCorrect,
    required this.isMasteredBefore,
    required this.isMasteredAfter,
    required this.isPromoted,
    required this.enteredMastered,
    required this.isCurrentRoundCompleted,
    required this.isAllCompleted,
    required this.summary,
  });

  final int reviewRecordId;
  final int itemId;
  final bool isCorrect;
  final int beforeStage;
  final int afterStage;
  final String? beforeNextReviewTime;
  final String? afterNextReviewTime;
  final bool isConsecutiveCorrect;
  final bool isMasteredBefore;
  final bool isMasteredAfter;

  /// 本次答对后进入巩固。
  final bool isPromoted;

  /// 本次答对后进入已掌握。
  final bool enteredMastered;
  final bool isCurrentRoundCompleted;
  final bool isAllCompleted;
  final ReviewSummary summary;

  factory ReviewSubmitResult.fromJson(Map<String, dynamic>? json) {
    final map = json ?? const <String, dynamic>{};
    return ReviewSubmitResult(
      reviewRecordId: _asInt(map['reviewRecordId']),
      itemId: _asInt(map['itemId']),
      isCorrect: map['isCorrect'] == true,
      beforeStage: _asInt(map['beforeStage']),
      afterStage: _asInt(map['afterStage']),
      beforeNextReviewTime: map['beforeNextReviewTime']?.toString(),
      afterNextReviewTime: map['afterNextReviewTime']?.toString(),
      isConsecutiveCorrect: map['isConsecutiveCorrect'] == true,
      isMasteredBefore: map['isMasteredBefore'] == true,
      isMasteredAfter: map['isMasteredAfter'] == true,
      isPromoted: map['isPromoted'] == true,
      enteredMastered: map['enteredMastered'] == true,
      isCurrentRoundCompleted: map['isCurrentRoundCompleted'] == true,
      isAllCompleted: map['isAllCompleted'] == true,
      summary: ReviewSummary.fromJson(_asMap(map['summary'])),
    );
  }
}

/// 结束练习的返回。
class ReviewFinishResult {
  const ReviewFinishResult({
    required this.sessionId,
    required this.showSummary,
    required this.summary,
  });

  final int sessionId;
  final bool showSummary;
  final ReviewSummary summary;

  factory ReviewFinishResult.fromJson(Map<String, dynamic>? json) {
    final map = json ?? const <String, dynamic>{};
    return ReviewFinishResult(
      sessionId: _asInt(map['sessionId']),
      showSummary: map['showSummary'] == true,
      summary: ReviewSummary.fromJson(_asMap(map['summary'])),
    );
  }
}
