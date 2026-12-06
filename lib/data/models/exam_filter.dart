/// 测评列表筛选条件，对应接口 `GetStudentTaskListAsync` 的请求字段。
///
/// 字段名取自 APK 的 `com.zykj.evaluation.bean.GetTaskListReq`：
/// `topicIds`（科目）/ `gradeId`（年级）/ `examTaskType`（测评类型）/
/// `submitAllow`（是否逾期）/ `startTime` + `endTime`（开始时间）。
class ExamFilter {
  const ExamFilter({
    this.topicIds = const <int>{},
    this.gradeId,
    this.examTaskType,
    this.submitAllow,
    this.startTime,
    this.endTime,
    this.keyword,
  });

  /// 搜索关键词，对应接口的 `keyword`
  final String? keyword;

  /// 年级 id，对应接口的 `gradeId`
  final int? gradeId;

  /// 科目 id，可多选；对应接口的 `topicIds`
  final Set<int> topicIds;

  /// 测评类型：1 免交 / 2 自批 / 3 网阅 / 4 催交
  final int? examTaskType;

  /// 是否逾期：0 已逾期 / 1 未逾期
  final int? submitAllow;

  final String? startTime;
  final String? endTime;

  static const int typeExempt = 1;
  static const int typeSelfCorrect = 2;
  static const int typeOnline = 3;
  static const int typeUrge = 4;

  static const int overdue = 0;
  static const int notOverdue = 1;

  /// 有没有生效的筛选条件。
  bool get isActive =>
      topicIds.isNotEmpty ||
      gradeId != null ||
      examTaskType != null ||
      submitAllow != null ||
      startTime != null ||
      (keyword?.trim().isNotEmpty ?? false);

  /// 生效条件数，用来在按钮上打角标。
  int get activeCount {
    var count = 0;
    if (topicIds.isNotEmpty) count++;
    if (gradeId != null) count++;
    if (examTaskType != null) count++;
    if (submitAllow != null) count++;
    if (startTime != null) count++;
    if (keyword?.trim().isNotEmpty ?? false) count++;
    return count;
  }

  Map<String, dynamic> toQuery() => <String, dynamic>{
    if (topicIds.isNotEmpty) 'topicIds': topicIds.toList(),
    if (gradeId != null) 'gradeId': gradeId,
    if (examTaskType != null) 'examTaskType': examTaskType,
    if (submitAllow != null) 'submitAllow': submitAllow,
    if (startTime != null) 'startTime': startTime,
    if (endTime != null) 'endTime': endTime,
    if (keyword != null && keyword!.trim().isNotEmpty)
      'keyword': keyword!.trim(),
  };

  /// 开始时间预设：0 全部 / 1 本周 / 2 本月。
  /// 返回 `yyyy-MM-dd HH:mm:ss` 的起止，全部时返回 null。
  static ({String start, String end})? presetRange(int preset, DateTime now) {
    if (preset == 1) {
      final monday = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: now.weekday - 1));
      final sunday = monday.add(const Duration(days: 6));
      return (start: dayStart(monday), end: dayEnd(sunday));
    }
    if (preset == 2) {
      final first = DateTime(now.year, now.month, 1);
      final last = DateTime(now.year, now.month + 1, 0);
      return (start: dayStart(first), end: dayEnd(last));
    }
    return null;
  }

  static String dayStart(DateTime date) =>
      '${_date(date)} 00:00:00';

  static String dayEnd(DateTime date) => '${_date(date)} 23:59:59';

  static String _date(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
