import 'package:flutter/material.dart';

import '../../data/models/quora.dart';

/// 筛选值快照：抽屉/弹窗只在「应用」时提交给 QaPage。
class QaFilterValues {
  const QaFilterValues({
    required this.topicId,
    required this.watchMode,
    this.updateRange,
    this.joinRange,
  });

  final int topicId;
  final int watchMode;
  final DateTimeRange? updateRange;
  final DateTimeRange? joinRange;
}

/// 问答筛选内容：移动端放进右侧抽屉，Windows/桌面端放进 Dialog。
///
/// 内部维护草稿值，取消/点遮罩关闭不会改动列表页的已应用筛选。
class QaFilterSheet extends StatefulWidget {
  const QaFilterSheet({
    super.key,
    required this.topics,
    required this.initialTopicId,
    required this.initialWatchMode,
    required this.initialUpdateRange,
    required this.initialJoinRange,
    required this.onApply,
    required this.onCancel,
  });

  /// 接口返回的当前学生科目；为空时只显示「全部学科」。
  final List<QuoraTopic> topics;
  final int initialTopicId;
  final int initialWatchMode;
  final DateTimeRange? initialUpdateRange;
  final DateTimeRange? initialJoinRange;
  final ValueChanged<QaFilterValues> onApply;
  final VoidCallback onCancel;

  @override
  State<QaFilterSheet> createState() => _QaFilterSheetState();
}

class _QaFilterSheetState extends State<QaFilterSheet> {
  late int _topicId;
  late int _watchMode;
  late DateTimeRange? _updateRange;
  late DateTimeRange? _joinRange;

  @override
  void initState() {
    super.initState();
    _topicId = widget.initialTopicId;
    if (_topicId != 0 && !widget.topics.any((topic) => topic.id == _topicId)) {
      _topicId = 0;
    }
    _watchMode = widget.initialWatchMode;
    _updateRange = widget.initialUpdateRange;
    _joinRange = widget.initialJoinRange;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
          child: Row(
            children: [
              Text('筛选', style: theme.textTheme.titleLarge),
              const Spacer(),
              IconButton(
                tooltip: '关闭',
                onPressed: widget.onCancel,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  key: ValueKey<int>(_topicId),
                  initialValue: _topicId,
                  elevation: 0,
                  dropdownColor: theme.colorScheme.surfaceContainer,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '学科',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<int>(value: 0, child: Text('全部学科')),
                    for (final topic in widget.topics)
                      DropdownMenuItem<int>(
                        value: topic.id,
                        child: Text(topic.name),
                      ),
                  ],
                  onChanged: (value) => setState(() => _topicId = value ?? 0),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _pickDate(update: true),
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: Text(
                        _updateRange == null
                            ? '更新时间'
                            : '更新于 ${_day(_updateRange!.start)} ~ ${_day(_updateRange!.end)}',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _pickDate(update: false),
                      icon: const Icon(
                        Icons.event_available_outlined,
                        size: 18,
                      ),
                      label: Text(
                        _joinRange == null
                            ? '创建时间'
                            : '创建于 ${_day(_joinRange!.start)} ~ ${_day(_joinRange!.end)}',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment<int>(value: 0, label: Text('全部')),
                    ButtonSegment<int>(value: 1, label: Text('我关注')),
                    ButtonSegment<int>(value: 2, label: Text('已回复')),
                    ButtonSegment<int>(value: 3, label: Text('未回复')),
                  ],
                  selected: <int>{_watchMode},
                  onSelectionChanged: (selection) =>
                      setState(() => _watchMode = selection.first),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              TextButton(onPressed: _reset, child: const Text('重置')),
              const Spacer(),
              TextButton(onPressed: widget.onCancel, child: const Text('取消')),
              const SizedBox(width: 8),
              FilledButton(onPressed: _apply, child: const Text('应用')),
            ],
          ),
        ),
      ],
    );
  }

  void _reset() {
    setState(() {
      _topicId = 0;
      _watchMode = 0;
      _updateRange = null;
      _joinRange = null;
    });
  }

  void _apply() {
    widget.onApply(
      QaFilterValues(
        topicId: _topicId,
        watchMode: _watchMode,
        updateRange: _updateRange,
        joinRange: _joinRange,
      ),
    );
  }

  Future<void> _pickDate({required bool update}) async {
    final now = DateTime.now();
    final current =
        (update ? _updateRange : _joinRange) ??
        DateTimeRange(start: now.subtract(const Duration(days: 30)), end: now);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 1),
      initialDateRange: current,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (update) {
        _updateRange = picked;
      } else {
        _joinRange = picked;
      }
    });
  }

  String _day(DateTime time) {
    String pad(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${pad(time.month)}-${pad(time.day)}';
  }
}
