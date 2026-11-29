import 'package:flutter/material.dart';

import '../../core/responsive/breakpoints.dart';
import '../../data/models/quora.dart';

/// 选择「把问题移动到哪个分类」：桌面端居中弹窗、移动端底部抽屉。
///
/// [count] 用于显示本次要移动的问题数量；[excludeId] 是当前所在分类，
/// 移动到自己没有意义，因此不列出。
Future<QuoraCatalog?> showQaCatalogPicker(
  BuildContext context, {
  required List<QuoraCatalog> catalogs,
  required int count,
  int? excludeId,
}) {
  final targets = [
    for (final catalog in catalogs.orderedForDisplay())
      if (excludeId == null || catalog.numericId != excludeId) catalog,
  ];
  if (context.isDesktopLayout) {
    return showDialog<QuoraCatalog>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.76,
          ),
          child: QaCatalogPicker(catalogs: targets, count: count),
        ),
      ),
    );
  }
  return showModalBottomSheet<QuoraCatalog>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8,
      ),
      child: QaCatalogPicker(catalogs: targets, count: count),
    ),
  );
}

/// 分类选择列表；点一行就把该分类返回给调用方。
class QaCatalogPicker extends StatelessWidget {
  const QaCatalogPicker({
    super.key,
    required this.catalogs,
    required this.count,
  });

  final List<QuoraCatalog> catalogs;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
          child: Row(
            children: [
              Icon(
                Icons.drive_file_move_outline,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('移动到分类', style: theme.textTheme.titleMedium),
                    Text('已选 $count 个问题', style: theme.textTheme.bodySmall),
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
        Flexible(
          child: catalogs.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(28),
                  child: Center(
                    child: Text(
                      '没有可移动的分类\n先在分类栏右击或长按新建一个分类',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: catalogs.length,
                  itemBuilder: (context, index) {
                    final catalog = catalogs[index];
                    return ListTile(
                      leading: Icon(
                        catalog.isSystem
                            ? Icons.inbox_outlined
                            : Icons.folder_outlined,
                      ),
                      title: Text(
                        catalog.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: catalog.isSystem
                          ? Text('系统分类', style: theme.textTheme.bodySmall)
                          : null,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).pop(catalog),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
