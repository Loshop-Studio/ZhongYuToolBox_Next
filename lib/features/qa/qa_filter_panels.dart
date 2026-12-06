import 'package:flutter/material.dart';

import '../../core/responsive/breakpoints.dart';
import '../../data/models/quora.dart';
import '../../shared/widgets/md3_expressive_icon_button.dart';
import '../../shared/widgets/md3e_surfaces.dart';
import 'qa_filter_state.dart';

/// 打开随身答筛选面板：科目 / 我的 / 教师 / 加入时间 / 更新时间 / 问答状态 / 排序
/// 全部合并在一个面板里，确认后返回新的筛选值，取消返回 null。
///
/// 布局跟随窗口宽度：宽屏居中弹窗，窄屏底部抽屉（与「编辑分类」一致）。
Future<QaFilterState?> showQaFilterPanel(
  BuildContext context, {
  required QaFilterState filter,
  required List<QuoraTopic> topics,
  required bool collectMode,
}) {
  final content = QaFilterPanel(
    filter: filter,
    topics: topics,
    collectMode: collectMode,
  );
  if (context.isDesktopLayout) {
    return showDialog<QaFilterState>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.84,
          ),
          child: content,
        ),
      ),
    );
  }
  return showModalBottomSheet<QaFilterState>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    // 与弹窗同色阶，让分组用的 surfaceContainerLow 在抽屉上也能看出来。
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
    builder: (sheetContext) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.9,
      ),
      child: content,
    ),
  );
}

/// 筛选面板内容（MD3E：无投影、纯色调表面、大圆角、分组不画分隔线）。
///
/// 交互与官方一致：
/// - 「科目」「问答状态」「排序」单选；
/// - 「我的」「教师」多选，点「不限」清空同组其它项，点空回到「不限」；
/// - 时间按 不限 / 本周 / 本月 / 自定义 选择，自定义可只选一端；
/// - 「重置」清空全部分组（合并后包含科目与排序）。
class QaFilterPanel extends StatefulWidget {
  const QaFilterPanel({
    super.key,
    required this.filter,
    required this.topics,
    required this.collectMode,
  });

  final QaFilterState filter;

  /// 接口下发的科目（`GetQuoraStudentTopicsAsync`），「全部科目」由面板自己补。
  final List<QuoraTopic> topics;

  /// 收藏列表只有「科目 + 收藏时间」。
  final bool collectMode;

  @override
  State<QaFilterPanel> createState() => _QaFilterPanelState();
}

class _QaFilterPanelState extends State<QaFilterPanel> {
  late QaFilterState _draft = widget.filter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(theme),
        Flexible(
          // 底部轻微淡出，避免滚动区在按钮上方被硬切一半（M3E 不用分隔线）。
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white, Colors.white, Colors.transparent],
              stops: [0, 0.94, 1],
            ).createShader(rect),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildGroup(
                    '科目',
                    [
                      _QaFilterChip(
                        label: kQaAllSubjectsLabel,
                        selected: _draft.subjectId == 0,
                        onTap: () =>
                            setState(() => _draft = _draft.resetSubject()),
                      ),
                      for (final topic in widget.topics)
                        _QaFilterChip(
                          label: topic.name,
                          selected: _draft.subjectId == topic.id,
                          onTap: () => setState(
                            () => _draft = _draft.copyWith(
                              subjectId: topic.id,
                              subjectName: topic.name,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (widget.collectMode)
                    _buildTimeGroup(
                      '收藏时间',
                      _draft.favorite,
                      (value) => _draft.copyWith(favorite: value),
                    )
                  else ...[
                    _buildMultiGroup(
                      '我的',
                      kQaMyOptions,
                      _draft.myKeys,
                      (keys) => _draft.copyWith(myKeys: keys),
                    ),
                    _buildMultiGroup(
                      '教师',
                      kQaTeacherOptions,
                      _draft.teacherKeys,
                      (keys) => _draft.copyWith(teacherKeys: keys),
                    ),
                    _buildTimeGroup(
                      '加入时间',
                      _draft.joined,
                      (value) => _draft.copyWith(joined: value),
                    ),
                    _buildTimeGroup(
                      '更新时间',
                      _draft.updated,
                      (value) => _draft.copyWith(updated: value),
                    ),
                    _buildSingleGroup(
                      '问答状态',
                      kQaStateOptions,
                      _draft.questionState,
                      (value) => _draft.copyWith(questionState: value),
                    ),
                    _buildSingleGroup(
                      '排序',
                      kQaSortOptions,
                      _draft.sortKey,
                      (value) => _draft.copyWith(sortKey: value),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        _buildFooter(),
      ],
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(56, 20, 56, 12),
          child: Text(
            '筛选',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: Md3ExpressiveIconButton(
            icon: Icons.close,
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
      child: Row(
        children: [
          OutlinedButton(
            onPressed: () => setState(() {
              _draft = widget.collectMode
                  ? _draft.resetSubject().resetFavorite()
                  : _draft.resetAll();
            }),
            child: const Text('重置'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_draft),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  Widget _buildGroup(String title, List<Widget> chips) {
    return Md3eSectionCard(
      title: title,
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(12),
      child: _QaChipGrid(children: chips),
    );
  }

  Widget _buildMultiGroup(
    String title,
    List<QaFilterOption> options,
    Set<int> selected,
    QaFilterState Function(Set<int> keys) apply,
  ) {
    return _buildGroup(title, [
      for (final option in options)
        _QaFilterChip(
          label: option.label,
          selected: selected.contains(option.value),
          onTap: () => setState(() {
            _draft = apply(
              QaFilterState.toggleMulti(selected, option.value),
            );
          }),
        ),
    ]);
  }

  Widget _buildSingleGroup(
    String title,
    List<QaFilterOption> options,
    int selected,
    QaFilterState Function(int value) apply,
  ) {
    return _buildGroup(title, [
      for (final option in options)
        _QaFilterChip(
          label: option.label,
          selected: selected == option.value,
          onTap: () => setState(() => _draft = apply(option.value)),
        ),
    ]);
  }

  Widget _buildTimeGroup(
    String title,
    QaTimeFilter value,
    QaFilterState Function(QaTimeFilter value) apply,
  ) {
    return _buildGroup(title, [
      _QaFilterChip(
        label: '不限',
        selected: value.isUnlimited,
        onTap: () => setState(() => _draft = apply(QaTimeFilter.unlimited)),
      ),
      _QaFilterChip(
        label: '本周',
        selected: value.kind == QaTimeKind.thisWeek,
        onTap: () => setState(
          () => _draft = apply(const QaTimeFilter(QaTimeKind.thisWeek)),
        ),
      ),
      _QaFilterChip(
        label: '本月',
        selected: value.kind == QaTimeKind.thisMonth,
        onTap: () => setState(
          () => _draft = apply(const QaTimeFilter(QaTimeKind.thisMonth)),
        ),
      ),
      _QaFilterChip(
        // 已选自定义范围时，这颗按钮直接显示「起~止」/「起以后」/「止以前」。
        label: value.isCustom ? value.label : '自定义',
        tooltip: value.isCustom ? value.label : '自定义时间',
        selected: value.isCustom,
        onTap: () => _pickCustomTime(value, apply),
      ),
    ]);
  }

  Future<void> _pickCustomTime(
    QaTimeFilter current,
    QaFilterState Function(QaTimeFilter value) apply,
  ) async {
    final picked = await showQaCustomTimeDialog(context, initial: current);
    if (picked == null || !mounted) return;
    setState(() => _draft = apply(picked));
  }
}

/// 等宽网格：官方是 4 列，这里沿用 4 列，但 chip 用 M3E 的色调填充样式。
class _QaChipGrid extends StatelessWidget {
  const _QaChipGrid({required this.children});

  final List<Widget> children;

  static const int _columns = 4;
  static const double _gap = 8;
  static const double _height = 38;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final itemWidth = ((width - _gap * (_columns - 1)) / _columns)
            .clamp(0.0, width)
            .toDouble();
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (final child in children)
              SizedBox(width: itemWidth, height: _height, child: child),
          ],
        );
      },
    );
  }
}

/// M3E 筛选 chip：选中用 `secondaryContainer` 色调填充 + 加粗，未选中用
/// `surfaceContainerHighest`；都不加描边和投影。
class _QaFilterChip extends StatelessWidget {
  const _QaFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.tooltip,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final borderRadius = BorderRadius.circular(12);
    return Tooltip(
      message: tooltip ?? label,
      waitDuration: const Duration(milliseconds: 600),
      child: Material(
        color: selected
            ? scheme.secondaryContainer
            : scheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(borderRadius: borderRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: selected
                      ? scheme.onSecondaryContainer
                      : scheme.onSurface,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 官方自定义时间选择：开始 / 结束各自「日期 + 时间」，两端都可以留空。
Future<QaTimeFilter?> showQaCustomTimeDialog(
  BuildContext context, {
  required QaTimeFilter initial,
}) {
  return showDialog<QaTimeFilter>(
    context: context,
    builder: (_) => _QaCustomTimeDialog(initial: initial),
  );
}

class _QaCustomTimeDialog extends StatefulWidget {
  const _QaCustomTimeDialog({required this.initial});

  final QaTimeFilter initial;

  @override
  State<_QaCustomTimeDialog> createState() => _QaCustomTimeDialogState();
}

class _QaCustomTimeDialogState extends State<_QaCustomTimeDialog> {
  late DateTime? _start = widget.initial.isCustom ? widget.initial.start : null;
  late DateTime? _end = widget.initial.isCustom ? widget.initial.end : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('自定义时间'),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _row('开始时间', _start, (value) => setState(() => _start = value)),
            const SizedBox(height: 12),
            _row('结束时间', _end, (value) => setState(() => _end = value)),
            const SizedBox(height: 12),
            Text(
              '只选一端时按「以后 / 以前」筛选，两端都空等于不限。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() {
            _start = null;
            _end = null;
          }),
          child: const Text('清空'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('确定')),
      ],
    );
  }

  Widget _row(String label, DateTime? value, ValueChanged<DateTime?> onChanged) {
    final theme = Theme.of(context);
    final dateText = value == null
        ? '选择日期'
        : formatQaMinute(value).split(' ').first;
    final timeText = value == null
        ? '选择时间'
        : formatQaMinute(value).split(' ').last;
    return Row(
      children: [
        SizedBox(
          width: 64,
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        Expanded(
          child: OutlinedButton(
            onPressed: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                firstDate: DateTime(now.year - 3),
                lastDate: DateTime(now.year + 1),
                initialDate: value ?? now,
              );
              if (picked == null) return;
              onChanged(
                DateTime(
                  picked.year,
                  picked.month,
                  picked.day,
                  value?.hour ?? 0,
                  value?.minute ?? 0,
                ),
              );
            },
            child: Text(dateText, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton(
            onPressed: () async {
              final base = value ?? DateTime.now();
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(base),
              );
              if (picked == null) return;
              onChanged(
                DateTime(
                  base.year,
                  base.month,
                  base.day,
                  picked.hour,
                  picked.minute,
                ),
              );
            },
            child: Text(timeText, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ],
    );
  }

  void _submit() {
    if (_start != null && _end != null && _start!.isAfter(_end!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('开始时间不能大于结束时间')),
      );
      return;
    }
    if (_start == null && _end == null) {
      Navigator.of(context).pop(QaTimeFilter.unlimited);
      return;
    }
    Navigator.of(context).pop(
      QaTimeFilter(QaTimeKind.custom, start: _start, end: _end),
    );
  }
}
