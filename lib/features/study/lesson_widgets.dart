import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/util/formatters.dart';
import '../../data/models/lesson.dart';
import '../../shared/widgets/common.dart';

/// 优客畅学课程来源：在学课程 / 公开课程。
enum LessonCourseTab { learning, channel }

/// 优客畅学课程列表。
///
/// 移动端整页与桌面端左栏共用；[onSelect] 由调用方决定是跳页还是切到右栏。
/// 公开课程列表不显示学习进度，改为显示老师和学习人数，并在滚动到底部时
/// 通过 [onLoadMore] 继续加载下一页；内容不足一屏时也会继续加载，避免
/// 一页课程撑不出滚动区域导致后续页永远加载不到。
class LessonCourseList extends StatefulWidget {
  const LessonCourseList({
    super.key,
    required this.courses,
    required this.onSelect,
    this.selectedCourseId,
    this.loading = false,
    this.error,
    this.onRetry,
    this.onRefresh,
    this.showProgress = true,
    this.emptyText = '暂无在学课程',
    this.emptyIcon = Icons.school_outlined,
    this.onLoadMore,
    this.loadingMore = false,
    this.loadMoreFailed = false,
    this.onRetryLoadMore,
  });

  final List<LessonCourse> courses;
  final ValueChanged<LessonCourse> onSelect;
  final int? selectedCourseId;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  final Future<void> Function()? onRefresh;

  /// 在学课程显示进度；公开课程显示老师 / 学习人数。
  final bool showProgress;

  final String emptyText;
  final IconData emptyIcon;

  /// 滚动到接近底部时触发加载下一页。
  final VoidCallback? onLoadMore;
  final bool loadingMore;

  /// 加载下一页失败：列表底部显示重试入口，且不再自动重试。
  final bool loadMoreFailed;
  final VoidCallback? onRetryLoadMore;

  @override
  State<LessonCourseList> createState() => _LessonCourseListState();
}

class _LessonCourseListState extends State<LessonCourseList> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _scheduleFillCheck();
  }

  @override
  void didUpdateWidget(covariant LessonCourseList oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 课程是分页追加的，长度 / 内容可能变化，每帧后都检查是否还需要补页。
    _scheduleFillCheck();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleFillCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadMoreIfNeeded();
    });
  }

  void _onScroll() {
    if (widget.loadMoreFailed) return;
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.extentAfter < 240) widget.onLoadMore?.call();
  }

  /// 接近底部（或内容不足一屏）时继续加载；重复调用由数据源自己防抖。
  void _loadMoreIfNeeded() {
    final loadMore = widget.onLoadMore;
    if (loadMore == null || widget.loadMoreFailed) return;
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasContentDimensions ||
        position.maxScrollExtent <= 0 ||
        position.extentAfter < 240) {
      loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) return const LoadingView(text: '正在加载课程…');
    // 已有内容时后台刷新失败只保留旧数据，不把列表切成错误态。
    if (widget.error != null && widget.courses.isEmpty) {
      return ErrorView(message: widget.error!, onRetry: widget.onRetry);
    }
    if (widget.courses.isEmpty) {
      return EmptyView(icon: widget.emptyIcon, text: widget.emptyText);
    }
    final showFooter = widget.loadingMore || widget.loadMoreFailed;
    final list = ListView.separated(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      itemCount: widget.courses.length + (showFooter ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index >= widget.courses.length) {
          if (widget.loadMoreFailed) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: TextButton(
                  onPressed: widget.onRetryLoadMore,
                  child: const Text('加载失败，点击重试'),
                ),
              ),
            );
          }
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final course = widget.courses[index];
        return LessonCourseTile(
          course: course,
          showProgress: widget.showProgress,
          selected: course.id == widget.selectedCourseId,
          onTap: () => widget.onSelect(course),
        );
      },
    );
    final onRefresh = widget.onRefresh;
    if (onRefresh == null) return list;
    return RefreshIndicator(onRefresh: onRefresh, child: list);
  }
}

/// 课程卡片：封面 + 标题 + 学科 / 进度，M3E 圆角色调容器。
class LessonCourseTile extends StatelessWidget {
  const LessonCourseTile({
    super.key,
    required this.course,
    required this.onTap,
    this.selected = false,
    this.showProgress = true,
  });

  final LessonCourse course;
  final VoidCallback onTap;
  final bool selected;
  final bool showProgress;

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

    final meta = showProgress
        ? course.subjectName
        : [course.userName, course.subjectName]
              .map((value) => value.trim())
              .where((value) => value.isNotEmpty)
              .join(' · ');

    return Material(
      color: selected ? scheme.secondaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 76,
                  height: 56,
                  child: course.cover.isEmpty
                      ? ColoredBox(color: scheme.surfaceContainerHighest)
                      : CachedNetworkImage(
                          imageUrl: course.cover,
                          fit: BoxFit.cover,
                          placeholder: (_, _) =>
                              ColoredBox(color: scheme.surfaceContainerHighest),
                          errorWidget: (_, _, _) =>
                              ColoredBox(color: scheme.surfaceContainerHighest),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.title.isEmpty ? '未命名课程' : course.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: foreground,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: secondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (showProgress)
                          Text(
                            '进度 ${(course.progress * 100).clamp(0, 100).toStringAsFixed(0)}%',
                            style: textTheme.labelSmall?.copyWith(
                              color: secondary,
                            ),
                          )
                        else if (course.learning > 0)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.people_outline,
                                size: 13,
                                color: secondary,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                formatCompactCount(course.learning),
                                style: textTheme.labelSmall?.copyWith(
                                  color: secondary,
                                ),
                              ),
                            ],
                          ),
                      ],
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

/// 课程头部：封面、老师、学段 / 学科、学习人数和课程简介。
///
/// 移动端目录页和桌面端目录栏共用。
class LessonCourseHeader extends StatelessWidget {
  const LessonCourseHeader({
    super.key,
    required this.detail,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 12),
  });

  final LessonCourseDetail detail;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final secondary = scheme.onSurfaceVariant;
    final meta = detail.metaText;

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 88,
                  height: 62,
                  child: detail.cover.isEmpty
                      ? ColoredBox(color: scheme.surfaceContainerHighest)
                      : CachedNetworkImage(
                          imageUrl: detail.cover,
                          fit: BoxFit.cover,
                          placeholder: (_, _) =>
                              ColoredBox(color: scheme.surfaceContainerHighest),
                          errorWidget: (_, _, _) =>
                              ColoredBox(color: scheme.surfaceContainerHighest),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail.userName.trim().isEmpty
                          ? '未知老师'
                          : detail.userName.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      meta.isEmpty ? '暂无课程信息' : meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(color: secondary),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.people_outline, size: 13, color: secondary),
                        const SizedBox(width: 3),
                        Text(
                          '${formatCompactCount(detail.learning)} 人学习',
                          style: textTheme.labelSmall?.copyWith(
                            color: secondary,
                          ),
                        ),
                        if (detail.likes > 0) ...[
                          const SizedBox(width: 12),
                          Icon(
                            Icons.favorite_border,
                            size: 13,
                            color: secondary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            formatCompactCount(detail.likes),
                            style: textTheme.labelSmall?.copyWith(
                              color: secondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (detail.description.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              detail.description.trim(),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: secondary,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 订阅状态操作：订阅 / 取消订阅 / 已绑定课程老师。
///
/// 移动端放在目录页 AppBar，桌面端放在目录栏顶栏，二者都在右上角。
class LessonCourseAction extends StatelessWidget {
  const LessonCourseAction({
    super.key,
    required this.subscribed,
    required this.supervised,
    required this.busy,
    this.onSubscribe,
    this.onUnsubscribe,
    this.compact = true,
  });

  final bool subscribed;
  final bool supervised;
  final bool busy;
  final VoidCallback? onSubscribe;
  final VoidCallback? onUnsubscribe;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (busy) {
      return SizedBox(
        width: compact ? 64 : 80,
        height: 36,
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (subscribed && supervised) return const LessonSupervisedBadge();
    if (subscribed) {
      return TextButton(
        onPressed: onUnsubscribe,
        style: TextButton.styleFrom(
          foregroundColor: scheme.error,
          visualDensity: compact ? VisualDensity.compact : null,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: const Text('取消订阅'),
      );
    }
    return FilledButton.tonal(
      onPressed: onSubscribe,
      style: FilledButton.styleFrom(
        visualDensity: compact ? VisualDensity.compact : null,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: const Text('订阅'),
    );
  }
}

/// 已绑定课程老师：课程由老师统一管理，不提供取消订阅。
class LessonSupervisedBadge extends StatelessWidget {
  const LessonSupervisedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Tooltip(
      message: '该课程已绑定课程老师，由老师统一管理',
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.verified_user_outlined,
              size: 15,
              color: scheme.onSecondaryContainer,
            ),
            const SizedBox(width: 4),
            Text(
              '已绑定课程老师',
              style: textTheme.labelMedium?.copyWith(
                color: scheme.onSecondaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 公开课程未订阅时的提示条：说明需要订阅，订阅入口在右上角的
/// [LessonCourseAction]。
class LessonLockedNotice extends StatelessWidget {
  const LessonLockedNotice({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 4),
  });

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: padding,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: scheme.tertiaryContainer.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(
              Icons.lock_outline,
              size: 18,
              color: scheme.onTertiaryContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '订阅课程后才能学习',
                    style: textTheme.labelLarge?.copyWith(
                      color: scheme.onTertiaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '订阅后即可进入全部章节',
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onTertiaryContainer.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 章节目录树。
///
/// 移动端整页与桌面端右栏（选中章节后移到左栏）共用；
/// 叶子节点通过 [onSelect] 打开内容，分组节点展开/收起。
/// [locked] 为 true 时（公开课程未订阅）章节显示为锁定状态，点击由
/// 调用方决定提示订阅。
class LessonCatalogList extends StatelessWidget {
  const LessonCatalogList({
    super.key,
    required this.catalogs,
    required this.onSelect,
    this.selectedId,
    this.locked = false,
    this.padding = const EdgeInsets.fromLTRB(8, 4, 8, 24),
  });

  final List<LessonCatalog> catalogs;
  final ValueChanged<LessonCatalog> onSelect;
  final String? selectedId;
  final bool locked;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      children: [
        for (final catalog in catalogs)
          LessonCatalogNode(
            node: catalog,
            onSelect: onSelect,
            selectedId: selectedId,
            locked: locked,
            depth: 0,
          ),
      ],
    );
  }
}

class LessonCatalogNode extends StatelessWidget {
  const LessonCatalogNode({
    super.key,
    required this.node,
    required this.onSelect,
    this.selectedId,
    this.locked = false,
    this.depth = 0,
  });

  final LessonCatalog node;
  final ValueChanged<LessonCatalog> onSelect;
  final String? selectedId;
  final bool locked;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final children = node.children;
    if (children.isEmpty) {
      final selected = node.id == selectedId;
      final iconColor = selected
          ? scheme.onSecondaryContainer
          : (locked ? scheme.outline : scheme.primary);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: ListTile(
          contentPadding: EdgeInsets.only(left: 16 + depth * 12.0, right: 12),
          leading: Icon(
            locked ? Icons.lock_outline : Icons.play_circle_outline,
            size: 18,
            color: iconColor,
          ),
          title: Text(
            node.title.isEmpty ? '未命名章节' : node.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: locked && !selected ? scheme.onSurfaceVariant : null,
            ),
          ),
          trailing: Icon(
            locked ? Icons.lock_outline : Icons.chevron_right,
            size: locked ? 16 : 18,
            color: selected
                ? scheme.onSecondaryContainer
                : scheme.onSurfaceVariant,
          ),
          selected: selected,
          selectedColor: scheme.onSecondaryContainer,
          selectedTileColor: scheme.secondaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          onTap: () => onSelect(node),
        ),
      );
    }
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: ValueKey<String>('lesson-catalog-${node.id}'),
        tilePadding: EdgeInsets.only(left: 16 + depth * 12.0, right: 12),
        childrenPadding: EdgeInsets.zero,
        leading: Icon(Icons.folder_outlined, size: 18, color: scheme.primary),
        title: Text(
          node.title.isEmpty ? '未命名分组' : node.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        children: [
          for (final child in children)
            LessonCatalogNode(
              node: child,
              onSelect: onSelect,
              selectedId: selectedId,
              locked: locked,
              depth: depth + 1,
            ),
        ],
      ),
    );
  }
}

/// 章节总数（只数叶子）。
int lessonLeafCount(List<LessonCatalog> nodes) {
  var count = 0;
  for (final node in nodes) {
    count += node.children.isEmpty ? 1 : lessonLeafCount(node.children);
  }
  return count;
}
