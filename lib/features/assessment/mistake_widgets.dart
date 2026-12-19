import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/responsive/breakpoints.dart';
import '../../core/util/feature_access.dart';
import '../../core/util/formatters.dart';
import '../../core/util/urls.dart';
import '../../data/api/mistake_v2_api.dart';
import '../../data/models/mistake_v2.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/image_preview.dart';
import 'mistake_create_page.dart';
import 'mistake_v2_detail_view.dart';

/// 错题条目：M3E 圆角卡片，不再在行内放删除按钮。
///
/// 操作入口：移动端长按弹底部抽屉，桌面端右键在指针处弹菜单。
class MistakeItemTile extends StatelessWidget {
  const MistakeItemTile({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.selected = false,
  });

  final MistakeItemV2 item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// 右键（或触控笔长按）的全局坐标，由调用方在指针处弹菜单。
  final ValueChanged<Offset>? onSecondaryTap;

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
    final imageUrl = item.stemShoot.isEmpty
        ? null
        : imageDisplayUrl(absoluteOssUrl(item.stemShoot));

    final content = Material(
      color: selected ? scheme.secondaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: imageUrl == null
                    ? null
                    : () => showImagePreview(context, url: item.stemShoot),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 76,
                    height: 64,
                    child: imageUrl == null
                        ? ColoredBox(
                            color: scheme.surfaceContainerHighest,
                            child: Icon(
                              Icons.image_outlined,
                              size: 22,
                              color: secondary,
                            ),
                          )
                        : CachedNetworkImage(
                            imageUrl: imageUrl,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => ColoredBox(
                              color: scheme.surfaceContainerHighest,
                            ),
                            errorWidget: (_, _, _) => ColoredBox(
                              color: scheme.surfaceContainerHighest,
                              child: Icon(
                                Icons.broken_image_outlined,
                                size: 20,
                                color: secondary,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: foreground,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      [
                        item.topicName,
                        if (item.number?.isNotEmpty ?? false)
                          '第${item.number}题',
                        formatDateTime(item.creationTime),
                      ].where((e) => e.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(color: secondary),
                    ),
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

    if (onSecondaryTap == null) return content;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapDown: (details) => onSecondaryTap!(details.globalPosition),
      child: content,
    );
  }
}

/// 错题集卡片：文件夹图标 + 名称 + 数量。
class MistakeCollectionTile extends StatelessWidget {
  const MistakeCollectionTile({
    super.key,
    required this.collection,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.selected = false,
  });

  final Map<String, dynamic> collection;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<Offset>? onSecondaryTap;
  final bool selected;

  String get _name {
    final name = (collection['name'] ?? '').toString().trim();
    return name.isEmpty ? '未命名错题集' : name;
  }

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

    final content = Material(
      color: selected ? scheme.secondaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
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
                  Icons.folder_outlined,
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
                      _name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: foreground,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${(collection['itemCount'] as num?)?.toInt() ?? 0} 道错题',
                      style: textTheme.labelSmall?.copyWith(color: secondary),
                    ),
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

    if (onSecondaryTap == null) return content;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapDown: (details) => onSecondaryTap!(details.globalPosition),
      child: content,
    );
  }
}

/// 错题详情预览：顶部标题 + 加入错题集，下面是详情正文。
///
/// 「所有错题」和「错题集」的桌面右栏共用。
class MistakePreviewPane extends StatefulWidget {
  const MistakePreviewPane({super.key, required this.item, this.bodyBuilder});

  final MistakeItemV2 item;

  /// 可选：替换详情正文（测试用）。
  final Widget Function(MistakeItemV2 item)? bodyBuilder;

  @override
  State<MistakePreviewPane> createState() => _MistakePreviewPaneState();
}

class _MistakePreviewPaneState extends State<MistakePreviewPane> {
  int _reload = 0;

  Future<void> _edit() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    final item = widget.item;
    final id = int.tryParse(item.id) ?? 0;
    if (id <= 0) return;
    try {
      final detail = await MistakeV2Api.getDetail(
        item.id,
        custom: item.isCustom,
      );
      if (!mounted) return;
      if (detail == null) {
        showToast(context, '加载错题详情失败');
        return;
      }
      final updated = await showEditMistake(
        context,
        detail: detail,
        custom: item.isCustom,
        itemId: id,
        topicId: (item.raw['topicId'] as num?)?.toInt(),
        title: item.title,
      );
      if (updated && mounted) setState(() => _reload++);
    } catch (e) {
      if (mounted) showToast(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final item = widget.item;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
          child: Row(
            children: [
              Icon(Icons.task_alt, size: 18, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (FeatureAccess.canSeeOwnerOnlyFeatures)
                IconButton(
                  tooltip: '编辑错题',
                  visualDensity: VisualDensity.compact,
                  onPressed: _edit,
                  icon: const Icon(Icons.edit_outlined),
                ),
              IconButton(
                tooltip: '加入错题集',
                visualDensity: VisualDensity.compact,
                onPressed: () => addMistakeItemToCollection(
                  context,
                  item.id,
                  custom: item.isCustom,
                ),
                icon: const Icon(Icons.create_new_folder_outlined),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
        Divider(
          height: 1,
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
        Expanded(
          child:
              widget.bodyBuilder?.call(item) ??
              MistakeV2DetailView(
                key: ValueKey<String>('${item.id}-$_reload'),
                itemId: item.id,
                custom: item.isCustom,
                fallbackStem: item.stemShoot,
              ),
        ),
      ],
    );
  }
}

/// 错题集列表（移动端 tab 与桌面端左栏共用）。
class MistakeCollectionList extends StatelessWidget {
  const MistakeCollectionList({
    super.key,
    required this.collections,
    required this.onSelect,
    this.onLongPress,
    this.onSecondaryTap,
    this.selectedId,
    this.loading = false,
    this.error,
    this.onRetry,
    this.onRefresh,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 96),
  });

  final List<Map<String, dynamic>> collections;
  final ValueChanged<Map<String, dynamic>> onSelect;
  final ValueChanged<Map<String, dynamic>>? onLongPress;
  final void Function(Offset position, Map<String, dynamic> collection)?
  onSecondaryTap;
  final int? selectedId;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  final Future<void> Function()? onRefresh;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    if (loading) return const LoadingView(text: '正在加载错题集…');
    if (error != null) return ErrorView(message: error!, onRetry: onRetry);
    if (collections.isEmpty) {
      return const EmptyView(icon: Icons.folder_open_outlined, text: '暂无错题集');
    }
    final list = ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      itemCount: collections.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final collection = collections[index];
        final id = (collection['id'] as num?)?.toInt();
        return MistakeCollectionTile(
          collection: collection,
          selected: id != null && id == selectedId,
          onTap: () => onSelect(collection),
          onLongPress: onLongPress == null
              ? null
              : () => onLongPress!(collection),
          onSecondaryTap: onSecondaryTap == null
              ? null
              : (position) => onSecondaryTap!(position, collection),
        );
      },
    );
    if (onRefresh == null) return list;
    return RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// 编辑一条错题（拉取详情后打开编辑表单），返回是否保存成功。
Future<bool> editMistakeItem(BuildContext context, MistakeItemV2 item) async {
  if (!FeatureAccess.canSeeOwnerOnlyFeatures) return false;
  final id = int.tryParse(item.id) ?? 0;
  if (id <= 0) return false;
  try {
    final detail = await MistakeV2Api.getDetail(item.id, custom: item.isCustom);
    if (!context.mounted) return false;
    if (detail == null) {
      showToast(context, '加载错题详情失败');
      return false;
    }
    return showEditMistake(
      context,
      detail: detail,
      custom: item.isCustom,
      itemId: id,
      topicId: (item.raw['topicId'] as num?)?.toInt(),
      title: item.title,
    );
  } catch (e) {
    if (context.mounted) showToast(context, e.toString());
    return false;
  }
}

/// 删除一条错题（会从所有错题集移除），返回是否删除成功。
Future<bool> deleteMistakeItem(BuildContext context, MistakeItemV2 item) async {
  final bookId = (item.raw['bookId'] as num?)?.toInt() ?? 0;
  final id = int.tryParse(item.id) ?? 0;
  if (bookId <= 0 || id <= 0) return false;
  final confirmed = await confirmDialog(
    context,
    title: '删除错题',
    content: '删除后会从所有错题集移除，且无法恢复。',
    confirmText: '删除',
    danger: true,
  );
  if (!confirmed || !context.mounted) return false;
  try {
    await MistakeV2Api.removeMistakeItems(bookId: bookId, itemIds: [id]);
    if (context.mounted) showToast(context, '错题已删除');
    return true;
  } catch (e) {
    if (context.mounted) showToast(context, e.toString());
    return false;
  }
}

Future<void> _handleMistakeItemAction(
  BuildContext context,
  MistakeItemV2 item,
  String action, {
  required VoidCallback onOpen,
  required Future<void> Function() onChanged,
  Future<bool> Function()? onRemoveFromCollection,
}) async {
  if (action == 'open') {
    onOpen();
    return;
  }
  if (action == 'edit') {
    final updated = await editMistakeItem(context, item);
    if (updated) await onChanged();
    return;
  }
  if (action == 'add') {
    await addMistakeItemToCollection(context, item.id, custom: item.isCustom);
    return;
  }
  if (action == 'remove') {
    final removed = await onRemoveFromCollection?.call() ?? false;
    if (removed) await onChanged();
    return;
  }
  if (action == 'delete') {
    final removed = await deleteMistakeItem(context, item);
    if (removed) await onChanged();
  }
}

/// 移动端长按：底部抽屉（详情 / 编辑 / 加入错题集 / 移出 / 删除）。
Future<void> showMistakeItemSheet(
  BuildContext context,
  MistakeItemV2 item, {
  required VoidCallback onOpen,
  required Future<void> Function() onChanged,
  Future<bool> Function()? onRemoveFromCollection,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      void run(String action) {
        Navigator.pop(sheetContext);
        _handleMistakeItemAction(
          context,
          item,
          action,
          onOpen: onOpen,
          onChanged: onChanged,
          onRemoveFromCollection: onRemoveFromCollection,
        );
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  item.displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.open_in_new),
              title: const Text('查看详情'),
              onTap: () => run('open'),
            ),
            if (FeatureAccess.canSeeOwnerOnlyFeatures)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('编辑错题'),
                onTap: () => run('edit'),
              ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('加入错题集'),
              onTap: () => run('add'),
            ),
            if (onRemoveFromCollection != null)
              ListTile(
                leading: const Icon(Icons.playlist_remove),
                title: const Text('移出错题集'),
                onTap: () => run('remove'),
              ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: scheme.error),
              title: Text('删除错题', style: TextStyle(color: scheme.error)),
              onTap: () => run('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// 桌面端右键：在指针处弹菜单。
Future<void> showMistakeItemContextMenu(
  BuildContext context,
  Offset position,
  MistakeItemV2 item, {
  required VoidCallback onOpen,
  required Future<void> Function() onChanged,
  Future<bool> Function()? onRemoveFromCollection,
}) async {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  if (overlay == null) return;
  final scheme = Theme.of(context).colorScheme;
  final selected = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      position.dx,
      position.dy,
      overlay.size.width - position.dx,
      overlay.size.height - position.dy,
    ),
    items: [
      const PopupMenuItem<String>(
        value: 'open',
        child: Row(
          children: [
            Icon(Icons.open_in_new, size: 18),
            SizedBox(width: 12),
            Text('查看详情'),
          ],
        ),
      ),
      if (FeatureAccess.canSeeOwnerOnlyFeatures)
        const PopupMenuItem<String>(
          value: 'edit',
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18),
              SizedBox(width: 12),
              Text('编辑错题'),
            ],
          ),
        ),
      const PopupMenuItem<String>(
        value: 'add',
        child: Row(
          children: [
            Icon(Icons.create_new_folder_outlined, size: 18),
            SizedBox(width: 12),
            Text('加入错题集'),
          ],
        ),
      ),
      if (onRemoveFromCollection != null)
        const PopupMenuItem<String>(
          value: 'remove',
          child: Row(
            children: [
              Icon(Icons.playlist_remove, size: 18),
              SizedBox(width: 12),
              Text('移出错题集'),
            ],
          ),
        ),
      PopupMenuItem<String>(
        value: 'delete',
        child: Row(
          children: [
            Icon(Icons.delete_outline, size: 18, color: scheme.error),
            const SizedBox(width: 12),
            Text('删除错题', style: TextStyle(color: scheme.error)),
          ],
        ),
      ),
    ],
  );
  if (!context.mounted || selected == null) return;
  await _handleMistakeItemAction(
    context,
    item,
    selected,
    onOpen: onOpen,
    onChanged: onChanged,
    onRemoveFromCollection: onRemoveFromCollection,
  );
}

/// 移出错题集：确认后调用接口（或测试注入的删除器），返回是否已移除。
Future<bool> removeMistakeFromCollection(
  BuildContext context, {
  required int collectionId,
  required MistakeItemV2 item,
  Future<void> Function(int collectionId, MistakeItemV2 item)? removeItem,
}) async {
  final ok = await confirmDialog(
    context,
    title: '移出错题集',
    content: '只会从当前错题集中移除，不会删除错题。',
    confirmText: '移除',
    danger: true,
  );
  if (!ok || !context.mounted) return false;
  try {
    if (removeItem != null) {
      await removeItem(collectionId, item);
    } else {
      await MistakeV2Api.removeItemsFromCollection(
        collectionId: collectionId,
        itemIds: [int.tryParse(item.id) ?? 0],
      );
    }
    if (context.mounted) showToast(context, '已移出错题集');
    return true;
  } catch (e) {
    if (context.mounted) showToast(context, e.toString());
    return false;
  }
}

/// 新建错题集，成功返回 true。
///
/// 移动端用底部抽屉（键盘弹起时自动上移），桌面端保留对话框。
Future<bool> createMistakeCollection(BuildContext context) async {
  final String? name;
  if (context.isDesktopLayout) {
    name = await _showCreateCollectionDialog(context);
  } else {
    name = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _CreateCollectionSheet(),
    );
  }
  if (name == null || name.isEmpty || !context.mounted) return false;
  try {
    await MistakeV2Api.createCollection(name);
    if (context.mounted) showToast(context, '错题集已创建');
    return true;
  } catch (e) {
    if (context.mounted) showToast(context, e.toString());
    return false;
  }
}

Future<String?> _showCreateCollectionDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (context) => const _CreateCollectionDialog(),
  );
}

/// 重命名错题集：桌面端对话框，移动端底部抽屉。
Future<bool> renameMistakeCollection(
  BuildContext context,
  Map<String, dynamic> collection,
) async {
  final id = (collection['id'] as num?)?.toInt() ?? 0;
  if (id == 0) return false;
  final current = (collection['name'] ?? '').toString();
  final String? name;
  if (context.isDesktopLayout) {
    name = await showDialog<String>(
      context: context,
      builder: (_) => _CreateCollectionDialog(
        title: '重命名错题集',
        submitLabel: '保存',
        initialName: current,
      ),
    );
  } else {
    name = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CreateCollectionSheet(
        title: '重命名错题集',
        submitLabel: '保存',
        initialName: current,
      ),
    );
  }
  if (name == null || !context.mounted) return false;
  final trimmed = name.trim();
  if (trimmed.isEmpty || trimmed == current.trim()) return false;
  try {
    await MistakeV2Api.renameCollection(id, trimmed);
    if (context.mounted) showToast(context, '已重命名');
    return true;
  } catch (e) {
    if (context.mounted) showToast(context, e.toString());
    return false;
  }
}

/// 移动端长按错题集：底部操作抽屉。
Future<void> showCollectionActionsSheet(
  BuildContext context,
  Map<String, dynamic> collection, {
  required Future<void> Function() onChanged,
}) async {
  final name = (collection['name'] ?? '').toString().trim();
  final action = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                name.isEmpty ? '未命名错题集' : name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  sheetContext,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.drive_file_rename_outline),
            title: const Text('重命名'),
            onTap: () => Navigator.pop(sheetContext, 'rename'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (action == 'rename' && context.mounted) {
    final ok = await renameMistakeCollection(context, collection);
    if (ok) await onChanged();
  }
}

/// 桌面端右击错题集：在指针处弹出菜单。
Future<void> showCollectionContextMenu(
  BuildContext context,
  Offset position,
  Map<String, dynamic> collection, {
  required Future<void> Function() onChanged,
}) async {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  if (overlay == null) return;
  final action = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      position.dx,
      position.dy,
      overlay.size.width - position.dx,
      overlay.size.height - position.dy,
    ),
    items: const [
      PopupMenuItem<String>(
        value: 'rename',
        child: Row(
          children: [
            Icon(Icons.drive_file_rename_outline, size: 18),
            SizedBox(width: 12),
            Text('重命名'),
          ],
        ),
      ),
    ],
  );
  if (!context.mounted) return;
  if (action == 'rename') {
    final ok = await renameMistakeCollection(context, collection);
    if (ok) await onChanged();
  }
}

/// 桌面端新建 / 重命名错题集对话框（控制器随对话框一起销毁）。
class _CreateCollectionDialog extends StatefulWidget {
  const _CreateCollectionDialog({
    this.title = '添加错题集',
    this.submitLabel = '创建',
    this.initialName = '',
  });

  final String title;
  final String submitLabel;
  final String initialName;

  @override
  State<_CreateCollectionDialog> createState() =>
      _CreateCollectionDialogState();
}

class _CreateCollectionDialogState extends State<_CreateCollectionDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void initState() {
    super.initState();
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty || name == widget.initialName.trim()) return;
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 30,
        decoration: const InputDecoration(hintText: '请输入错题集名称'),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) => FilledButton(
            onPressed:
                value.text.trim().isEmpty ||
                    value.text.trim() == widget.initialName.trim()
                ? null
                : _submit,
            child: Text(widget.submitLabel),
          ),
        ),
      ],
    );
  }
}

/// 移动端新建 / 重命名错题集底部抽屉。
class _CreateCollectionSheet extends StatefulWidget {
  const _CreateCollectionSheet({
    this.title = '添加错题集',
    this.submitLabel = '创建',
    this.initialName = '',
  });

  final String title;
  final String submitLabel;
  final String initialName;

  @override
  State<_CreateCollectionSheet> createState() => _CreateCollectionSheetState();
}

class _CreateCollectionSheetState extends State<_CreateCollectionSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void initState() {
    super.initState();
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty || name == widget.initialName.trim()) return;
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                autofocus: true,
                maxLength: 30,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: '错题集名称',
                  hintText: '请输入错题集名称',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _controller,
                    builder: (context, value, _) => FilledButton(
                      onPressed:
                          value.text.trim().isEmpty ||
                              value.text.trim() == widget.initialName.trim()
                          ? null
                          : _submit,
                      child: Text(widget.submitLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
