import 'package:flutter/material.dart';

import '../../core/responsive/breakpoints.dart';
import '../../data/models/quora.dart';
import '../../shared/widgets/md3e_surfaces.dart';
import 'qa_filter_state.dart';

/// 打开随身答筛选面板：科目 / 我的 / 教师 / 加入时间 / 更新时间 / 问答状态 / 排序
/// 全部合并在一个面板里，确认后返回新的筛选值，取消返回 null。
///
/// 布局跟随窗口宽度：宽屏居中弹窗，窄屏底部抽屉；分组内部的 chip 用
/// 自适应宽度换行（同测评筛选），不再固定一行 4 个，手机上不会挤成一团。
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
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      child: Column(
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
                stops: [0, 0.95, 1],
              ).createShader(rect),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                children: [
                  _section(
                    title: '科目',
                    children: [
                      _chip(
                        label: kQaAllSubjectsLabel,
                        selected: _draft.subjectId == 0,
                        onTap: () =>
                            setState(() => _draft = _draft.resetSubject()),
                      ),
                      for (final topic in widget.topics)
                        _chip(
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
                    _timeSection(
                      '收藏时间',
                      _draft.favorite,
                      (value) => _draft.copyWith(favorite: value),
                    )
                  else ...[
                    _multiSection(
                      '我的',
                      kQaMyOptions,
                      _draft.myKeys,
                      (keys) => _draft.copyWith(myKeys: keys),
                    ),
                    _multiSection(
                      '教师',
                      kQaTeacherOptions,
                      _draft.teacherKeys,
                      (keys) => _draft.copyWith(teacherKeys: keys),
                    ),
                    _timeSection(
                      '加入时间',
                      _draft.joined,
                      (value) => _draft.copyWith(joined: value),
                    ),
                    _timeSection(
                      '更新时间',
                      _draft.updated,
                      (value) => _draft.copyWith(updated: value),
                    ),
                    _singleSection(
                      '问答状态',
                      kQaStateOptions,
                      _draft.questionState,
                      (value) => _draft.copyWith(questionState: value),
                    ),
                    _singleSection(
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
          _buildFooter(),
        ],
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
      child: Row(
        children: [
          Text(
            '筛选',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: () => setState(() {
              _draft = widget.collectMode
                  ? _draft.resetSubject().resetFavorite()
                  : _draft.resetAll();
            }),
            child: const Text('重置'),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return SafeArea(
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
                onPressed: () => Navigator.of(context).pop(_draft),
                child: const Text('确定'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 一组筛选项：标题（可带提示）+ 自适应宽度的 chip 流。
  ///
  /// chip 用 `Wrap` 而不是固定列数，长科目名与「按更新时间排序」这类长文案
  /// 会自动换行，窄屏不会把字压到省略号。
  Widget _section({
    required String title,
    String? hint,
    required List<Widget> children,
    Widget? footer,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (hint != null) ...[
              const SizedBox(width: 6),
              Text(
                hint,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Md3ePanel(
          color: theme.colorScheme.surfaceContainerLow,
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 8, runSpacing: 8, children: children),
        ),
        if (footer != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: footer),
        const SizedBox(height: 22),
      ],
    );
  }

  Widget _multiSection(
    String title,
    List<QaFilterOption> options,
    Set<int> selected,
    QaFilterState Function(Set<int> keys) apply,
  ) {
    return _section(
      title: title,
      hint: '（可多选）',
      children: [
        for (final option in options)
          _chip(
            label: option.label,
            selected: selected.contains(option.value),
            onTap: () => setState(() {
              _draft = apply(QaFilterState.toggleMulti(selected, option.value));
            }),
          ),
      ],
    );
  }

  Widget _singleSection(
    String title,
    List<QaFilterOption> options,
    int selected,
    QaFilterState Function(int value) apply,
  ) {
    return _section(
      title: title,
      children: [
        for (final option in options)
          _chip(
            label: option.label,
            selected: selected == option.value,
            onTap: () => setState(() => _draft = apply(option.value)),
          ),
      ],
    );
  }

  Widget _timeSection(
    String title,
    QaTimeFilter value,
    QaFilterState Function(QaTimeFilter value) apply,
  ) {
    final theme = Theme.of(context);
    return _section(
      title: title,
      children: [
        _chip(
          label: '不限',
          selected: value.isUnlimited,
          onTap: () => setState(() => _draft = apply(QaTimeFilter.unlimited)),
        ),
        _chip(
          label: '本周',
          selected: value.kind == QaTimeKind.thisWeek,
          onTap: () => setState(
            () => _draft = apply(const QaTimeFilter(QaTimeKind.thisWeek)),
          ),
        ),
        _chip(
          label: '本月',
          selected: value.kind == QaTimeKind.thisMonth,
          onTap: () => setState(
            () => _draft = apply(const QaTimeFilter(QaTimeKind.thisMonth)),
          ),
        ),
        _chip(
          label: '自定义',
          selected: value.isCustom,
          onTap: () => _pickCustomTime(value, apply),
        ),
      ],
      // 选好自定义范围后，把「起~止」显示在 chip 下方（同测评筛选）。
      footer: value.hasCustomRange
          ? Text(
              value.label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          : null,
    );
  }

  Future<void> _pickCustomTime(
    QaTimeFilter current,
    QaFilterState Function(QaTimeFilter value) apply,
  ) async {
    final picked = await showQaCustomTimeDialog(context, initial: current);
    if (picked == null || !mounted) return;
    setState(() => _draft = apply(picked));
  }

  /// M3E 筛选 chip：选中用 `secondaryContainer` 色调填充 + 加粗，未选中用
  /// `surfaceContainerHighest`；宽度随文字走，都不加描边和投影。
  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final borderRadius = BorderRadius.circular(10);
    return Material(
      color: selected
          ? scheme.secondaryContainer
          : scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: borderRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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

  Widget _row(
    String label,
    DateTime? value,
    ValueChanged<DateTime?> onChanged,
  ) {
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('开始时间不能大于结束时间')));
      return;
    }
    if (_start == null && _end == null) {
      Navigator.of(context).pop(QaTimeFilter.unlimited);
      return;
    }
    Navigator.of(
      context,
    ).pop(QaTimeFilter(QaTimeKind.custom, start: _start, end: _end));
  }
}
