/// 错题本筛选条件。
class MistakeFilter {
  const MistakeFilter({
    this.timeType = 0,
    this.startTime,
    this.endTime,
    this.topicIds = const <int>{},
    this.diff,
    this.attainedLevel,
    this.errorReason,
    this.tagIds = const <int>{},
    this.haveNoTag = false,
  });

  /// 0 全部、1 近7天、2 近30天、3 自定义区间。
  final int timeType;
  final String? startTime;
  final String? endTime;

  final Set<int> topicIds;

  /// null 全部、0 未打标签、1 简单、2 一般、3 困难。
  final int? diff;

  /// null 全部、0 未打标签、1 不懂、2 基本懂、3 完全懂。
  final int? attainedLevel;

  /// null 全部、0 未打标签、1 概念、2 审题、3 运算、4 粗心。
  final int? errorReason;

  final Set<int> tagIds;
  final bool haveNoTag;

  static const MistakeFilter empty = MistakeFilter();

  bool get isActive =>
      timeType != 0 ||
      topicIds.isNotEmpty ||
      diff != null ||
      attainedLevel != null ||
      errorReason != null ||
      tagIds.isNotEmpty ||
      haveNoTag;

  int get activeSections {
    var count = 0;
    if (timeType != 0) count++;
    if (topicIds.isNotEmpty) count++;
    if (diff != null) count++;
    if (attainedLevel != null) count++;
    if (errorReason != null) count++;
    if (tagIds.isNotEmpty || haveNoTag) count++;
    return count;
  }

  List<int> get diffList => diff == null ? const [] : [diff!];
  List<int> get attainedList =>
      attainedLevel == null ? const [] : [attainedLevel!];
  List<int> get errorList => errorReason == null ? const [] : [errorReason!];
}

/// 自定义标签。
class MistakeTag {
  const MistakeTag({required this.id, required this.name, required this.count});

  final int id;
  final String name;
  final int count;

  factory MistakeTag.fromJson(Map<String, dynamic> json) => MistakeTag(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: (json['name'] ?? '').toString(),
    count: (json['bindItemsCount'] as num?)?.toInt() ?? 0,
  );
}
