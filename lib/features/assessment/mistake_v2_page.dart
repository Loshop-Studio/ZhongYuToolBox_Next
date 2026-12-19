import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/responsive/breakpoints.dart';
import '../../core/storage/local_store.dart';
import '../../core/util/feature_access.dart';
import '../../data/api/mistake_v2_api.dart';
import '../../data/models/mistake_filter.dart';
import '../../data/models/mistake_v2.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/master_detail_stage.dart';
import 'mistake_collections_desktop_view.dart';
import 'mistake_create_page.dart';
import 'mistake_filter_sheet.dart';
import 'mistake_pages.dart';
import 'mistake_review_home.dart';
import 'mistake_v2_detail_view.dart';
import 'mistake_widgets.dart';

class MistakeBookEntryPage extends StatefulWidget {
  const MistakeBookEntryPage({super.key});

  @override
  State<MistakeBookEntryPage> createState() => _MistakeBookEntryPageState();
}

class _MistakeBookEntryPageState extends State<MistakeBookEntryPage> {
  String? _version;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await LocalStore.instance.init();
    final saved = LocalStore.instance.getString(
      LocalStore.keyMistakeBookVersion,
    );
    if (!mounted) return;
    if (saved == 'v1' || saved == 'v2') {
      setState(() => _version = saved);
      return;
    }
    final selected = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('选择错题本版本'),
        content: const Text('请选择要使用的错题本，之后可以在设置中切换。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'v1'),
            child: const Text('旧版错题本'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'v2'),
            child: const Text('新版错题本'),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    await LocalStore.instance.setString(
      LocalStore.keyMistakeBookVersion,
      selected,
    );
    setState(() => _version = selected);
  }

  @override
  Widget build(BuildContext context) {
    if (_version == null) {
      return const Scaffold(body: LoadingView(text: '正在准备错题本…'));
    }
    return _version == 'v2' ? const MistakeV2Page() : const MistakeBooksPage();
  }
}

class MistakeV2Page extends StatefulWidget {
  const MistakeV2Page({super.key});

  @override
  State<MistakeV2Page> createState() => _MistakeV2PageState();
}

class _MistakeV2PageState extends State<MistakeV2Page>
    with SingleTickerProviderStateMixin {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey<MistakeReviewHomeViewState> _homeKey =
      GlobalKey<MistakeReviewHomeViewState>();
  late final TabController _tabController;
  int _tabIndex = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  List<MistakeTopic> _topics = const [];
  List<MistakeItemV2> _items = const [];
  MistakeItemV2? _selectedItem;
  MistakeFilter _filter = MistakeFilter.empty;
  int _total = 0;
  bool get _hasMore => _items.length < _total;

  @override
  void dispose() {
    _tabController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(_onTabChanged);
    _scrollController.addListener(_onScroll);
    _load();
  }

  void _onTabChanged() {
    if (_tabController.index == _tabIndex) return;
    setState(() => _tabIndex = _tabController.index);
  }

  Future<({List<MistakeItemV2> items, int total})> _search({
    int skipCount = 0,
  }) {
    return MistakeV2Api.search(
      skipCount: skipCount,
      topicIds: _filter.topicIds.toList(),
      diff: _filter.diffList,
      attainedLevel: _filter.attainedList,
      errorReason: _filter.errorList,
      tagIdList: _filter.tagIds.toList(),
      haveNoTag: _filter.haveNoTag,
      timeType: _filter.timeType,
      startTime: _filter.startTime,
      endTime: _filter.endTime,
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final topics = await MistakeV2Api.getTopics();
      final result = await _search();
      if (!mounted) return;
      setState(() {
        _topics = topics;
        _items = result.items;
        _total = result.total;
        _loading = false;
        if (_selectedItem != null &&
            !result.items.any((row) => row.id == _selectedItem!.id)) {
          _selectedItem = null;
        }
      });
      _scheduleAutoLoad();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final result = await _search(skipCount: _items.length);
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...result.items];
        _total = result.items.isEmpty ? _items.length : result.total;
        _loadingMore = false;
      });
      _scheduleAutoLoad();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      showToast(context, e.toString());
    }
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 320) {
      _loadMore();
    }
  }

  void _scheduleAutoLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
  }

  Future<void> _openFilter() async {
    try {
      final tags = await MistakeV2Api.getMyTags();
      if (!mounted) return;
      final topics = _topics.isEmpty ? await MistakeV2Api.getTopics() : _topics;
      if (!mounted) return;
      final result = await showMistakeFilter(
        context,
        initial: _filter,
        topics: topics,
        tags: tags,
      );
      if (result == null) return;
      setState(() {
        _filter = result;
        _selectedItem = null;
      });
      await _load();
    } catch (e) {
      if (mounted) showToast(context, e.toString());
    }
  }

  Future<void> _createMistake() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    final id = await showCreateMistake(context);
    if (id == null || id <= 0 || !mounted) return;
    await _load();
    if (!mounted) return;
    await context.push('/mistake-v2/item/$id?custom=true');
    if (mounted) await _load();
  }

  void _showAllItemSheet(MistakeItemV2 item) {
    showMistakeItemSheet(
      context,
      item,
      onOpen: () {
        if (context.isDesktopLayout) {
          setState(() => _selectedItem = item);
        } else {
          _openMistake(context, item);
        }
      },
      onChanged: _load,
    );
  }

  void _showAllItemMenu(Offset position, MistakeItemV2 item) {
    showMistakeItemContextMenu(
      context,
      position,
      item,
      onOpen: () => setState(() => _selectedItem = item),
      onChanged: _load,
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = context.isDesktopLayout;
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('错题本'),
        actions: [
          if (_tabIndex == 0)
            IconButton(
              tooltip: '刷新',
              onPressed: () => _homeKey.currentState?.refresh(),
              icon: const Icon(Icons.refresh),
            ),
          if (_tabIndex == 1) ...[
            if (FeatureAccess.canSeeOwnerOnlyFeatures)
              IconButton(
                tooltip: '添加错题',
                onPressed: _createMistake,
                icon: const Icon(Icons.add),
              ),
            IconButton(
              tooltip: '筛选',
              onPressed: _openFilter,
              icon: Badge(
                isLabelVisible: _filter.isActive,
                child: const Icon(Icons.filter_list),
              ),
            ),
            IconButton(
              tooltip: '刷新',
              onPressed: _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          MistakeReviewHomeView(key: _homeKey),
          desktop
              ? _buildAllMistakesDesktop(context)
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 980),
                    child: _body(),
                  ),
                ),
          const _CollectionsTab(),
        ],
      ),
      bottomNavigationBar: _MistakePillNav(
        index: _tabIndex,
        onSelected: (index) => _tabController.animateTo(index),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const LoadingView(text: '正在加载新版错题…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    if (_items.isEmpty) {
      return const EmptyView(icon: Icons.task_alt, text: '暂无错题');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAllCountLine(),
        Expanded(child: _buildAllMistakesList(desktop: false)),
      ],
    );
  }

  /// 桌面端「所有错题」：左栏错题列表，右栏错题详情。
  Widget _buildAllMistakesDesktop(BuildContext context) {
    final selected = _selectedItem;
    return MasterDetailStage(
      sourcePane: Column(
        children: [
          if (!_loading && _error == null && _items.isNotEmpty)
            _buildAllCountLine(),
          Expanded(child: _buildAllMistakesList(desktop: true)),
        ],
      ),
      listPane: selected == null
          ? const _AllMistakesPlaceholder()
          : MistakePreviewPane(item: selected),
    );
  }

  Widget _buildAllCountLine() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          _filter.isActive ? '已筛选 · 共 $_total 道' : '全部科目 · 共 $_total 道',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildAllMistakesList({required bool desktop}) {
    if (_loading) return const LoadingView(text: '正在加载新版错题…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    if (_items.isEmpty) {
      return const EmptyView(icon: Icons.task_alt, text: '暂无错题');
    }
    return ListView.separated(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index >= _items.length) {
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
        final item = _items[index];
        return MistakeItemTile(
          item: item,
          selected: desktop && _selectedItem?.id == item.id,
          onTap: () {
            if (desktop) {
              if (_selectedItem?.id == item.id) return;
              setState(() => _selectedItem = item);
              return;
            }
            _openMistake(context, item);
          },
          onLongPress: () => _showAllItemSheet(item),
          onSecondaryTap: (position) => _showAllItemMenu(position, item),
        );
      },
    );
  }
}

/// 桌面端「所有错题」右栏还没有选中错题时的占位。
class _AllMistakesPlaceholder extends StatelessWidget {
  const _AllMistakesPlaceholder();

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
                Icons.task_alt,
                size: 44,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '从左侧选择一道错题',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '题目与解析会显示在这里',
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

void _openMistake(BuildContext context, MistakeItemV2 item) {
  final topicId = (item.raw['topicId'] as num?)?.toInt();
  final query = Uri(
    queryParameters: {
      'custom': item.isCustom.toString(),
      'stem': item.stemShoot,
      if (topicId != null) 'topic': '$topicId',
      if ((item.title ?? '').trim().isNotEmpty) 'title': item.title!.trim(),
    },
  ).query;
  context.push('/mistake-v2/item/${item.id}?$query');
}

class _CollectionsTab extends StatelessWidget {
  const _CollectionsTab();

  @override
  Widget build(BuildContext context) => context.isDesktopLayout
      ? const MistakeCollectionsDesktopView()
      : const _CollectionsMobile();
}

class _CollectionsMobile extends StatefulWidget {
  const _CollectionsMobile();

  @override
  State<_CollectionsMobile> createState() => _CollectionsMobileState();
}

class _CollectionsMobileState extends State<_CollectionsMobile> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _collections = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await MistakeV2Api.getCollections();
      if (!mounted) return;
      setState(() {
        _collections = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    final created = await createMistakeCollection(context);
    if (created && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '我的错题集',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: _create,
                icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                label: const Text('新建'),
              ),
            ],
          ),
        ),
        Expanded(
          child: MistakeCollectionList(
            collections: _collections,
            loading: _loading,
            error: _error,
            onRetry: _load,
            onRefresh: _load,
            onSelect: (collection) => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    MistakeCollectionItemsPage(collection: collection),
              ),
            ),
            onLongPress: (collection) => showCollectionActionsSheet(
              context,
              collection,
              onChanged: _load,
            ),
          ),
        ),
      ],
    );
  }
}

class MistakeCollectionItemsPage extends StatefulWidget {
  const MistakeCollectionItemsPage({
    super.key,
    required this.collection,
    this.itemsLoader,
    this.removeItemHandler,
  });

  final Map<String, dynamic> collection;

  /// 可选数据源 / 删除器（测试或复用）。
  final Future<({List<MistakeItemV2> items, int total})> Function(
    String collectionId,
  )?
  itemsLoader;
  final Future<void> Function(int collectionId, MistakeItemV2 item)?
  removeItemHandler;

  @override
  State<MistakeCollectionItemsPage> createState() =>
      _MistakeCollectionItemsPageState();
}

class _MistakeCollectionItemsPageState
    extends State<MistakeCollectionItemsPage> {
  bool _loading = true;
  String? _error;
  List<MistakeItemV2> _items = const [];
  int _total = 0;

  int get _collectionId => (widget.collection['id'] as num?)?.toInt() ?? 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result =
          await (widget.itemsLoader ?? MistakeV2Api.getCollectionItems)(
            '$_collectionId',
          );
      if (!mounted) return;
      setState(() {
        _items = result.items;
        _total = result.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<bool> _remove(MistakeItemV2 item) async {
    return removeMistakeFromCollection(
      context,
      collectionId: _collectionId,
      item: item,
      removeItem: widget.removeItemHandler,
    );
  }

  void _showSheet(MistakeItemV2 item) {
    showMistakeItemSheet(
      context,
      item,
      onOpen: () => _openMistake(context, item),
      onChanged: _load,
      onRemoveFromCollection: () => _remove(item),
    );
  }

  void _showMenu(Offset position, MistakeItemV2 item) {
    showMistakeItemContextMenu(
      context,
      position,
      item,
      onOpen: () => _openMistake(context, item),
      onChanged: _load,
      onRemoveFromCollection: () => _remove(item),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(
          (widget.collection['name'] ?? '错题集').toString(),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: _buildBody(context, scheme),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ColorScheme scheme) {
    if (_loading) return const LoadingView(text: '正在加载错题…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    if (_items.isEmpty) {
      return const EmptyView(icon: Icons.task_alt, text: '这个错题集是空的');
    }
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Text(
            '共 $_total 道错题',
            style: textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            itemCount: _items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = _items[index];
              return MistakeItemTile(
                item: item,
                onTap: () => _openMistake(context, item),
                onLongPress: () => _showSheet(item),
                onSecondaryTap: (position) => _showMenu(position, item),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 错题本底部的 M3E 胶囊导航：贴近底部、居中、选中项用色调胶囊。
/// 错题本底部的 M3E 胶囊导航：贴近底部，选中背景像 tab 一样横向滑动。
class _MistakePillNav extends StatefulWidget {
  const _MistakePillNav({required this.index, required this.onSelected});

  final int index;
  final ValueChanged<int> onSelected;

  @override
  State<_MistakePillNav> createState() => _MistakePillNavState();
}

class _MistakePillNavState extends State<_MistakePillNav>
    with SingleTickerProviderStateMixin {
  static const List<({IconData icon, IconData activeIcon, String label})>
  _items = [
    (icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: '首页'),
    (
      icon: Icons.fact_check_outlined,
      activeIcon: Icons.fact_check,
      label: '所有错题',
    ),
    (
      icon: Icons.folder_outlined,
      activeIcon: Icons.folder_rounded,
      label: '错题集',
    ),
  ];

  final List<GlobalKey> _itemKeys = List<GlobalKey>.generate(
    _items.length,
    (_) => GlobalKey(),
  );
  final GlobalKey _stackKey = GlobalKey();

  double _left = 0;
  double _top = 0;
  double _width = 0;
  double _height = 0;
  bool _measured = false;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );

  // 用带初始化器的 late final，热重载后即使 initState 不会重跑，
  // 首次访问时也能安全初始化，避免 LateInitializationError。
  late final Animation<double> _pulseScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1,
        end: 1.02,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 42,
    ),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1.02,
        end: 1,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 58,
    ),
  ]).animate(_pulse);

  @override
  void initState() {
    super.initState();
    _scheduleMeasure();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _MistakePillNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _pulse.forward(from: 0);
      _scheduleMeasure();
    }
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted) return;
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final item =
        _itemKeys[widget.index].currentContext?.findRenderObject()
            as RenderBox?;
    if (stack == null || item == null || !stack.hasSize || !item.hasSize) {
      return;
    }
    final offset = item.localToGlobal(Offset.zero, ancestor: stack);
    final left = offset.dx;
    final top = offset.dy;
    final width = item.size.width;
    final height = item.size.height;
    if (_measured &&
        (left - _left).abs() < 0.5 &&
        (top - _top).abs() < 0.5 &&
        (width - _width).abs() < 0.5 &&
        (height - _height).abs() < 0.5) {
      return;
    }
    setState(() {
      _left = left;
      _top = top;
      _width = width;
      _height = height;
      _measured = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 首次/窗口尺寸变化后重新量一次选中项的位置。
    _scheduleMeasure();

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          context.isDesktopLayout ? 16 : 8,
          4,
          8,
          10,
        ),
        child: Align(
          alignment: context.isDesktopLayout
              ? Alignment.centerLeft
              : Alignment.center,
          heightFactor: 1,
          child: Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Stack(
                key: _stackKey,
                children: [
                  if (_measured)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      left: _left,
                      top: _top,
                      width: _width,
                      height: _height,
                      child: ScaleTransition(
                        scale: _pulseScale,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _items.length; i++)
                        _PillNavItem(
                          key: _itemKeys[i],
                          icon: i == widget.index
                              ? _items[i].activeIcon
                              : _items[i].icon,
                          label: _items[i].label,
                          selected: i == widget.index,
                          onTap: () => widget.onSelected(i),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PillNavItem extends StatelessWidget {
  const _PillNavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final foreground = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.86, end: 1).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutBack,
                        ),
                      ),
                      child: child,
                    ),
                  ),
                  child: Icon(
                    icon,
                    key: ValueKey<IconData>(icon),
                    size: 19,
                    color: foreground,
                  ),
                ),
                const SizedBox(width: 5),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  style: (textTheme.labelMedium ?? const TextStyle()).copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                  ),
                  child: Text(label),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MistakeV2DetailPage extends StatefulWidget {
  const MistakeV2DetailPage({
    super.key,
    required this.itemId,
    required this.custom,
    this.fallbackStem = '',
    this.topicId,
    this.title,
  });

  final String itemId;
  final bool custom;
  final String fallbackStem;
  final int? topicId;
  final String? title;

  @override
  State<MistakeV2DetailPage> createState() => _MistakeV2DetailPageState();
}

class _MistakeV2DetailPageState extends State<MistakeV2DetailPage> {
  int _reload = 0;

  Future<void> _edit() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    final id = int.tryParse(widget.itemId) ?? 0;
    if (id <= 0) return;
    try {
      final detail = await MistakeV2Api.getDetail(
        widget.itemId,
        custom: widget.custom,
      );
      if (!mounted) return;
      if (detail == null) {
        showToast(context, '加载错题详情失败');
        return;
      }
      final updated = await showEditMistake(
        context,
        detail: detail,
        custom: widget.custom,
        itemId: id,
        topicId: widget.topicId,
        title: widget.title,
      );
      if (updated && mounted) setState(() => _reload++);
    } catch (e) {
      if (mounted) showToast(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('错题详情'),
        actions: [
          if (FeatureAccess.canSeeOwnerOnlyFeatures)
            IconButton(
              tooltip: '编辑错题',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _edit,
            ),
          IconButton(
            tooltip: '加入错题集',
            icon: const Icon(Icons.create_new_folder_outlined),
            onPressed: () => addMistakeItemToCollection(
              context,
              widget.itemId,
              custom: widget.custom,
            ),
          ),
        ],
      ),
      body: MistakeV2DetailView(
        key: ValueKey<String>('${widget.itemId}-$_reload'),
        itemId: widget.itemId,
        custom: widget.custom,
        fallbackStem: widget.fallbackStem,
      ),
    );
  }
}
