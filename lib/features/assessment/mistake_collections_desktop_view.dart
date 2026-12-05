import 'package:flutter/material.dart';

import '../../data/api/mistake_v2_api.dart';
import '../../data/models/mistake_v2.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/master_detail_stage.dart';
import 'mistake_widgets.dart';

/// 桌面端错题集：错题集 → 错题列表 → 错题详情。
///
/// 与学习页 / 优客畅学共用 [MasterDetailStage]；错题条目不显示删除按钮，
/// 右键在指针处弹菜单，移动端长按走底部抽屉。
class MistakeCollectionsDesktopView extends StatefulWidget {
  const MistakeCollectionsDesktopView({
    super.key,
    this.collectionsLoader,
    this.itemsLoader,
    this.detailBuilder,
    this.removeItem,
  });

  /// 可选数据源 / 删除器 / 详情构建器（测试或复用）。
  final Future<List<Map<String, dynamic>>> Function()? collectionsLoader;
  final Future<({List<MistakeItemV2> items, int total})> Function(
    String collectionId,
  )?
  itemsLoader;
  final Widget Function(MistakeItemV2 item)? detailBuilder;
  final Future<void> Function(int collectionId, MistakeItemV2 item)? removeItem;

  @override
  State<MistakeCollectionsDesktopView> createState() =>
      _MistakeCollectionsDesktopViewState();
}

class _MistakeCollectionsDesktopViewState
    extends State<MistakeCollectionsDesktopView> {
  List<Map<String, dynamic>> _collections = <Map<String, dynamic>>[];
  bool _collectionsLoading = true;
  String? _collectionsError;

  Map<String, dynamic>? _collection;
  List<MistakeItemV2> _items = <MistakeItemV2>[];
  int _total = 0;
  bool _itemsLoading = false;
  String? _itemsError;

  MistakeItemV2? _item;

  int _collectionsRequestId = 0;
  int _itemsRequestId = 0;

  @override
  void initState() {
    super.initState();
    _loadCollections();
  }

  int? _collectionId(Map<String, dynamic>? collection) =>
      (collection?['id'] as num?)?.toInt();

  Future<void> _loadCollections() async {
    final requestId = ++_collectionsRequestId;
    setState(() {
      _collectionsLoading = true;
      _collectionsError = null;
    });
    try {
      final rows =
          await (widget.collectionsLoader ?? MistakeV2Api.getCollections)();
      if (!mounted || requestId != _collectionsRequestId) return;
      setState(() {
        _collections = rows;
        _collectionsLoading = false;
        // 重命名后刷新选中错题集的名字。
        if (_collection != null) {
          final id = _collectionId(_collection);
          for (final row in rows) {
            if (_collectionId(row) == id) {
              _collection = row;
              break;
            }
          }
        }
        // 选中的错题集被删掉了就回到一级。
        if (_collection != null &&
            !rows.any(
              (row) => _collectionId(row) == _collectionId(_collection),
            )) {
          _collection = null;
          _item = null;
          _items = <MistakeItemV2>[];
          _total = 0;
        }
      });
    } catch (e) {
      if (!mounted || requestId != _collectionsRequestId) return;
      setState(() {
        _collectionsError = e.toString();
        _collectionsLoading = false;
      });
    }
  }

  void _selectCollection(Map<String, dynamic> collection) {
    if (_collectionId(collection) == _collectionId(_collection)) return;
    setState(() {
      _collection = collection;
      _items = <MistakeItemV2>[];
      _total = 0;
      _item = null;
      _itemsError = null;
      _itemsLoading = true;
    });
    _loadItems(collection);
  }

  Future<void> _loadItems(Map<String, dynamic> collection) async {
    final id = _collectionId(collection);
    if (id == null) return;
    final requestId = ++_itemsRequestId;
    try {
      final result =
          await (widget.itemsLoader ?? MistakeV2Api.getCollectionItems)('$id');
      if (!mounted || requestId != _itemsRequestId) return;
      setState(() {
        _items = result.items;
        _total = result.total;
        _itemsLoading = false;
      });
    } catch (e) {
      if (!mounted || requestId != _itemsRequestId) return;
      setState(() {
        _itemsError = e.toString();
        _itemsLoading = false;
      });
    }
  }

  Future<void> _createCollection() async {
    final created = await createMistakeCollection(context);
    if (created && mounted) await _loadCollections();
  }

  Future<bool> _removeItem(MistakeItemV2 item) async {
    final collection = _collection;
    final id = _collectionId(collection);
    if (collection == null || id == null) return false;
    return removeMistakeFromCollection(
      context,
      collectionId: id,
      item: item,
      removeItem: widget.removeItem,
    );
  }

  Future<void> _reloadAfterChange() async {
    final collection = _collection;
    if (collection != null) await _loadItems(collection);
    if (!mounted) return;
    final current = _item;
    if (current != null && !_items.any((row) => row.id == current.id)) {
      setState(() => _item = null);
    }
  }

  void _openItem(MistakeItemV2 item) {
    if (_item?.id == item.id) return;
    setState(() => _item = item);
  }

  void _closeItem() {
    if (_item == null) return;
    setState(() => _item = null);
  }

  void _showItemSheet(MistakeItemV2 item) {
    showMistakeItemSheet(
      context,
      item,
      onOpen: () => _openItem(item),
      onChanged: _reloadAfterChange,
      onRemoveFromCollection: () => _removeItem(item),
    );
  }

  void _showItemMenu(Offset position, MistakeItemV2 item) {
    showMistakeItemContextMenu(
      context,
      position,
      item,
      onOpen: () => _openItem(item),
      onChanged: _reloadAfterChange,
      onRemoveFromCollection: () => _removeItem(item),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MasterDetailStage(
      sourcePane: _buildCollectionsPane(context),
      listPane: _buildItemsPane(context),
      detailPane: _item == null ? null : _buildDetailPane(context),
    );
  }

  Widget _buildCollectionsPane(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 10, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '错题集',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: '刷新错题集',
                visualDensity: VisualDensity.compact,
                onPressed: _loadCollections,
                icon: const Icon(Icons.refresh),
                style: IconButton.styleFrom(
                  backgroundColor: scheme.surfaceContainerHigh,
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                tooltip: '添加错题集',
                visualDensity: VisualDensity.compact,
                onPressed: _createCollection,
                icon: const Icon(Icons.create_new_folder_outlined),
                style: IconButton.styleFrom(
                  backgroundColor: scheme.surfaceContainerHigh,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: MistakeCollectionList(
            collections: _collections,
            selectedId: _collectionId(_collection),
            loading: _collectionsLoading,
            error: _collectionsError,
            onRetry: _loadCollections,
            onRefresh: _loadCollections,
            onSelect: _selectCollection,
            onSecondaryTap: (position, collection) => showCollectionContextMenu(
              context,
              position,
              collection,
              onChanged: _loadCollections,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildItemsPane(BuildContext context) {
    final collection = _collection;
    if (collection == null) return const _MistakePlaceholder();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final name = (collection['name'] ?? '').toString().trim();
    final hasItem = _item != null;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 10, 4),
          child: Row(
            children: [
              if (hasItem) ...[
                IconButton.filledTonal(
                  tooltip: '返回错题列表',
                  onPressed: _closeItem,
                  icon: const Icon(Icons.arrow_back),
                ),
                const SizedBox(width: 4),
              ] else
                const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? '错题集' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      // 固定一行高度，数量异步返回时不跳动。
                      _total > 0 ? '共 $_total 道' : ' ',
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: '刷新错题',
                visualDensity: VisualDensity.compact,
                onPressed: _itemsLoading ? null : () => _loadItems(collection),
                icon: const Icon(Icons.refresh),
                style: IconButton.styleFrom(
                  backgroundColor: scheme.surfaceContainerHigh,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildItemsBody(collection)),
      ],
    );
  }

  Widget _buildItemsBody(Map<String, dynamic> collection) {
    if (_itemsLoading) return const LoadingView(text: '正在加载错题…');
    if (_itemsError != null) {
      return ErrorView(
        message: _itemsError!,
        onRetry: () => _loadItems(collection),
      );
    }
    if (_items.isEmpty) {
      return const EmptyView(icon: Icons.task_alt, text: '这个错题集是空的');
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: _items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = _items[index];
        return MistakeItemTile(
          item: item,
          selected: _item?.id == item.id,
          onTap: () => _openItem(item),
          onLongPress: () => _showItemSheet(item),
          onSecondaryTap: (position) => _showItemMenu(position, item),
        );
      },
    );
  }

  Widget _buildDetailPane(BuildContext context) {
    final item = _item;
    if (item == null) return const SizedBox.shrink();
    return MistakePreviewPane(item: item, bodyBuilder: widget.detailBuilder);
  }
}

/// 右栏还没有选中错题集时的占位。
class _MistakePlaceholder extends StatelessWidget {
  const _MistakePlaceholder();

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
                Icons.folder_open_outlined,
                size: 44,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '从左侧选择一个错题集',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '错题会显示在这里，选中错题即可在右侧查看详情',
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
