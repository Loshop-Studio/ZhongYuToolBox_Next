import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/responsive/breakpoints.dart';
import '../../core/storage/local_store.dart';
import '../../data/api/mistake_v2_api.dart';
import '../../data/models/mistake_v2.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/master_detail_stage.dart';
import 'mistake_collections_desktop_view.dart';
import 'mistake_pages.dart';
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
    if (_version == null)
      return const Scaffold(body: LoadingView(text: '正在准备错题本…'));
    return _version == 'v2' ? const MistakeV2Page() : const MistakeBooksPage();
  }
}

class MistakeV2Page extends StatefulWidget {
  const MistakeV2Page({super.key});

  @override
  State<MistakeV2Page> createState() => _MistakeV2PageState();
}

class _MistakeV2PageState extends State<MistakeV2Page> {
  final ScrollController _scrollController = ScrollController();
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  List<MistakeTopic> _topics = const [];
  List<MistakeItemV2> _items = const [];
  MistakeItemV2? _selectedItem;
  Set<int> _selectedTopics = <int>{};
  int _total = 0;
  bool get _hasMore => _items.length < _total;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final topics = await MistakeV2Api.getTopics();
      final result = await MistakeV2Api.search(
        topicIds: _selectedTopics.toList(),
      );
      if (!mounted) return;
      setState(() {
        _topics = topics;
        _items = result.items;
        _total = result.total;
        _loading = false;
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
      final result = await MistakeV2Api.search(
        topicIds: _selectedTopics.toList(),
        skipCount: _items.length,
      );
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

  Future<void> _filter() async {
    final result = await showModalBottomSheet<Set<int>>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (context) =>
          _TopicFilterSheet(topics: _topics, selected: _selectedTopics),
    );
    if (result == null) return;
    setState(() {
      _selectedTopics = result;
      _selectedItem = null;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final desktop = context.isDesktopLayout;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: const Text('错题本'),
          bottom: const TabBar(
            tabs: [
              Tab(text: '首页'),
              Tab(text: '所有错题'),
              Tab(text: '错题集'),
            ],
          ),
          actions: [
            IconButton(
              tooltip: '筛选科目',
              onPressed: _topics.isEmpty ? null : _filter,
              icon: const Icon(Icons.filter_list),
            ),
            IconButton(
              tooltip: '刷新',
              onPressed: _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: TabBarView(
          children: [
            const _ReviewHomeTab(),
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
          _selectedTopics.isEmpty
              ? '全部科目 · 共 $_total 道'
              : '已筛选 ${_selectedTopics.length} 个科目 · 共 $_total 道',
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
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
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

class _TopicFilterSheet extends StatefulWidget {
  const _TopicFilterSheet({required this.topics, required this.selected});
  final List<MistakeTopic> topics;
  final Set<int> selected;
  @override
  State<_TopicFilterSheet> createState() => _TopicFilterSheetState();
}

void _openMistake(BuildContext context, MistakeItemV2 item) {
  final query = Uri(
    queryParameters: {
      'custom': item.isCustom.toString(),
      'stem': item.stemShoot,
    },
  ).query;
  context.push('/mistake-v2/item/${item.id}?$query');
}

class _ReviewHomeTab extends StatefulWidget {
  const _ReviewHomeTab();
  @override
  State<_ReviewHomeTab> createState() => _ReviewHomeTabState();
}

class _ReviewHomeTabState extends State<_ReviewHomeTab> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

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
      final data = await MistakeV2Api.getReviewHome();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _error = e.toString();
          _loading = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingView(text: '正在加载复习概览…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    final data = _data ?? const <String, dynamic>{};
    final performance = data['performance'] is Map
        ? Map<String, dynamic>.from(data['performance'])
        : const <String, dynamic>{};
    final modes = [
      ('推荐练习', data['recommend']),
      ('待加强', data['needStrengthen']),
      ('巩固中', data['consolidating']),
      ('已掌握', data['mastered']),
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        children: [
          Text('复习概览', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text((performance['summaryText'] ?? '暂无复习概览').toString()),
          const SizedBox(height: 16),
          for (final entry in modes) ...[
            _ReviewModeCard(name: entry.$1, data: entry.$2),
            const Divider(height: 1),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _Metric(label: '新增错题', value: performance['newMistakeCount']),
                _Metric(
                  label: '练习题数',
                  value: performance['practiceQuestionCount'],
                ),
                _Metric(label: '复习天数', value: performance['practiceDayCount']),
                _Metric(
                  label: '连续复习',
                  value: performance['continuousReviewDays'],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewModeCard extends StatelessWidget {
  const _ReviewModeCard({required this.name, required this.data});
  final String name;
  final dynamic data;
  @override
  Widget build(BuildContext context) {
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.school_outlined),
      title: Text(name),
      subtitle: Text((map['description'] ?? '').toString()),
      trailing: Text('${map['count'] ?? 0} 题'),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final dynamic value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('${value ?? 0}', style: Theme.of(context).textTheme.titleLarge),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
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

  Future<void> _remove(MistakeItemV2 item) async {
    final removed = await removeMistakeFromCollection(
      context,
      collectionId: _collectionId,
      item: item,
      removeItem: widget.removeItemHandler,
    );
    if (removed && mounted) await _load();
  }

  void _showSheet(MistakeItemV2 item) {
    showMistakeItemSheet(
      context,
      item,
      onOpen: () => _openMistake(context, item),
      onRemove: () => _remove(item),
    );
  }

  void _showMenu(Offset position, MistakeItemV2 item) {
    showMistakeItemContextMenu(
      context,
      position,
      onOpen: () => _openMistake(context, item),
      onRemove: () => _remove(item),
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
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

class _TopicFilterSheetState extends State<_TopicFilterSheet> {
  late Set<int> _selected = {...widget.selected};
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '筛选科目',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: () => setState(_selected.clear),
                child: const Text('清空'),
              ),
            ],
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final topic in widget.topics)
                    FilterChip(
                      label: Text('${topic.name} ${topic.count}'),
                      selected: _selected.contains(topic.id),
                      onSelected: (value) => setState(
                        () => value
                            ? _selected.add(topic.id)
                            : _selected.remove(topic.id),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context, _selected),
              child: const Text('应用筛选'),
            ),
          ),
        ],
      ),
    ),
  );
}

class MistakeV2DetailPage extends StatelessWidget {
  const MistakeV2DetailPage({
    super.key,
    required this.itemId,
    required this.custom,
    this.fallbackStem = '',
  });

  final String itemId;
  final bool custom;
  final String fallbackStem;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('错题详情'),
        actions: [
          IconButton(
            tooltip: '加入错题集',
            icon: const Icon(Icons.create_new_folder_outlined),
            onPressed: () => addMistakeItemToCollection(context, itemId),
          ),
        ],
      ),
      body: MistakeV2DetailView(
        itemId: itemId,
        custom: custom,
        fallbackStem: fallbackStem,
      ),
    );
  }
}
