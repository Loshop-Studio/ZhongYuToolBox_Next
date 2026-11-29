import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/responsive/breakpoints.dart';
import '../../data/api/column_api.dart';
import '../../data/models/column.dart';
import '../../shared/widgets/common.dart';

/// 新建收藏夹回调，返回后端落库后的收藏夹。
typedef FavoriteCatalogCreate = Future<ColumnCatalog> Function(String name);

/// 重命名收藏夹回调。
typedef FavoriteCatalogRename = Future<void> Function(int id, String name);

/// 删除收藏夹回调。
typedef FavoriteCatalogDelete = Future<void> Function(int id);

/// 打开「编辑收藏夹」：桌面端居中弹窗，移动端底部抽屉。
///
/// 默认收藏夹（id=0）只读，自定义收藏夹支持重命名 / 删除；新建入口在弹层
/// 底部。弹层只负责操作本身，关闭后由调用方重新拉一次收藏夹列表校正。
Future<void> showFavoritesEditor(
  BuildContext context, {
  required List<ColumnCatalog> favorites,
  FavoriteCatalogCreate? onCreate,
  FavoriteCatalogRename? onRename,
  FavoriteCatalogDelete? onDelete,
}) async {
  final editor = FavoritesEditor(
    favorites: favorites,
    onCreate: onCreate,
    onRename: onRename,
    onDelete: onDelete,
  );
  if (context.isDesktopLayout) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.82,
          ),
          child: editor,
        ),
      ),
    );
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      final height = MediaQuery.sizeOf(sheetContext).height;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height * 0.86),
        child: editor,
      );
    },
  );
}

/// 收藏夹编辑内容：默认收藏夹置顶只读，自定义收藏夹可改名、删除。
class FavoritesEditor extends StatefulWidget {
  const FavoritesEditor({
    super.key,
    required this.favorites,
    this.onCreate,
    this.onRename,
    this.onDelete,
  });

  final List<ColumnCatalog> favorites;

  /// 以下回调默认走 [ColumnApi]，测试时可替换。
  final FavoriteCatalogCreate? onCreate;
  final FavoriteCatalogRename? onRename;
  final FavoriteCatalogDelete? onDelete;

  @override
  State<FavoritesEditor> createState() => _FavoritesEditorState();
}

class _FavoritesEditorState extends State<FavoritesEditor> {
  late List<ColumnCatalog> _favorites;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _favorites = List<ColumnCatalog>.of(widget.favorites);
  }

  List<ColumnCatalog> get _custom =>
      _favorites.where((catalog) => catalog.id > 0).toList();

  List<ColumnCatalog> get _readOnly =>
      _favorites.where((catalog) => catalog.id <= 0).toList();

  Future<ColumnCatalog> _create(String name) {
    final create = widget.onCreate;
    return create != null
        ? create(name)
        : ColumnApi.createOrEditCatalog(name: name);
  }

  Future<void> _rename(int id, String name) async {
    final rename = widget.onRename;
    if (rename != null) {
      await rename(id, name);
      return;
    }
    await ColumnApi.createOrEditCatalog(id: id, name: name);
  }

  Future<void> _delete(int id) async {
    final delete = widget.onDelete;
    if (delete != null) {
      await delete(id);
      return;
    }
    await ColumnApi.removeCatalog(id);
  }

  String _displayName(ColumnCatalog catalog) {
    final name = catalog.name.trim();
    return name.isEmpty ? '未命名收藏夹' : name;
  }

  void _close() => Navigator.of(context).pop();

  Future<String?> _askName({
    required String title,
    String initial = '',
    String confirmText = '确定',
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _FavoriteNameDialog(
        title: title,
        initial: initial,
        confirmText: confirmText,
      ),
    );
  }

  Future<void> _createCatalog() async {
    final name = await _askName(title: '新建收藏夹', confirmText: '新建');
    if (name == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final created = await _create(name);
      if (!mounted) return;
      setState(() {
        _favorites = [
          ..._favorites,
          ColumnCatalog(
            id: created.id,
            name: created.name.trim().isEmpty ? name : created.name.trim(),
            collectCount: created.collectCount,
          ),
        ];
      });
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _renameCatalog(ColumnCatalog catalog) async {
    final current = catalog.name.trim();
    final name = await _askName(
      title: '重命名收藏夹',
      initial: current,
      confirmText: '保存',
    );
    if (name == null || name == current || !mounted) return;
    setState(() => _busy = true);
    try {
      await _rename(catalog.id, name);
      if (!mounted) return;
      setState(() {
        _favorites = [
          for (final item in _favorites)
            if (item.id == catalog.id)
              ColumnCatalog(
                id: item.id,
                name: name,
                collectCount: item.collectCount,
              )
            else
              item,
        ];
      });
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteCatalog(ColumnCatalog catalog) async {
    final ok = await confirmDialog(
      context,
      title: '删除收藏夹',
      content: '确定删除「${_displayName(catalog)}」吗？删除后无法恢复。',
      confirmText: '删除',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await _delete(catalog.id);
      if (!mounted) return;
      setState(() {
        _favorites = [
          for (final item in _favorites)
            if (item.id != catalog.id) item,
        ];
      });
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(theme),
        if (_busy)
          const LinearProgressIndicator(minHeight: 2)
        else
          const SizedBox(height: 2),
        Flexible(child: _buildList(theme)),
        _buildFooter(theme),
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
            '编辑收藏夹',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: IconButton(
            tooltip: '关闭',
            icon: const Icon(Icons.close, size: 20),
            onPressed: _busy ? null : _close,
          ),
        ),
      ],
    );
  }

  Widget _buildList(ThemeData theme) {
    final items = [..._readOnly, ..._custom];
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Text(
          '还没有收藏夹，可以先新建一个。',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return ListView(
      shrinkWrap: true,
      physics: const ClampingScrollPhysics(),
      children: [
        for (final catalog in items)
          _FavoriteRow(
            key: ValueKey<String>('favorite-catalog-${catalog.id}'),
            displayName: _displayName(catalog),
            readOnly: catalog.id <= 0,
            busy: _busy,
            onRename: catalog.id <= 0 ? null : () => _renameCatalog(catalog),
            onDelete: catalog.id <= 0 ? null : () => _deleteCatalog(catalog),
          ),
      ],
    );
  }

  Widget _buildFooter(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 240,
            height: 44,
            child: FilledButton(
              onPressed: _busy ? null : _createCatalog,
              child: const Text('新建收藏夹'),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '默认收藏夹不可重命名或删除。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// 单行收藏夹：默认收藏夹右侧显示只读标签，自定义收藏夹右侧显示编辑/删除。
class _FavoriteRow extends StatelessWidget {
  const _FavoriteRow({
    super.key,
    required this.displayName,
    required this.readOnly,
    required this.busy,
    required this.onRename,
    required this.onDelete,
  });

  final String displayName;
  final bool readOnly;
  final bool busy;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 56,
          child: Row(
            children: [
              const SizedBox(width: 20),
              Icon(
                Icons.bookmark_outline,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              if (readOnly)
                const _ReadOnlyChip()
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '重命名',
                      iconSize: 20,
                      visualDensity: VisualDensity.compact,
                      onPressed: busy ? null : onRename,
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: '删除',
                      iconSize: 20,
                      visualDensity: VisualDensity.compact,
                      onPressed: busy ? null : onDelete,
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              const SizedBox(width: 8),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

class _ReadOnlyChip extends StatelessWidget {
  const _ReadOnlyChip();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '默认',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 新建/重命名共用的名称输入框。
class _FavoriteNameDialog extends StatefulWidget {
  const _FavoriteNameDialog({
    required this.title,
    required this.initial,
    required this.confirmText,
  });

  final String title;
  final String initial;
  final String confirmText;

  @override
  State<_FavoriteNameDialog> createState() => _FavoriteNameDialogState();
}

class _FavoriteNameDialogState extends State<_FavoriteNameDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入收藏夹名称');
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(hintText: '收藏夹名称', errorText: _error),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmText)),
      ],
    );
  }
}
