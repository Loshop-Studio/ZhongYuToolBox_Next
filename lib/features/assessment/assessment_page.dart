import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/responsive/breakpoints.dart';
import '../../data/api/exam_api.dart';
import '../../data/models/exam.dart';
import '../../data/models/exam_filter.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/master_detail_stage.dart';
import '../../shared/widgets/plugin_actions.dart';
import 'exam_detail_page.dart';
import 'exam_filter_sheet.dart';
import 'exam_pending_store.dart';
import 'exam_question_view.dart';

/// 测评 tab：新测评列表（已完成作业 / 待处理作业 / 全部作业）。
///
/// 桌面端与学习页一致：左栏任务列表（顶部 tab 切换），右栏测评详情；
/// 分界线可拖动，任务选中态高亮。移动端保持整页跳转。
class AssessmentPage extends StatefulWidget {
  const AssessmentPage({super.key, this.tasksLoader, this.detailBuilder});

  /// 可选：替换任务数据源 / 右侧详情（测试、预览用）。
  /// `fetched` 是服务端本页原始条数（未剔除作废项），用于判断还有没有下一页。
  final Future<({List<ExamTask> items, int total, int fetched})> Function(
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
    (label: '收藏', type: 3),
  ];

  final ScrollController _controller = ScrollController();
  late final TabController _tabController;
  final List<ExamTask> _tasks = <ExamTask>[];
  ExamTask? _selectedTask;

  /// 三栏模式下当前打开的小题；0 表示还停在「题目列表」。
  int _selectedQuestionId = 0;
  String _selectedQuestionTitle = '';

  /// 本地刚操作过的「求过讲解 / 已作答」题目，先叠加到列表标记上。
  final Set<int> _helpOverrides = <int>{};
  final Set<int> _answeredOverrides = <int>{};
  final Set<int> _revisedOverrides = <int>{};

  /// 列表筛选条件；科目选项从已加载的任务里收集（topicId → topicName）。
  ExamFilter _filter = const ExamFilter();
  final Map<int, String> _topics = <int, String>{};

  /// 科目 / 年级字典（`User/GetMyTopics`、`Grade/GetAllInCurrentStageAsync`）
  List<({int id, String name})> _topicOptions = const [];
  List<({int id, String name})> _gradeOptions = const [];

  /// 内联搜索框：点搜索按钮展开，再点收起。
  bool _searching = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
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
    _loadDictionaries();
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _controller.removeListener(_onScroll);
    _controller.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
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
      _selectedQuestionId = 0;
      _selectedQuestionTitle = '';
      _helpOverrides.clear();
      _answeredOverrides.clear();
      _revisedOverrides.clear();
    });
    _reload();
  }

  void _onScroll() {
    if (_controller.position.pixels >=
        _controller.position.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  Future<({List<ExamTask> items, int total, int fetched})> _fetchTasks(
    int page,
  ) {
    final loader = widget.tasksLoader;
    if (loader != null) return loader(page, _listType);
    return ExamApi.getTasks(page, taskListType: _listType, filter: _filter);
  }

  Widget _buildFilterButton() {
    return IconButton(
      tooltip: '筛选',
      onPressed: _openFilter,
      icon: Badge(
        isLabelVisible: _filter.activeCount > 0,
        label: Text('${_filter.activeCount}'),
        child: const Icon(Icons.filter_list),
      ),
    );
  }

  Widget _buildSearchButton() {
    return IconButton(
      tooltip: _searching ? '收起搜索' : '搜索',
      onPressed: _toggleSearch,
      icon: Icon(_searching ? Icons.close : Icons.search),
    );
  }

  /// 搜索按钮：点一下展开输入框，再点一下收起并清掉关键词。
  void _toggleSearch() {
    if (_searching) {
      setState(() => _searching = false);
      _searchFocus.unfocus();
      _searchController.clear();
      _applyKeyword('');
      return;
    }
    setState(() => _searching = true);
    _searchController.text = _filter.keyword ?? '';
    _searchController.selection = TextSelection.collapsed(
      offset: _searchController.text.length,
    );
    _searchFocus.requestFocus();
  }

  /// 关键词落到 `_filter` 并回第 1 页重拉，其余筛选条件保留。
  void _applyKeyword(String value) {
    final keyword = value.trim();
    if (keyword == (_filter.keyword ?? '')) return;
    setState(() {
      _filter = ExamFilter(
        topicIds: _filter.topicIds,
        gradeId: _filter.gradeId,
        examTaskType: _filter.examTaskType,
        submitAllow: _filter.submitAllow,
        startTime: _filter.startTime,
        endTime: _filter.endTime,
        keyword: keyword.isEmpty ? null : keyword,
      );
      _tasks.clear();
      _selectedTask = null;
      _selectedQuestionId = 0;
      _selectedQuestionTitle = '';
      _helpOverrides.clear();
      _answeredOverrides.clear();
      _revisedOverrides.clear();
    });
    _reload();
  }

  Widget _buildSearchField() {
    final scheme = Theme.of(context).colorScheme;
    return TextField(
      controller: _searchController,
      focusNode: _searchFocus,
      autofocus: true,
      textInputAction: TextInputAction.search,
      style: Theme.of(context).textTheme.bodyMedium,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        hintText: '搜索测评名称',
        hintStyle: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        prefixIcon: Icon(
          Icons.search,
          size: 18,
          color: scheme.onSurfaceVariant,
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 36),
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide.none,
        ),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: '清除',
                onPressed: () {
                  _searchController.clear();
                  _applyKeyword('');
                  setState(() {});
                },
                icon: const Icon(Icons.cancel, size: 16),
              ),
      ),
      onChanged: (_) => setState(() {}),
      onSubmitted: _applyKeyword,
    );
  }

  /// 搜索行：单独占一行，展开/收起有高度动画，不挤占上面的 Tab。
  Widget _buildSearchRow() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !_searching
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
              child: _buildSearchField(),
            ),
    );
  }

  /// 记住列表里出现过的科目，作为筛选面板的选项（接口没有单独的科目字典）。
  void _rememberTopics(Iterable<ExamTask> items) {
    for (final task in items) {
      final id = (task.raw['topicId'] as num?)?.toInt() ?? 0;
      final name = (task.raw['topicName'] ?? '').toString();
      if (id > 0 && name.isNotEmpty) _topics[id] = name;
    }
  }

  /// 拉科目 / 年级字典；失败就退回从任务里收集的科目，不影响列表。
  Future<void> _loadDictionaries() async {
    try {
      final topics = await ExamApi.getTopics();
      final grades = await ExamApi.getGrades();
      if (!mounted) return;
      setState(() {
        _topicOptions = topics;
        _gradeOptions = grades;
      });
    } catch (_) {
      // 字典是增强项，失败不提示
    }
  }

  /// 收藏 / 取消收藏；收藏夹列表里取消后要重拉掉这一条。
  Future<void> _toggleCollect(ExamTask task) async {
    final next = !task.isCollect;
    setState(() => task.raw['isCollect'] = next);
    try {
      await ExamApi.setCollect(examTaskId: task.id, isCollect: next);
      if (!mounted) return;
      if (_listType == 3) _reload();
    } catch (e) {
      if (!mounted) return;
      setState(() => task.raw['isCollect'] = !next);
      showToast(context, errorText(e));
    }
  }

  Future<void> _openFilter() async {
    final fallbackTopics =
        _topics.entries.map((e) => (id: e.key, name: e.value)).toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final result = await showExamFilterSheet(
      context,
      current: _filter,
      topics: _topicOptions.isNotEmpty ? _topicOptions : fallbackTopics,
      grades: _gradeOptions,
    );
    if (result == null || !mounted) return;
    setState(() {
      // 关键词不在筛选面板里，套用时保留
      _filter = ExamFilter(
        topicIds: result.topicIds,
        gradeId: result.gradeId,
        examTaskType: result.examTaskType,
        submitAllow: result.submitAllow,
        startTime: result.startTime,
        endTime: result.endTime,
        keyword: _filter.keyword,
      );
      _tasks.clear();
      _selectedTask = null;
      _selectedQuestionId = 0;
      _selectedQuestionTitle = '';
      _helpOverrides.clear();
      _answeredOverrides.clear();
      _revisedOverrides.clear();
    });
    _reload();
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
      _rememberTopics(result.items);
      // 注入的数据源可能没过滤作废项，这里再兜一层：examState=2 一律不显示。
      final visible = result.items.where((task) => !task.isQuashed).toList();
      // 待处理列表与底部「测评」tab 角标同源，顺手回填，省一次请求。
      if (_listType == 1) {
        ExamPendingStore.instance.applyCount(
          result.total > 0 ? result.total : visible.length,
        );
      }
      setState(() {
        _tasks
          ..clear()
          ..addAll(visible);
        _total = result.total;
        _page = 1;
        _hasMore = _computeHasMore(returned: result.fetched);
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
      _rememberTopics(result.items);
      final known = _tasks.map(_taskKey).toSet();
      final fresh = <ExamTask>[];
      var repeated = false;
      for (final task in result.items) {
        if (task.isQuashed) continue;
        if (!known.add(_taskKey(task))) {
          repeated = true;
          continue;
        }
        fresh.add(task);
      }
      setState(() {
        if (fresh.isEmpty) {
          if (repeated) {
            // 后端不支持翻页时会重复返回同一页，这里收尾
            _hasMore = false;
          } else {
            // 整页都是作废项：跳过这一页继续往下翻
            _page += 1;
            _hasMore = _computeHasMore(returned: result.fetched);
          }
        } else {
          _page += 1;
          _tasks.addAll(fresh);
          if (result.total > _total) _total = result.total;
          _hasMore = _computeHasMore(returned: result.fetched);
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
          if (!desktop) ...[_buildSearchButton(), _buildFilterButton()],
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
            _buildSearchRow(),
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
                  tooltip: _searching ? '收起搜索' : '搜索',
                  visualDensity: VisualDensity.compact,
                  onPressed: _toggleSearch,
                  icon: Icon(_searching ? Icons.close : Icons.search),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHigh,
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: '筛选',
                  visualDensity: VisualDensity.compact,
                  onPressed: _openFilter,
                  icon: Badge(
                    isLabelVisible: _filter.activeCount > 0,
                    label: Text('${_filter.activeCount}'),
                    child: const Icon(Icons.filter_list),
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHigh,
                  ),
                ),
                const SizedBox(width: 6),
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
          _buildSearchRow(),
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
                    selectedQuestionId: _selectedQuestionId,
                    onSelectQuestion: (questionId, title) => setState(() {
                      _selectedQuestionId = questionId;
                      _selectedQuestionTitle = title;
                    }),
                    onBack: _selectedQuestionId > 0 ? _closeQuestion : null,
                    onSubmitted: _reload,
                    extraHelpIds: _helpOverrides,
                    extraAnsweredIds: _answeredOverrides,
                    extraRevisedIds: _revisedOverrides,
                  ),
            ),
      detailPane: selected == null || _selectedQuestionId == 0
          ? null
          : ExamQuestionPane(
              taskId: selected.id,
              examId: selected.examId,
              questionId: _selectedQuestionId,
              title: _selectedQuestionTitle,
              taskState: selected.taskState,
              onClose: _closeQuestion,
              onAnswered: (id) => setState(() {
                _answeredOverrides.add(id);
                final state = selected.taskState;
                if (state >= TaskState.toCorrect &&
                    state <= TaskState.revising) {
                  _revisedOverrides.add(id);
                }
              }),
              onHelpChanged: (id, value) => setState(() {
                if (value) {
                  _helpOverrides.add(id);
                } else {
                  _helpOverrides.remove(id);
                }
              }),
            ),
    );
  }

  void _closeQuestion() {
    if (_selectedQuestionId == 0) return;
    setState(() {
      _selectedQuestionId = 0;
      _selectedQuestionTitle = '';
      _helpOverrides.clear();
      _answeredOverrides.clear();
      _revisedOverrides.clear();
    });
  }

  Widget _buildCountLine() {
    final keyword = _filter.keyword?.trim() ?? '';
    final prefix = keyword.isEmpty ? '' : '“$keyword” · ';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          '$prefix${_total > _tasks.length ? '共 $_total 项，已加载 ${_tasks.length} 项' : '已加载 ${_tasks.length} 项'}',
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
              onToggleCollect: () => _toggleCollect(task),
              onTap: () {
                if (desktop) {
                  if (_selectedTask?.id == task.id) return;
                  setState(() {
                    _selectedTask = task;
                    _selectedQuestionId = 0;
                    _selectedQuestionTitle = '';
                  });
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
    required this.onToggleCollect,
    this.selected = false,
  });

  final ExamTask task;
  final VoidCallback onTap;
  final VoidCallback onToggleCollect;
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

    // 待订正角标：examState 已结束时有效状态是 6，不会再提示订正。
    final needsRevise = task.effectiveTaskState == TaskState.toCorrect;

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
              if (needsRevise) ...[
                const SizedBox(width: 8),
                Text(
                  '待订正',
                  style: textTheme.labelSmall?.copyWith(color: secondary),
                ),
              ],
              const SizedBox(width: 4),
              // 收藏星标：点一下切换（SetExamTaskCollectAsync）
              InkResponse(
                radius: 16,
                onTap: onToggleCollect,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    task.isCollect ? Icons.star : Icons.star_border,
                    size: 18,
                    color: task.isCollect ? scheme.tertiary : secondary,
                  ),
                ),
              ),
              const SizedBox(width: 2),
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
