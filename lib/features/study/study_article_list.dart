import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/util/formatters.dart';
import '../../shared/widgets/common.dart';
import 'study_article_source.dart';

/// 专栏 / 收藏夹里的文章列表。
///
/// 移动端整页和桌面端右栏（选中文章后移到左栏）共用：
/// - 分页懒加载 + 下拉刷新；
/// - 空态区分「还没有文章」和「搜索无结果」；
/// - 通过 [selectedPageId] 支持桌面端的选中高亮。
class StudyArticleList extends StatefulWidget {
  const StudyArticleList({
    super.key,
    required this.source,
    this.keyword = '',
    this.selectedPageId,
    this.onOpenArticle,
    this.onTotalChanged,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 24),
  });

  final StudyArticleSource source;

  /// 服务端关键词（仅专栏支持）。
  final String keyword;

  final int? selectedPageId;
  final ValueChanged<StudyArticleItem>? onOpenArticle;
  final ValueChanged<int>? onTotalChanged;
  final EdgeInsets padding;

  @override
  State<StudyArticleList> createState() => StudyArticleListState();
}

/// 公开 State，方便外层（如收藏页的刷新按钮）触发重新加载。
class StudyArticleListState extends State<StudyArticleList> {
  final ScrollController _controller = ScrollController();
  final List<StudyArticleItem> _items = <StudyArticleItem>[];

  /// 本次会话里已打开过的文章：服务端 isRead 更新前先本地去掉未读红点，
  /// 返回列表或重新加载时都不会再冒出来。
  final Set<int> _locallyRead = <int>{};

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    _fetchFirst();
  }

  @override
  void didUpdateWidget(covariant StudyArticleList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source.identity != widget.source.identity ||
        oldWidget.keyword != widget.keyword) {
      // didUpdateWidget 期间不能 setState，这里直接改状态，随本次 rebuild 生效。
      _prepareReload();
      _fetchFirst();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    if (_controller.position.pixels >=
        _controller.position.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  /// 外部主动刷新（回到顶部，保留当前关键词）。
  Future<void> reload() async {
    setState(_prepareReload);
    await _fetchFirst();
  }

  void _prepareReload() {
    _loading = true;
    _loadingMore = false;
    _error = null;
    _hasMore = true;
    _items.clear();
    // 状态先切到 loading，再回顶：jumpTo 会同步触发 _onScroll，
    // 此时 _loading 为 true，不会误触发 loadMore。
    if (_controller.hasClients) _controller.jumpTo(0);
  }

  Future<void> _fetchFirst() async {
    final requestId = ++_requestId;
    try {
      final result = await widget.source.load(keyword: widget.keyword);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _items.addAll(result.items);
        _hasMore = result.items.isNotEmpty && _items.length < result.total;
        _loading = false;
      });
      widget.onTotalChanged?.call(result.total);
    } catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final requestId = _requestId;
    setState(() => _loadingMore = true);
    try {
      final result = await widget.source.load(
        keyword: widget.keyword,
        skipCount: _items.length,
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _items.addAll(result.items);
        _hasMore = result.items.isNotEmpty && _items.length < result.total;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingView(text: '正在加载文章…');
    if (_error != null) return ErrorView(message: _error!, onRetry: reload);
    if (_items.isEmpty) {
      return EmptyView(
        icon: widget.keyword.trim().isEmpty
            ? Icons.article_outlined
            : Icons.search_off,
        text: widget.keyword.trim().isEmpty ? '这里还没有文章' : '没有匹配的文章',
      );
    }
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView.separated(
        controller: _controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: widget.padding,
        itemCount: _items.length + (_loadingMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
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
          final item = _items[index];
          final read = item.isRead || _locallyRead.contains(item.pageId);
          return StudyArticleTile(
            item: item,
            read: read,
            selected: item.pageId == widget.selectedPageId,
            onTap: () {
              if (!read) {
                setState(() => _locallyRead.add(item.pageId));
              }
              widget.onOpenArticle?.call(item);
            },
          );
        },
      ),
    );
  }
}

/// 文章条目：M3E 圆角色调卡片，选中时用 secondaryContainer 高亮。
class StudyArticleTile extends StatelessWidget {
  const StudyArticleTile({
    super.key,
    required this.item,
    required this.onTap,
    this.read,
    this.selected = false,
  });

  final StudyArticleItem item;
  final VoidCallback onTap;

  /// 是否已读；为空时回退到 [StudyArticleItem.isRead]。
  final bool? read;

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

    return Material(
      color: selected ? scheme.secondaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.isTop) ...[
                    const _Tag(text: '置顶'),
                    const SizedBox(width: 8),
                  ],
                  if (!(read ?? item.isRead) && !item.isFavorite) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Icon(Icons.circle, size: 8, color: scheme.error),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      item.title.isEmpty ? '未命名文章' : item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: foreground,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: secondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.schedule_outlined, size: 13, color: secondary),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      formatDateTime(item.time, pattern: 'yyyy-MM-dd'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(color: secondary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.visibility_outlined, size: 13, color: secondary),
                  const SizedBox(width: 3),
                  Text(
                    '${item.hits}',
                    style: textTheme.labelSmall?.copyWith(color: secondary),
                  ),
                  const SizedBox(width: 10),
                  Icon(Icons.star_border, size: 13, color: secondary),
                  const SizedBox(width: 3),
                  Text(
                    '${item.stars}',
                    style: textTheme.labelSmall?.copyWith(color: secondary),
                  ),
                  if (item.isFavorite) ...[
                    const SizedBox(width: 10),
                    Icon(Icons.bookmark_outline, size: 13, color: secondary),
                    const SizedBox(width: 3),
                    Text(
                      '${item.collects}',
                      style: textTheme.labelSmall?.copyWith(color: secondary),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
