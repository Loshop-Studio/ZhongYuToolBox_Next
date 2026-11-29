import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/responsive/breakpoints.dart';
import '../../core/util/formatters.dart';
import '../../core/util/urls.dart';
import '../../data/api/mistake_v2_api.dart';
import '../../data/models/mistake_v2.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/image_preview.dart';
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
    this.selected = false,
  });

  final Map<String, dynamic> collection;
  final VoidCallback onTap;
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

    return Material(
      color: selected ? scheme.secondaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
  }
}

/// 错题详情预览：顶部标题 + 加入错题集，下面是详情正文。
///
/// 「所有错题」和「错题集」的桌面右栏共用。
class MistakePreviewPane extends StatelessWidget {
  const MistakePreviewPane({super.key, required this.item, this.bodyBuilder});

  final MistakeItemV2 item;

  /// 可选：替换详情正文（测试用）。
  final Widget Function(MistakeItemV2 item)? bodyBuilder;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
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
              IconButton(
                tooltip: '加入错题集',
                visualDensity: VisualDensity.compact,
                onPressed: () => addMistakeItemToCollection(context, item.id),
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
              bodyBuilder?.call(item) ??
              MistakeV2DetailView(
                key: ValueKey<String>(item.id),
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
    this.selectedId,
    this.loading = false,
    this.error,
    this.onRetry,
    this.onRefresh,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 28),
  });

  final List<Map<String, dynamic>> collections;
  final ValueChanged<Map<String, dynamic>> onSelect;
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
        );
      },
    );
    if (onRefresh == null) return list;
    return RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// 移动端长按：底部抽屉。
Future<void> showMistakeItemSheet(
  BuildContext context,
  MistakeItemV2 item, {
  required VoidCallback onOpen,
  required VoidCallback onRemove,
}) {
  return showModalBottomSheet<void>(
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
                item.displayTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  sheetContext,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.open_in_new),
            title: const Text('查看详情'),
            onTap: () {
              Navigator.pop(sheetContext);
              onOpen();
            },
          ),
          ListTile(
            leading: Icon(
              Icons.delete_outline,
              color: Theme.of(sheetContext).colorScheme.error,
            ),
            title: Text(
              '移出错题集',
              style: TextStyle(color: Theme.of(sheetContext).colorScheme.error),
            ),
            onTap: () {
              Navigator.pop(sheetContext);
              onRemove();
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

/// 桌面端右键：在指针处弹菜单。
Future<void> showMistakeItemContextMenu(
  BuildContext context,
  Offset position, {
  required VoidCallback onOpen,
  required VoidCallback onRemove,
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
      PopupMenuItem<String>(
        value: 'remove',
        child: Row(
          children: [
            Icon(Icons.delete_outline, size: 18, color: scheme.error),
            const SizedBox(width: 12),
            Text('移出错题集', style: TextStyle(color: scheme.error)),
          ],
        ),
      ),
    ],
  );
  if (!context.mounted) return;
  if (selected == 'open') onOpen();
  if (selected == 'remove') onRemove();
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

/// 桌面端新建错题集对话框（控制器随对话框一起销毁）。
class _CreateCollectionDialog extends StatefulWidget {
  const _CreateCollectionDialog();

  @override
  State<_CreateCollectionDialog> createState() =>
      _CreateCollectionDialogState();
}

class _CreateCollectionDialogState extends State<_CreateCollectionDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('添加错题集'),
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
            onPressed: value.text.trim().isEmpty ? null : _submit,
            child: const Text('创建'),
          ),
        ),
      ],
    );
  }
}

/// 移动端新建错题集底部抽屉。
class _CreateCollectionSheet extends StatefulWidget {
  const _CreateCollectionSheet();

  @override
  State<_CreateCollectionSheet> createState() => _CreateCollectionSheetState();
}

class _CreateCollectionSheetState extends State<_CreateCollectionSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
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
                '添加错题集',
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
                      onPressed: value.text.trim().isEmpty ? null : _submit,
                      child: const Text('创建'),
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
