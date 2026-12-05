import 'package:flutter/material.dart';

import '../../core/responsive/breakpoints.dart';
import '../../data/models/mistake_filter.dart';
import '../../data/models/mistake_v2.dart';

/// 打开错题筛选：桌面端对话框，移动端底部抽屉。
Future<MistakeFilter?> showMistakeFilter(
  BuildContext context, {
  required MistakeFilter initial,
  required List<MistakeTopic> topics,
  required List<MistakeTag> tags,
}) {
  final panel = _MistakeFilterPanel(
    initial: initial,
    topics: topics,
    tags: tags,
    desktop: context.isDesktopLayout,
  );
  if (context.isDesktopLayout) {
    return showDialog<MistakeFilter>(context: context, builder: (_) => panel);
  }
  return showModalBottomSheet<MistakeFilter>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => panel,
  );
}

class _MistakeFilterPanel extends StatefulWidget {
  const _MistakeFilterPanel({
    required this.initial,
    required this.topics,
    required this.tags,
    required this.desktop,
  });

  final MistakeFilter initial;
  final List<MistakeTopic> topics;
  final List<MistakeTag> tags;
  final bool desktop;

  @override
  State<_MistakeFilterPanel> createState() => _MistakeFilterPanelState();
}

class _MistakeFilterPanelState extends State<_MistakeFilterPanel> {
  late int _timeType = widget.initial.timeType;
  late String? _startTime = widget.initial.startTime;
  late String? _endTime = widget.initial.endTime;
  late final Set<int> _topicIds = {...widget.initial.topicIds};
  late int? _diff = widget.initial.diff;
  late int? _attained = widget.initial.attainedLevel;
  late int? _error = widget.initial.errorReason;
  late final Set<int> _tagIds = {...widget.initial.tagIds};
  late bool _haveNoTag = widget.initial.haveNoTag;

  static const List<String> _diffLabels = ['简单', '一般', '困难'];
  static const List<String> _attainedLabels = ['不懂', '基本懂', '完全懂'];
  static const List<String> _errorLabels = ['概念', '审题', '运算', '粗心'];

  void _reset() {
    setState(() {
      _timeType = 0;
      _startTime = null;
      _endTime = null;
      _topicIds.clear();
      _diff = null;
      _attained = null;
      _error = null;
      _tagIds.clear();
      _haveNoTag = false;
    });
  }

  void _submit() {
    Navigator.of(context).pop(
      MistakeFilter(
        timeType: _timeType,
        startTime: _timeType == 3 ? _startTime : null,
        endTime: _timeType == 3 ? _endTime : null,
        topicIds: _topicIds,
        diff: _diff,
        attainedLevel: _attained,
        errorReason: _error,
        tagIds: _tagIds,
        haveNoTag: _haveNoTag,
      ),
    );
  }

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final DateTimeRange? initial;
    if (_startTime != null && _endTime != null) {
      final start = DateTime.tryParse(_startTime!);
      final end = DateTime.tryParse(_endTime!);
      initial = start != null && end != null
          ? DateTimeRange(start: start, end: end)
          : null;
    } else {
      initial = null;
    }
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: initial,
      helpText: '选择加入时间区间',
      saveText: '确定',
    );
    if (range == null || !mounted) return;
    setState(() {
      _timeType = 3;
      _startTime = _formatDate(range.start);
      _endTime = _formatDate(range.end);
    });
  }

  Widget _section({
    required String title,
    String? hint,
    Widget? footer,
    required List<Widget> children,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (hint != null) ...[
                const SizedBox(width: 8),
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
          if (footer != null) ...[const SizedBox(height: 8), footer],
        ],
      ),
    );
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

  Widget _singleOptions({
    required String title,
    required List<String> labels,
    required int? selected,
    required ValueChanged<int?> onChanged,
    String? hint,
  }) {
    return _section(
      title: title,
      hint: hint,
      children: [
        _chip(
          label: '全部',
          selected: selected == null,
          onTap: () => setState(() => onChanged(null)),
        ),
        _chip(
          label: '未打标签',
          selected: selected == 0,
          onTap: () => setState(() => onChanged(0)),
        ),
        for (var i = 0; i < labels.length; i++)
          _chip(
            label: labels[i],
            selected: selected == i + 1,
            onTap: () => setState(() => onChanged(i + 1)),
          ),
      ],
    );
  }

  Widget _buildContent() {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      children: [
        _section(
          title: '加入时间',
          footer: _timeType == 3 && _startTime != null && _endTime != null
              ? Text(
                  '$_startTime 至 $_endTime',
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              : null,
          children: [
            _chip(
              label: '全部',
              selected: _timeType == 0,
              onTap: () => setState(() {
                _timeType = 0;
                _startTime = null;
                _endTime = null;
              }),
            ),
            _chip(
              label: '近7天',
              selected: _timeType == 1,
              onTap: () => setState(() {
                _timeType = 1;
                _startTime = null;
                _endTime = null;
              }),
            ),
            _chip(
              label: '近30天',
              selected: _timeType == 2,
              onTap: () => setState(() {
                _timeType = 2;
                _startTime = null;
                _endTime = null;
              }),
            ),
            _chip(label: '自定义区间', selected: _timeType == 3, onTap: _pickRange),
          ],
        ),
        _section(
          title: '科目',
          hint: '可多选，至少选择1项',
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
                  if (!_topicIds.add(topic.id)) _topicIds.remove(topic.id);
                }),
              ),
          ],
        ),
        _singleOptions(
          title: '难易度',
          labels: _diffLabels,
          selected: _diff,
          onChanged: (value) => _diff = value,
        ),
        _singleOptions(
          title: '掌握度',
          labels: _attainedLabels,
          selected: _attained,
          onChanged: (value) => _attained = value,
        ),
        _singleOptions(
          title: '错误原因',
          labels: _errorLabels,
          selected: _error,
          onChanged: (value) => _error = value,
        ),
        _section(
          title: '自定义标签',
          children: [
            _chip(
              label: '全部',
              selected: _tagIds.isEmpty && !_haveNoTag,
              onTap: () => setState(() {
                _tagIds.clear();
                _haveNoTag = false;
              }),
            ),
            _chip(
              label: '未打标签',
              selected: _haveNoTag,
              onTap: () => setState(() {
                _haveNoTag = true;
                _tagIds.clear();
              }),
            ),
            for (final tag in widget.tags)
              _chip(
                label: tag.name,
                selected: _tagIds.contains(tag.id),
                onTap: () => setState(() {
                  _haveNoTag = false;
                  if (!_tagIds.add(tag.id)) _tagIds.remove(tag.id);
                }),
              ),
          ],
        ),
      ],
    );
  }

  Widget _footer() {
    return Row(
      children: [
        TextButton(onPressed: _reset, child: const Text('重置')),
        const Spacer(),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        const SizedBox(width: 8),
        FilledButton(onPressed: _submit, child: const Text('确定')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final content = _buildContent();

    if (widget.desktop) {
      return AlertDialog(
        title: const Text('筛选错题'),
        content: SizedBox(
          width: 640,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 560),
            child: content,
          ),
        ),
        actions: [
          TextButton(onPressed: _reset, child: const Text('重置')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(onPressed: _submit, child: const Text('确定')),
        ],
      );
    }

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '筛选错题',
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Flexible(child: content),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: _footer(),
            ),
          ],
        ),
      ),
    );
  }
}
