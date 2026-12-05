import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/responsive/breakpoints.dart';
import '../../data/api/quora_api.dart';
import '../../data/models/quora.dart';

/// 提问时选择的课程与标题。
class AskQuestionSelection {
  const AskQuestionSelection({required this.course, required this.summary});

  final QuoraCourse course;

  /// 标题（接口字段 `summary`），可为空。
  final String summary;
}

typedef CourseLoader = Future<List<QuoraCourse>> Function();

/// 选择提问课程 + 填写标题。
///
/// 桌面端弹窗、移动端底部抽屉；只展示 `allowQuora && state == 1` 的课程名称。
Future<AskQuestionSelection?> showAskQuestionPicker(
  BuildContext context, {
  CourseLoader? loadCourses,
}) {
  final loader = loadCourses ?? QuoraApi.getSubscribedCourses;
  final media = MediaQuery.sizeOf(context);
  final useDialog = context.isDesktopLayout || media.shortestSide >= 600;
  if (useDialog) {
    final height = (media.height - 96).clamp(320.0, 560.0);
    return showDialog<AskQuestionSelection>(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 440,
          height: height,
          child: _AskQuestionForm(loadCourses: loader),
        ),
      ),
    );
  }
  // 抽屉挂在根 Navigator 上：调用方在 AppShell 的分支 Navigator 里，
  // 若用默认的就近 Navigator，抽屉会被限制在 body 区域、停在底部 tab 上沿。
  return showModalBottomSheet<AskQuestionSelection>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      final inset = MediaQuery.viewInsetsOf(ctx).bottom;
      // 抽屉自己顶到屏幕底部了，底部安全区（手势条 / 横条）要在内容里让出来，
      // 否则「取消 / 下一步」会压在系统手势区上。
      final safeBottom = MediaQuery.viewPaddingOf(ctx).bottom;
      final height =
          (MediaQuery.sizeOf(ctx).height - inset - safeBottom) * 0.82;
      return Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: SafeArea(
          top: false,
          left: false,
          right: false,
          child: SizedBox(
            height: height,
            child: _AskQuestionForm(loadCourses: loader),
          ),
        ),
      );
    },
  );
}

class _AskQuestionForm extends StatefulWidget {
  const _AskQuestionForm({required this.loadCourses});

  final CourseLoader loadCourses;

  @override
  State<_AskQuestionForm> createState() => _AskQuestionFormState();
}

class _AskQuestionFormState extends State<_AskQuestionForm> {
  final TextEditingController _title = TextEditingController();

  List<QuoraCourse> _courses = <QuoraCourse>[];
  String? _selectedId;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final all = await widget.loadCourses();
      final askable = all.where((course) => course.canAsk).toList();
      if (!mounted) return;
      setState(() {
        _courses = askable;
        _selectedId = askable.isEmpty ? null : askable.first.id;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = errorText(error);
        _loading = false;
      });
    }
  }

  void _next() {
    final id = _selectedId;
    if (id == null) return;
    final course = _courses.where((course) => course.id == id).firstOrNull;
    if (course == null) return;
    Navigator.of(
      context,
    ).pop(AskQuestionSelection(course: course, summary: _title.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
          child: Row(
            children: [
              Icon(Icons.help_outline, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('选择提问课程', style: theme.textTheme.titleMedium),
                    Text('仅显示老师已开启问答的课程', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              IconButton(
                tooltip: '关闭',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: _buildCourses(theme)),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _title,
                maxLength: 50,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: '标题（选填）',
                  hintText: '例如：第 3 题第（2）问不会做',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _selectedId == null ? null : _next,
                    child: const Text('下一步'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCourses(ThemeData theme) {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(height: 12),
            Text('正在获取课程…'),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    if (_courses.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.school_outlined,
                size: 40,
                color: theme.colorScheme.outline,
              ),
              const SizedBox(height: 12),
              const Text('暂无可提问的课程', style: TextStyle(fontSize: 16)),
              const SizedBox(height: 4),
              Text(
                '需要老师开启问答后才能提问',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _courses.length,
      itemBuilder: (context, index) {
        final course = _courses[index];
        final selected = course.id == _selectedId;
        return ListTile(
          dense: true,
          selected: selected,
          selectedTileColor: theme.colorScheme.secondaryContainer,
          title: Text(
            course.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Icon(
            selected ? Icons.check_circle : Icons.circle_outlined,
            size: 20,
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant,
          ),
          onTap: () {
            FocusScope.of(context).unfocus();
            setState(() => _selectedId = course.id);
          },
        );
      },
    );
  }
}
