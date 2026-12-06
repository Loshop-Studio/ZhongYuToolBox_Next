import 'package:flutter/material.dart';

import '../../core/responsive/breakpoints.dart';
import '../../data/models/exam_filter.dart';

/// 打开测评筛选面板；返回 null 表示取消。
///
/// 桌面端用居中弹窗（[showDialog]），移动端用底部面板（[showModalBottomSheet]）。
Future<ExamFilter?> showExamFilterSheet(
  BuildContext context, {
  required ExamFilter current,
  required List<({int id, String name})> topics,
  List<({int id, String name})> grades = const [],
}) {
  final panel = _ExamFilterSheet(
    current: current,
    topics: topics,
    grades: grades,
  );
  if (context.isDesktopLayout) {
    return showDialog<ExamFilter>(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
          child: panel,
        ),
      ),
    );
  }
  return showModalBottomSheet<ExamFilter>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => panel,
  );
}

class _ExamFilterSheet extends StatefulWidget {
  const _ExamFilterSheet({
    required this.current,
    required this.topics,
    required this.grades,
  });

  final ExamFilter current;
  final List<({int id, String name})> topics;
  final List<({int id, String name})> grades;

  @override
  State<_ExamFilterSheet> createState() => _ExamFilterSheetState();
}

class _ExamFilterSheetState extends State<_ExamFilterSheet> {
  late Set<int> _topicIds;
  late int? _gradeId;
  late int? _examTaskType;
  late int? _submitAllow;
  late int _timePreset;
  String? _startTime;
  String? _endTime;

  @override
  void initState() {
    super.initState();
    _topicIds = {...widget.current.topicIds};
    _gradeId = widget.current.gradeId;
    _examTaskType = widget.current.examTaskType;
    _submitAllow = widget.current.submitAllow;
    _startTime = widget.current.startTime;
    _endTime = widget.current.endTime;
    _timePreset = widget.current.startTime != null ? 3 : 0;
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            label,
            style: textTheme.labelLarge?.copyWith(
              color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _section({
    required String title,
    String? hint,
    required List<Widget> children,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (hint != null) ...[
              const SizedBox(width: 6),
              Text(
                hint,
                style: textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: children),
        const SizedBox(height: 22),
      ],
    );
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      helpText: '选择开始时间区间',
      saveText: '确定',
    );
    if (range == null || !mounted) return;
    setState(() {
      _timePreset = 3;
      _startTime = ExamFilter.dayStart(range.start);
      _endTime = ExamFilter.dayEnd(range.end);
    });
  }

  void _applyPreset(int preset) {
    final range = ExamFilter.presetRange(preset, DateTime.now());
    setState(() {
      _timePreset = preset;
      _startTime = range?.start;
      _endTime = range?.end;
    });
  }

  void _reset() {
    setState(() {
      _topicIds = <int>{};
      _gradeId = null;
      _examTaskType = null;
      _submitAllow = null;
      _timePreset = 0;
      _startTime = null;
      _endTime = null;
    });
  }

  void _submit() {
    Navigator.of(context).pop(
      ExamFilter(
        topicIds: _topicIds,
        gradeId: _gradeId,
        examTaskType: _examTaskType,
        submitAllow: _submitAllow,
        startTime: _startTime,
        endTime: _endTime,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Text(
                  '筛选',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(onPressed: _reset, child: const Text('重置')),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          Flexible(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              children: [
                _section(
                  title: '科目',
                  hint: '（可多选）',
                  children: [
                    _chip(
                      label: '全部',
                      selected: _topicIds.isEmpty,
                      onTap: () => setState(_topicIds.clear),
                    ),
                    for (final topic in widget.topics)
                      _chip(
                        label: topic.name,
                        selected: _topicIds.contains(topic.id),
                        onTap: () => setState(() {
                          if (!_topicIds.add(topic.id)) {
                            _topicIds.remove(topic.id);
                          }
                        }),
                      ),
                  ],
                ),
                if (widget.grades.isNotEmpty)
                  _section(
                    title: '年级',
                    children: [
                      _chip(
                        label: '全部',
                        selected: _gradeId == null,
                        onTap: () => setState(() => _gradeId = null),
                      ),
                      for (final grade in widget.grades)
                        _chip(
                          label: grade.name,
                          selected: _gradeId == grade.id,
                          onTap: () => setState(() => _gradeId = grade.id),
                        ),
                    ],
                  ),
                _section(
                  title: '测评类型',
                  children: [
                    _chip(
                      label: '全部',
                      selected: _examTaskType == null,
                      onTap: () => setState(() => _examTaskType = null),
                    ),
                    for (final item in const [
                      (ExamFilter.typeExempt, '免交'),
                      (ExamFilter.typeSelfCorrect, '自批'),
                      (ExamFilter.typeOnline, '网阅'),
                      (ExamFilter.typeUrge, '催交'),
                    ])
                      _chip(
                        label: item.$2,
                        selected: _examTaskType == item.$1,
                        onTap: () => setState(() => _examTaskType = item.$1),
                      ),
                  ],
                ),
                _section(
                  title: '是否逾期',
                  children: [
                    _chip(
                      label: '全部',
                      selected: _submitAllow == null,
                      onTap: () => setState(() => _submitAllow = null),
                    ),
                    _chip(
                      label: '未逾期',
                      selected: _submitAllow == ExamFilter.notOverdue,
                      onTap: () =>
                          setState(() => _submitAllow = ExamFilter.notOverdue),
                    ),
                    _chip(
                      label: '已逾期',
                      selected: _submitAllow == ExamFilter.overdue,
                      onTap: () =>
                          setState(() => _submitAllow = ExamFilter.overdue),
                    ),
                  ],
                ),
                _section(
                  title: '开始时间',
                  children: [
                    _chip(
                      label: '全部',
                      selected: _timePreset == 0,
                      onTap: () => _applyPreset(0),
                    ),
                    _chip(
                      label: '本周',
                      selected: _timePreset == 1,
                      onTap: () => _applyPreset(1),
                    ),
                    _chip(
                      label: '本月',
                      selected: _timePreset == 2,
                      onTap: () => _applyPreset(2),
                    ),
                    _chip(
                      label: '自定义',
                      selected: _timePreset == 3,
                      onTap: _pickRange,
                    ),
                  ],
                ),
                if (_timePreset == 3 && _startTime != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 12),
                    child: Text(
                      '${_startTime!.substring(0, 10)} ~ ${_endTime!.substring(0, 10)}',
                      style: textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _submit,
                      child: const Text('确定'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
