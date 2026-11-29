import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/responsive/breakpoints.dart';
import '../../data/api/quora_api.dart';
import '../../data/models/quora.dart';
import '../../shared/widgets/common.dart';

/// 新建分类回调，返回后端生成的分类 id。
typedef QaCatalogCreate = Future<int> Function(String name);

/// 重命名分类回调。
typedef QaCatalogRename = Future<void> Function(int id, String name);

/// 删除分类回调。
typedef QaCatalogDelete = Future<void> Function(int id);

/// 保存分类排序回调，入参只包含自定义分类（`sort` 已连续）。
typedef QaCatalogSortSave = Future<void> Function(List<QuoraCatalog> catalogs);

/// 打开「编辑分类」：桌面端居中弹窗，移动端底部抽屉。
///
/// 分类的新增/改名/删除/排序都在弹层内完成；关闭后由调用方重新拉一次
/// `GetCatalogs` 校正 tab 条（弹层不负责列表刷新）。
Future<void> showQaCatalogEditor(
  BuildContext context, {
  required List<QuoraCatalog> catalogs,
}) async {
  if (catalogs.isEmpty) return;
  if (context.isDesktopLayout) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.82,
          ),
          child: QaCatalogEditor(catalogs: catalogs),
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
        child: QaCatalogEditor(catalogs: catalogs),
      );
    },
  );
}

/// 分类编辑内容：系统分类置顶只读，自定义分类支持改名、删除，拖左侧「三」
/// 图标排序；右侧编辑/删除按钮固定在行尾。
class QaCatalogEditor extends StatefulWidget {
  const QaCatalogEditor({
    super.key,
    required this.catalogs,
    this.onCreate,
    this.onRename,
    this.onDelete,
    this.onSort,
  });

  final List<QuoraCatalog> catalogs;

  /// 以下回调默认走 [QuoraApi]，测试时可替换。
  final QaCatalogCreate? onCreate;
  final QaCatalogRename? onRename;
  final QaCatalogDelete? onDelete;
  final QaCatalogSortSave? onSort;

  @override
  State<QaCatalogEditor> createState() => _QaCatalogEditorState();
}

class _QaCatalogEditorState extends State<QaCatalogEditor> {
  late List<QuoraCatalog> _catalogs;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _catalogs = widget.catalogs.orderedForDisplay();
  }

  List<QuoraCatalog> get _system =>
      _catalogs.where((catalog) => catalog.isSystem).toList();

  List<QuoraCatalog> get _custom =>
      _catalogs.where((catalog) => !catalog.isSystem).toList();

  Future<int> _create(String name) =>
      (widget.onCreate ?? QuoraApi.addCatalog)(name);

  Future<void> _rename(int id, String name) {
    final rename = widget.onRename;
    return rename != null
        ? rename(id, name)
        : QuoraApi.updateCatalog(id: id, name: name);
  }

  Future<void> _delete(int id) =>
      (widget.onDelete ?? QuoraApi.deleteCatalog)(id);

  Future<void> _saveSort(List<QuoraCatalog> catalogs) =>
      (widget.onSort ?? QuoraApi.alterCatalogSort)(catalogs);

  void _close() => Navigator.of(context).pop();

  Future<void> _createCatalog() async {
    final name = await _askName(title: '新建分类', confirmText: '新建');
    if (name == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final id = await _create(name);
      if (!mounted) return;
      final custom = _custom;
      final nextSort = custom.isEmpty ? 1 : custom.last.sort + 1;
      setState(() {
        _catalogs = [
          ..._catalogs,
          QuoraCatalog(id: '$id', name: name, sort: nextSort),
        ].orderedForDisplay();
      });
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _renameCatalog(QuoraCatalog catalog) async {
    final name = await _askName(
      title: '编辑分类',
      initial: catalog.name.trim(),
      confirmText: '保存',
    );
    if (name == null || name == catalog.name.trim() || !mounted) return;
    setState(() => _busy = true);
    try {
      await _rename(catalog.numericId, name);
      if (!mounted) return;
      setState(() {
        _catalogs = [
          for (final item in _catalogs)
            if (item.id == catalog.id) item.copyWith(name: name) else item,
        ];
      });
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteCatalog(QuoraCatalog catalog) async {
    final ok = await confirmDialog(
      context,
      title: '删除分类',
      content: '确定删除「${catalog.displayName}」吗？',
      confirmText: '删除',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await _delete(catalog.numericId);
      if (!mounted) return;
      setState(() {
        _catalogs = [
          for (final item in _catalogs)
            if (item.id != catalog.id) item,
        ];
      });
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onReorder(int oldIndex, int newIndex) {
    if (_busy) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (oldIndex == newIndex) return;
    final custom = _custom;
    final moved = custom.removeAt(oldIndex);
    custom.insert(newIndex, moved);
    final next = [..._system, ...custom].withContinuousSort();
    final previous = _catalogs;
    setState(() {
      _catalogs = next;
      _busy = true;
    });
    unawaited(_persistSort(next, previous));
  }

  Future<void> _persistSort(
    List<QuoraCatalog> next,
    List<QuoraCatalog> previous,
  ) async {
    try {
      await _saveSort(next.where((catalog) => !catalog.isSystem).toList());
    } catch (e) {
      if (!mounted) return;
      setState(() => _catalogs = previous);
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askName({
    required String title,
    String initial = '',
    String confirmText = '确定',
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _CatalogNameDialog(
        title: title,
        initial: initial,
        confirmText: confirmText,
      ),
    );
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
        Flexible(child: _buildList()),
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
            '编辑分类',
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

  Widget _buildList() {
    final custom = _custom;
    return ReorderableListView.builder(
      shrinkWrap: true,
      buildDefaultDragHandles: false,
      physics: const ClampingScrollPhysics(),
      header: _buildSystemRows(),
      itemCount: custom.length,
      onReorder: _onReorder,
      itemBuilder: (context, index) {
        final catalog = custom[index];
        return _CatalogRow(
          key: ValueKey('qa-catalog-${catalog.id}'),
          catalog: catalog,
          busy: _busy,
          dragIndex: index,
          onRename: () => _renameCatalog(catalog),
          onDelete: () => _deleteCatalog(catalog),
        );
      },
    );
  }

  Widget _buildSystemRows() {
    final system = _system;
    if (system.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final catalog in system)
          _CatalogRow(
            catalog: catalog,
            busy: _busy,
            dragIndex: null,
            onRename: null,
            onDelete: null,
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
              child: const Text('新建分类'),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Tips: 自定义分类支持编辑，拖动左侧图标可排序。',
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

/// 单行分类：左侧拖动图标、名称居中；系统分类右侧显示只读标签，自定义分类
/// 右侧固定显示编辑/删除按钮。
class _CatalogRow extends StatelessWidget {
  const _CatalogRow({
    super.key,
    required this.catalog,
    required this.busy,
    required this.dragIndex,
    required this.onRename,
    required this.onDelete,
  });

  final QuoraCatalog catalog;
  final bool busy;

  /// 自定义分类在可排序列表中的下标；系统分类为 null，不参与拖动排序。
  final int? dragIndex;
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
          child: Stack(
            alignment: Alignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 110),
                child: Text(
                  catalog.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              Positioned(
                left: 4,
                top: 0,
                bottom: 0,
                child: Center(child: _buildDragHandle(theme)),
              ),
              Positioned(
                right: catalog.isSystem ? 16 : 4,
                top: 0,
                bottom: 0,
                child: Center(
                  child: catalog.isSystem
                      ? const _SystemChip()
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: '编辑',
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
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }

  /// 左侧「三」图标：只有自定义分类可拖动，系统分类置灰且不可交互。
  Widget _buildDragHandle(ThemeData theme) {
    final draggable = dragIndex != null && !busy;
    final handle = SizedBox(
      width: 44,
      height: 44,
      child: Center(
        child: Icon(
          Icons.drag_handle,
          size: 20,
          color: theme.colorScheme.onSurfaceVariant.withValues(
            alpha: draggable ? 1 : 0.38,
          ),
        ),
      ),
    );
    if (dragIndex == null) {
      return Tooltip(message: '系统分类不可排序', child: handle);
    }
    return ReorderableDragStartListener(
      key: ValueKey('qa-catalog-drag-${catalog.id}'),
      index: dragIndex!,
      enabled: draggable,
      child: Tooltip(
        message: '拖动排序',
        child: MouseRegion(
          cursor: draggable ? SystemMouseCursors.grab : MouseCursor.defer,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: handle,
          ),
        ),
      ),
    );
  }
}

class _SystemChip extends StatelessWidget {
  const _SystemChip();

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
        '系统分类',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 新建/重命名共用的名称输入框。
class _CatalogNameDialog extends StatefulWidget {
  const _CatalogNameDialog({
    required this.title,
    required this.initial,
    required this.confirmText,
  });

  final String title;
  final String initial;
  final String confirmText;

  @override
  State<_CatalogNameDialog> createState() => _CatalogNameDialogState();
}

class _CatalogNameDialogState extends State<_CatalogNameDialog> {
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
      setState(() => _error = '请输入分类名称');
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
        decoration: InputDecoration(hintText: '分类名称', errorText: _error),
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
