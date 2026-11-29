import 'package:flutter/material.dart';

import '../../data/models/column.dart';
import '../../shared/widgets/common.dart';

/// 在线专栏列表：按学科分组，M3E 圆角分组容器 + 选中态。
///
/// 移动端点击后整页进入文章列表；桌面端点击后由右栏显示文章列表。
class StudyTopicsList extends StatelessWidget {
  const StudyTopicsList({
    super.key,
    required this.topics,
    required this.onSelect,
    this.selectedColumnId,
    this.keyword = '',
    this.loading = false,
    this.error,
    this.onRetry,
    this.onRefresh,
  });

  final List<TopicSpecial> topics;
  final ValueChanged<ColumnSummary> onSelect;
  final int? selectedColumnId;

  /// 本地过滤关键词（匹配专栏名或学科名）。
  final String keyword;

  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  final Future<void> Function()? onRefresh;

  List<TopicSpecial> get _filteredTopics {
    final value = keyword.trim().toLowerCase();
    if (value.isEmpty) return topics;
    return topics
        .map((topic) {
          final cols = topic.cols
              .where(
                (col) =>
                    col.name.toLowerCase().contains(value) ||
                    topic.topicName.toLowerCase().contains(value),
              )
              .toList();
          return TopicSpecial(
            topicId: topic.topicId,
            topicName: topic.topicName,
            cols: cols,
          );
        })
        .where((topic) => topic.cols.isNotEmpty)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const LoadingView(text: '正在加载专栏…');
    if (error != null) return ErrorView(message: error!, onRetry: onRetry);
    if (topics.isEmpty) {
      return const EmptyView(icon: Icons.monitor_outlined, text: '暂时没有可查看的专栏');
    }
    final filtered = _filteredTopics;
    if (filtered.isEmpty) {
      return const EmptyView(icon: Icons.search_off, text: '没有匹配的专栏');
    }
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      children: [
        for (final topic in filtered) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 16, 6, 8),
            child: Row(
              children: [
                Icon(Icons.label_outline, size: 16, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    topic.topicName.isEmpty ? '未命名学科' : topic.topicName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var index = 0; index < topic.cols.length; index++) ...[
                  _SourceRow(
                    icon: Icons.article_outlined,
                    title: topic.cols[index].name,
                    selected: topic.cols[index].id == selectedColumnId,
                    onTap: () => onSelect(topic.cols[index]),
                  ),
                  if (index < topic.cols.length - 1)
                    Divider(
                      height: 1,
                      indent: 58,
                      endIndent: 12,
                      color: scheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
    if (onRefresh == null) return list;
    return RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// 我的收藏夹列表。
class StudyFavoritesList extends StatelessWidget {
  const StudyFavoritesList({
    super.key,
    required this.favorites,
    required this.onSelect,
    this.selectedCatalogId,
    this.loading = false,
    this.error,
    this.onRetry,
    this.onRefresh,
  });

  final List<ColumnCatalog> favorites;
  final ValueChanged<ColumnCatalog> onSelect;
  final int? selectedCatalogId;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    if (loading) return const LoadingView(text: '正在加载收藏夹…');
    if (error != null) return ErrorView(message: error!, onRetry: onRetry);
    if (favorites.isEmpty) {
      return const EmptyView(icon: Icons.bookmark_border, text: '还没有收藏夹');
    }
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Material(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var index = 0; index < favorites.length; index++) ...[
                _SourceRow(
                  icon: Icons.bookmark_outline,
                  title: favorites[index].name.isEmpty
                      ? '未命名收藏夹'
                      : favorites[index].name,
                  trailing: Text(
                    '${favorites[index].collectCount} 篇',
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  selected: favorites[index].id == selectedCatalogId,
                  onTap: () => onSelect(favorites[index]),
                ),
                if (index < favorites.length - 1)
                  Divider(
                    height: 1,
                    indent: 58,
                    endIndent: 12,
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
    if (onRefresh == null) return list;
    return RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// 列表里的一行：左侧图标容器、标题、可选尾部信息 + chevron。
class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
    this.selected = false,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final foreground = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurface;
    final secondary = selected
        ? scheme.onSecondaryContainer.withValues(alpha: 0.7)
        : scheme.onSurfaceVariant;

    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.onSecondaryContainer.withValues(alpha: 0.1)
                      : scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: selected
                      ? scheme.onSecondaryContainer
                      : scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyLarge?.copyWith(
                    color: foreground,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (trailing != null) ...[trailing!, const SizedBox(width: 4)],
              Icon(Icons.chevron_right, size: 18, color: secondary),
            ],
          ),
        ),
      ),
    );
  }
}
