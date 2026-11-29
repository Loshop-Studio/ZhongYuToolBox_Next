import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/responsive/breakpoints.dart';
import '../../data/api/exam_api.dart';
import '../../data/models/exam.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/master_detail_stage.dart';
import '../../shared/widgets/plugin_actions.dart';
import 'exam_detail_page.dart';
import 'exam_pending_store.dart';

/// 测评 tab：新测评列表（已完成作业 / 待处理作业 / 全部作业）。
///
/// 桌面端与学习页一致：左栏任务列表（顶部 tab 切换），右栏测评详情；
/// 分界线可拖动，任务选中态高亮。移动端保持整页跳转。
class AssessmentPage extends StatefulWidget {
  const AssessmentPage({super.key, this.tasksLoader, this.detailBuilder});

  /// 可选：替换任务数据源 / 右侧详情（测试、预览用）。
  final Future<({List<ExamTask> items, int total})> Function(
    int page,
    int listType,
  )?
  tasksLoader;
  final Widget Function(ExamTask task)? detailBuilder;

  @override
  State<AssessmentPage> createState() => _AssessmentPageState();
}

class _AssessmentPageState extends State<AssessmentPage>
    with SingleTickerProviderStateMixin {
  static const List<({String label, int type})> _tabs = [
    (label: '已完成作业', type: 4),
    (label: '待处理作业', type: 1),
    (label: '全部作业', type: 2),
  ];

  final ScrollController _controller = ScrollController();
  late final TabController _tabController;
  final List<ExamTask> _tasks = <ExamTask>[];
  ExamTask? _selectedTask;
  int _listType = 4;
  int _page = 1;
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    final initial = _tabs.indexWhere((tab) => tab.type == _listType);
    _tabController.index = initial < 0 ? 0 : initial;
    _tabController.addListener(_onTabChanged);
    _controller.addListener(_onScroll);
    _reload();
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    final type = _tabs[_tabController.index].type;
    if (type == _listType) return;
    setState(() {
      _listType = type;
      _tasks.clear();
      _selectedTask = null;
    });
    _reload();
  }

  void _onScroll() {
    if (_controller.position.pixels >=
        _controller.position.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  Future<({List<ExamTask> items, int total})> _fetchTasks(int page) {
    final loader = widget.tasksLoader;
    if (loader != null) return loader(page, _listType);
    return ExamApi.getTasks(page, taskListType: _listType);
  }

  /// 列表底部：加载中 / 加载更多 / 已全部加载
  Widget _buildFooter() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: TextButton(onPressed: _loadMore, child: const Text('加载更多')),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Text(
          '已全部加载（${_tasks.length} 项）',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }

  /// 后端对「已完成作业」的 totalCount 只按单页返回（恒为 20），
  /// 因此不能拿 totalCount 判断到底，改为「本页是否满页」，
  /// 由 [_loadMore] 的去重逻辑在拿到重复/空页时收尾。
  bool _computeHasMore({required int returned}) {
    return returned >= ExamApi.pageSize;
  }

  String _taskKey(ExamTask task) {
    return task.id > 0
        ? 'id:${task.id}'
        : 'name:${task.name}|${task.createTime}';
  }

  Future<void> _reload() async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _fetchTasks(1);
      if (!mounted || seq != _requestSeq) return;
      // 待处理列表与底部「测评」tab 角标同源，顺手回填，省一次请求。
      if (_listType == 1) {
        ExamPendingStore.instance.applyCount(
          result.total > 0 ? result.total : result.items.length,
        );
      }
      setState(() {
        _tasks
          ..clear()
          ..addAll(result.items);
        _total = result.total;
        _page = 1;
        _hasMore = _computeHasMore(returned: result.items.length);
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _fillViewport(seq));
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final seq = _requestSeq;
    setState(() => _loadingMore = true);
    try {
      final result = await _fetchTasks(_page + 1);
      if (!mounted || seq != _requestSeq) return;
      final known = _tasks.map(_taskKey).toSet();
      final fresh = <ExamTask>[];
      for (final task in result.items) {
        if (known.add(_taskKey(task))) fresh.add(task);
      }
      setState(() {
        if (fresh.isEmpty) {
          // 后端不支持翻页时会重复返回同一页，这里收尾
          _hasMore = false;
        } else {
          _page += 1;
          _tasks.addAll(fresh);
          if (result.total > _total) _total = result.total;
          _hasMore = _computeHasMore(returned: result.items.length);
        }
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _loadingMore = false);
    }
  }

  /// 首屏未填满时自动续拉（复刻 old fillViewport）
  Future<void> _fillViewport(int seq) async {
    for (var guard = 0; guard < 20; guard++) {
      if (!mounted || seq != _requestSeq || !_hasMore || _loadingMore) return;
      if (!_controller.hasClients) return;
      final position = _controller.position;
      if (position.maxScrollExtent > position.viewportDimension + 160) return;
      await _loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final desktop = context.isDesktopLayout;
    return Scaffold(
      appBar: AppBar(
        title: const Text('测评'),
        actions: [
          MergedPluginActionButton(
            posId: PluginPositions.exerciseHome,
            pageContext: {
              'posId': PluginPositions.exerciseHome,
              'listType': _listType,
              'tabIndex': _tabController.index,
              'tabName': _tabs[_tabController.index].label,
            },
            nativeLabel: '错题本',
            nativeIcon: Icons.menu_book_outlined,
            onNative: () => context.push('/mistake'),
          ),
          const SizedBox(width: 8),
        ],
        bottom: desktop ? null : _buildTabBar(),
      ),
      body: desktop ? _buildDesktop(context) : _buildMobile(context),
    );
  }

  TabBar _buildTabBar({bool scrollable = false}) {
    final textTheme = Theme.of(context).textTheme;
    return TabBar(
      controller: _tabController,
      isScrollable: scrollable,
      tabAlignment: scrollable ? TabAlignment.start : TabAlignment.fill,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.label,
      labelStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      unselectedLabelStyle: textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w500,
      ),
      tabs: [for (final tab in _tabs) Tab(text: tab.label)],
    );
  }

  Widget _buildMobile(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          children: [
            if (!_loading && _error == null && _tasks.isNotEmpty)
              _buildCountLine(),
            Expanded(child: _buildTaskList(desktop: false)),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktop(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _selectedTask;
    return MasterDetailStage(
      sourcePane: Column(
        children: [
          SizedBox(
            height: 56,
            child: Row(
              children: [
                Expanded(child: _buildTabBar(scrollable: true)),
                IconButton.filledTonal(
                  tooltip: '刷新',
                  visualDensity: VisualDensity.compact,
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHigh,
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ),
          ),
          if (!_loading && _error == null && _tasks.isNotEmpty)
            _buildCountLine(),
          Expanded(child: _buildTaskList(desktop: true)),
        ],
      ),
      listPane: selected == null
          ? const _AssessmentPlaceholder()
          : KeyedSubtree(
              key: ValueKey<String>('exam-${selected.id}'),
              child:
                  widget.detailBuilder?.call(selected) ??
                  ExamDetailPage(
                    taskId: selected.id,
                    name: selected.name,
                    embedded: true,
                  ),
            ),
    );
  }

  Widget _buildCountLine() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          _total > _tasks.length
              ? '共 $_total 项，已加载 ${_tasks.length} 项'
              : '已加载 ${_tasks.length} 项',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildTaskList({required bool desktop}) {
    if (_loading) return const LoadingView(text: '正在加载测评…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _reload);
    if (_tasks.isEmpty) {
      return const EmptyView(icon: Icons.assignment_outlined, text: '暂无测评任务');
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView.builder(
        controller: _controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        itemCount: _tasks.length + 1,
        itemBuilder: (context, index) {
          if (index >= _tasks.length) return _buildFooter();
          final task = _tasks[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _AssessmentTaskTile(
              task: task,
              selected: desktop && _selectedTask?.id == task.id,
              onTap: () {
                if (desktop) {
                  if (_selectedTask?.id == task.id) return;
                  setState(() => _selectedTask = task);
                  return;
                }
                context.push(
                  '/exam/${task.id}?name=${Uri.encodeComponent(task.name)}',
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// 测评任务卡片：M3E 圆角色调容器 + 图标胶囊。
class _AssessmentTaskTile extends StatelessWidget {
  const _AssessmentTaskTile({
    required this.task,
    required this.onTap,
    this.selected = false,
  });

  final ExamTask task;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final foreground = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurface;
    final secondary = selected
        ? scheme.onSecondaryContainer.withValues(alpha: 0.72)
        : scheme.onSurfaceVariant;
    final meta = [
      if (task.subject.isNotEmpty) task.subject,
      if (task.createTime.isNotEmpty) task.createTime,
    ].join(' · ');

    return Material(
      color: selected ? scheme.secondaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.onSecondaryContainer.withValues(alpha: 0.1)
                      : scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.assignment_outlined,
                  size: 20,
                  color: selected
                      ? scheme.onSecondaryContainer
                      : scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        color: foreground,
                      ),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(color: secondary),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right, size: 18, color: secondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// 右栏还没有选中测评时的占位。
class _AssessmentPlaceholder extends StatelessWidget {
  const _AssessmentPlaceholder();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.72),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.assignment_outlined,
                size: 44,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '从左侧选择一个测评',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '题目、概览和分析会显示在这里',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
