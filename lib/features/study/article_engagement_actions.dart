import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/util/formatters.dart';
import '../../data/models/column.dart';
import '../../shared/widgets/common.dart';
import 'article_engagement_controller.dart';

/// 顶栏里的点赞 / 收藏 / 评论按钮。
///
/// 移动端放在 [ArticlePage] 的 AppBar 里，桌面端放在学习页右侧预览栏顶栏里；
/// 官方 webview 自带的顶栏、底栏已经由 JS 隐藏，这里就是唯一的互动入口。
class ArticleEngagementActions extends StatelessWidget {
  const ArticleEngagementActions({
    super.key,
    required this.controller,
    required this.onComment,
  });

  final ArticleEngagementController controller;
  final VoidCallback onComment;

  Future<void> _toggleLike(BuildContext context) async {
    try {
      await controller.toggleLike();
    } catch (e) {
      if (context.mounted) showToast(context, errorText(e));
    }
  }

  Future<void> _toggleCollect(BuildContext context) async {
    if (controller.collectBusy) return;

    if (controller.collected) {
      final confirmed = await confirmDialog(
        context,
        title: '取消收藏',
        content: '确定取消收藏这篇文章吗？',
        confirmText: '取消收藏',
        danger: true,
      );
      if (!confirmed || !context.mounted) return;
      try {
        await controller.uncollect();
        if (context.mounted) showToast(context, '已取消收藏');
      } catch (e) {
        if (context.mounted) showToast(context, errorText(e));
      }
      return;
    }

    final catalogId = await showArticleCatalogPicker(context, controller);
    if (catalogId == null || !context.mounted) return;
    try {
      await controller.collect(catalogId);
      if (context.mounted) showToast(context, '已收藏');
    } catch (e) {
      if (context.mounted) showToast(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return Row(
            key: const ValueKey<String>('article-engagement-actions'),
            mainAxisSize: MainAxisSize.min,
            children: [
              _EngagementButton(
                tooltip: controller.liked ? '取消点赞' : '点赞',
                icon: controller.liked
                    ? Icons.thumb_up_alt
                    : Icons.thumb_up_alt_outlined,
                count: controller.stars,
                active: controller.liked,
                busy: controller.starBusy,
                onPressed: () => _toggleLike(context),
              ),
              _EngagementButton(
                tooltip: controller.collected ? '取消收藏' : '收藏',
                icon: controller.collected ? Icons.star : Icons.star_border,
                count: controller.collects,
                active: controller.collected,
                busy: controller.collectBusy,
                onPressed: () => _toggleCollect(context),
              ),
              _EngagementButton(
                // 评论没有“我是否评论过”的状态，始终用描边图标，只显示总数。
                tooltip: '评论',
                icon: Icons.mode_comment_outlined,
                count: controller.comments,
                active: false,
                onPressed: onComment,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EngagementButton extends StatelessWidget {
  const _EngagementButton({
    required this.tooltip,
    required this.icon,
    required this.count,
    required this.active,
    required this.onPressed,
    this.busy = false,
  });

  final String tooltip;
  final IconData icon;
  final int count;
  final bool active;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final Color color;
    if (busy) {
      color = scheme.onSurfaceVariant.withValues(alpha: 0.45);
    } else if (active) {
      color = scheme.primary;
    } else {
      color = scheme.onSurfaceVariant;
    }

    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: busy ? null : onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 4),
              Text(
                formatCompactCount(count),
                style: textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 选择收藏夹：桌面端弹 modal 对话框，移动端弹底部抽屉。
Future<int?> showArticleCatalogPicker(
  BuildContext context,
  ArticleEngagementController controller,
) {
  if (context.isDesktopLayout) {
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('收藏到'),
        contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        content: SizedBox(
          width: 320,
          child: _CatalogPickerBody(controller: controller),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final maxHeight = MediaQuery.sizeOf(ctx).height * 0.6;
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '收藏到',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                ),
              ),
              Flexible(child: _CatalogPickerBody(controller: controller)),
            ],
          ),
        ),
      );
    },
  );
}

class _CatalogPickerBody extends StatefulWidget {
  const _CatalogPickerBody({required this.controller});

  final ArticleEngagementController controller;

  @override
  State<_CatalogPickerBody> createState() => _CatalogPickerBodyState();
}

class _CatalogPickerBodyState extends State<_CatalogPickerBody> {
  late Future<List<ColumnCatalog>> _catalogs = widget.controller.loadCatalogs();

  void _retry() {
    setState(() => _catalogs = widget.controller.loadCatalogs());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ColumnCatalog>>(
      future: _catalogs,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 160,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return SizedBox(
            height: 160,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    errorText(snapshot.error),
                    textAlign: TextAlign.center,
                  ),
                ),
                TextButton(onPressed: _retry, child: const Text('重试')),
              ],
            ),
          );
        }

        final catalogs = snapshot.data ?? const <ColumnCatalog>[];
        if (catalogs.isEmpty) {
          // 正常至少会有一个“默认收藏夹”，这里只做兜底。
          return ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.bookmarks_outlined),
                title: const Text('默认收藏夹'),
                onTap: () => Navigator.of(context).pop(0),
              ),
            ],
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          itemCount: catalogs.length,
          itemBuilder: (context, index) {
            final catalog = catalogs[index];
            return ListTile(
              leading: const Icon(Icons.bookmarks_outlined),
              title: Text(catalog.name.isEmpty ? '默认收藏夹' : catalog.name),
              subtitle: Text('${catalog.collectCount} 篇'),
              onTap: () => Navigator.of(context).pop(catalog.id),
            );
          },
        );
      },
    );
  }
}
