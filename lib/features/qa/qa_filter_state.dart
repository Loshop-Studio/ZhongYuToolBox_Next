/// 随身答筛选状态：完整复刻官方 `FilterType` 系列（APK `bean/resp/FilterType.kt`）。
///
/// 官方把筛选项建模成「值的集合」：
/// - 我的（`justWatch`）与教师（`justWatchByTeacher`）是**多选**，0 表示不限；
/// - 问答状态（`quoraState`）、科目（`topicId`）、时间范围、排序（`orderBy`）是单选；
/// - 时间分「加入时间 / 更新时间 / 收藏时间」三份，各自独立，标签规则一致。
///
/// 这里只保留纯数据与格式化逻辑，界面在 `qa_filter_panels.dart`。
library;

/// 官方筛选项：`value` 直接就是接口参数值，`label` 是界面文案。
class QaFilterOption {
  const QaFilterOption(this.value, this.label);

  final int value;
  final String label;
}

/// 「我的」→ `justWatch`，官方可多选。
const List<QaFilterOption> kQaMyOptions = <QaFilterOption>[
  QaFilterOption(0, '不限'),
  QaFilterOption(1, '我问的'),
  QaFilterOption(2, '我回复过'),
  QaFilterOption(3, '我未回复'),
  QaFilterOption(4, '我未查看'),
];

/// 「教师」→ `justWatchByTeacher`，官方可多选。
const List<QaFilterOption> kQaTeacherOptions = <QaFilterOption>[
  QaFilterOption(0, '不限'),
  QaFilterOption(5, '教师发起的'),
  QaFilterOption(6, '教师回复过'),
];

/// 「问答状态」→ `quoraState`，单选。
const List<QaFilterOption> kQaStateOptions = <QaFilterOption>[
  QaFilterOption(0, '不限'),
  QaFilterOption(1, '进行中'),
  QaFilterOption(2, '已关闭'),
];

/// 「排序」→ `orderBy`，单选；顺序与官方 `SortContent` 一致。
const List<QaFilterOption> kQaSortOptions = <QaFilterOption>[
  QaFilterOption(0, '按更新时间排序'),
  QaFilterOption(1, '按加入时间排序'),
  QaFilterOption(2, '按评论数排序'),
];

/// 官方科目列表的第一项固定是「全部科目」（topicId = 0）。
const String kQaAllSubjectsLabel = '全部科目';

/// 时间范围类型：官方的 `Time.Unlimited / ThisWeek / ThisMonth / Custom`。
enum QaTimeKind { unlimited, thisWeek, thisMonth, custom }

/// 接口时间格式：官方 `CollectSessionRespKt.SDF_WITH_SECONDS`。
String formatQaApiTime(DateTime time) {
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${pad(time.month)}-${pad(time.day)} '
      '${pad(time.hour)}:${pad(time.minute)}:${pad(time.second)}';
}

/// 标签时间格式：官方 `parseStartTime()` 会把秒裁掉。
String formatQaMinute(DateTime time) {
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${pad(time.month)}-${pad(time.day)} '
      '${pad(time.hour)}:${pad(time.minute)}';
}

/// 一个时间筛选值（加入时间 / 更新时间 / 收藏时间各一份）。
class QaTimeFilter {
  const QaTimeFilter(this.kind, {this.start, this.end});

  final QaTimeKind kind;

  /// 仅 [QaTimeKind.custom] 使用；任一端可以为空（官方允许只选开始或结束）。
  final DateTime? start;
  final DateTime? end;

  static const QaTimeFilter unlimited = QaTimeFilter(QaTimeKind.unlimited);

  bool get isUnlimited => kind == QaTimeKind.unlimited;

  bool get isCustom => kind == QaTimeKind.custom;

  bool get hasCustomRange => isCustom && (start != null || end != null);

  /// 官方 `hasTimeRange()`：自定义但两端都空时退回「不限」。
  QaTimeFilter normalized() =>
      isCustom && !hasCustomRange ? unlimited : this;

  /// 官方标签规则：
  /// - 有范围的自定义时间 → `起~止` / `起以后` / `止以前`；
  /// - 其余用枚举文案（不限 / 本周 / 本月 / 自定义）。
  String get label {
    switch (kind) {
      case QaTimeKind.unlimited:
        return '不限';
      case QaTimeKind.thisWeek:
        return '本周';
      case QaTimeKind.thisMonth:
        return '本月';
      case QaTimeKind.custom:
        if (!hasCustomRange) return '自定义';
        if (start != null && end != null) {
          return '${formatQaMinute(start!)}~${formatQaMinute(end!)}';
        }
        if (start != null) return '${formatQaMinute(start!)}以后';
        return '${formatQaMinute(end!)}以前';
    }
  }

  /// 转换成请求里的 `{start, end}`。
  ///
  /// 官方「本周 / 本月」只给开始时间（结束为空）：本周从周一 00:00:00 起，
  /// 本月从 1 号 00:00:00 起；自定义时间带完整秒，格式与官方一致。
  ({String start, String end}) apiRange({DateTime? now}) {
    final clock = now ?? DateTime.now();
    switch (kind) {
      case QaTimeKind.unlimited:
        return (start: '', end: '');
      case QaTimeKind.thisWeek:
        final day = DateTime(clock.year, clock.month, clock.day);
        final monday = day.subtract(Duration(days: clock.weekday - 1));
        return (start: formatQaApiTime(monday), end: '');
      case QaTimeKind.thisMonth:
        return (
          start: formatQaApiTime(DateTime(clock.year, clock.month, 1)),
          end: '',
        );
      case QaTimeKind.custom:
        return (
          start: start == null ? '' : formatQaApiTime(start!),
          end: end == null ? '' : formatQaApiTime(end!),
        );
    }
  }

  @override
  bool operator ==(Object other) =>
      other is QaTimeFilter &&
      other.kind == kind &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(kind, start, end);
}

/// 整份筛选条件：科目 + 我的 + 教师 + 问答状态 + 三种时间 + 排序。
class QaFilterState {
  const QaFilterState({
    this.subjectId = 0,
    this.subjectName = kQaAllSubjectsLabel,
    this.myKeys = const <int>{0},
    this.teacherKeys = const <int>{0},
    this.questionState = 0,
    this.joined = QaTimeFilter.unlimited,
    this.updated = QaTimeFilter.unlimited,
    this.favorite = QaTimeFilter.unlimited,
    this.sortKey = 0,
  });

  /// 科目：0 是「全部科目」，与官方 `InitialSubject` 一致。
  final int subjectId;
  final String subjectName;

  /// 「我的」多选键值，官方默认 `[不限]`。
  final Set<int> myKeys;

  /// 「教师」多选键值，官方默认 `[不限]`。
  final Set<int> teacherKeys;

  /// 问答状态：0 不限 / 1 进行中 / 2 已关闭。
  final int questionState;

  final QaTimeFilter joined;
  final QaTimeFilter updated;

  /// 收藏列表专用的「收藏时间」。
  final QaTimeFilter favorite;

  /// 排序：0 更新时间 / 1 加入时间 / 2 评论数。
  final int sortKey;

  bool get hasSubject => subjectId != 0;

  String get subjectLabel =>
      subjectName.trim().isEmpty ? kQaAllSubjectsLabel : subjectName;

  String get sortLabel => kQaSortOptions
      .firstWhere(
        (option) => option.value == sortKey,
        orElse: () => kQaSortOptions.first,
      )
      .label;

  /// 官方 `FilterConditions.c()`：只统计「我的 / 教师 / 状态 / 加入 / 更新」五项，
  /// 用于「筛选」按钮上的数字角标。
  int get activeCount {
    var count = 0;
    if (!_isUnlimited(myKeys)) count++;
    if (!_isUnlimited(teacherKeys)) count++;
    if (questionState != 0) count++;
    if (!joined.isUnlimited) count++;
    if (!updated.isUnlimited) count++;
    return count;
  }

  /// 合并成一个「筛选」入口后，角标把科目与排序也算进去。
  int get badgeCount {
    var count = activeCount;
    if (hasSubject) count++;
    if (sortKey != 0) count++;
    return count;
  }

  /// 普通列表是否带了筛选（不含科目与排序）。
  bool get hasConditions => activeCount > 0;

  /// 收藏列表是否带了收藏时间筛选。
  bool get hasFavoriteRange => !favorite.isUnlimited;

  QaFilterState copyWith({
    int? subjectId,
    String? subjectName,
    Set<int>? myKeys,
    Set<int>? teacherKeys,
    int? questionState,
    QaTimeFilter? joined,
    QaTimeFilter? updated,
    QaTimeFilter? favorite,
    int? sortKey,
  }) {
    return QaFilterState(
      subjectId: subjectId ?? this.subjectId,
      subjectName: subjectName ?? this.subjectName,
      myKeys: myKeys ?? this.myKeys,
      teacherKeys: teacherKeys ?? this.teacherKeys,
      questionState: questionState ?? this.questionState,
      joined: joined ?? this.joined,
      updated: updated ?? this.updated,
      favorite: favorite ?? this.favorite,
      sortKey: sortKey ?? this.sortKey,
    );
  }

  /// 「筛选」面板的「重置」：只清空面板里的五项，保留科目与排序
  /// （官方 `filterReset(筛选)` 的行为）。
  QaFilterState resetConditions() => copyWith(
    myKeys: const <int>{0},
    teacherKeys: const <int>{0},
    questionState: 0,
    joined: QaTimeFilter.unlimited,
    updated: QaTimeFilter.unlimited,
  );

  /// 「科目」面板的「重置」。
  QaFilterState resetSubject() =>
      copyWith(subjectId: 0, subjectName: kQaAllSubjectsLabel);

  /// 收藏面板的「重置」。
  QaFilterState resetFavorite() => copyWith(favorite: QaTimeFilter.unlimited);

  /// 合并面板的「重置」：科目、五组条件、排序全部回到默认。
  QaFilterState resetAll() => const QaFilterState();

  static bool _isUnlimited(Set<int> keys) => keys.isEmpty || keys.contains(0);

  /// 官方多选点击逻辑（`HomeFilterViewModel.p`）：
  /// 点「不限」→ 只剩不限；点其它项 → 去掉不限后取反，若被全部取消则回到不限。
  static Set<int> toggleMulti(Set<int> current, int value) {
    if (value == 0) return const <int>{0};
    final next = <int>{...current}..remove(0);
    if (!next.add(value)) next.remove(value);
    return next.isEmpty ? const <int>{0} : next;
  }

  /// 请求用的键值列表，保持选中顺序不敏感：0 与其它值不会同时出现。
  List<int> get myRequestKeys => _requestKeys(myKeys);

  List<int> get teacherRequestKeys => _requestKeys(teacherKeys);

  static List<int> _requestKeys(Set<int> keys) {
    if (keys.isEmpty || keys.contains(0)) return const <int>[0];
    final sorted = keys.toList()..sort();
    return sorted;
  }

  @override
  bool operator ==(Object other) =>
      other is QaFilterState &&
      other.subjectId == subjectId &&
      other.subjectName == subjectName &&
      _setEquals(other.myKeys, myKeys) &&
      _setEquals(other.teacherKeys, teacherKeys) &&
      other.questionState == questionState &&
      other.joined == joined &&
      other.updated == updated &&
      other.favorite == favorite &&
      other.sortKey == sortKey;

  @override
  int get hashCode => Object.hash(
    subjectId,
    subjectName,
    Object.hashAllUnordered(myKeys),
    Object.hashAllUnordered(teacherKeys),
    questionState,
    joined,
    updated,
    favorite,
    sortKey,
  );
}

/// `Set` 比较；避免为了一个相等判断引入 foundation 的完整依赖。
bool _setEquals(Set<int> a, Set<int> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final value in a) {
    if (!b.contains(value)) return false;
  }
  return true;
}
