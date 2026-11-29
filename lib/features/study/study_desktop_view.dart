import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/plugins/plugin_models.dart';
import '../../core/theme/app_motion.dart';
import '../../core/web/webview_prefs.dart';
import '../../data/models/column.dart';
import '../../shared/widgets/master_detail_stage.dart';
import '../../shared/widgets/md3_search_field.dart';
import '../../shared/widgets/plugin_actions.dart';
import '../../shared/widgets/web_view_browser_button.dart';
import 'article_engagement_actions.dart';
import 'article_engagement_controller.dart';
import 'article_web_view.dart';
import 'study_article_list.dart';
import 'study_article_source.dart';
import 'study_source_list.dart';

/// 桌面端学习页：左栏选专栏 / 收藏夹，右栏看文章列表；
/// 选中文章后整组内容左移，左栏变成文章列表（带返回），右栏预览文章。
///
/// 两栏分界线支持鼠标拖动调整宽度。
///
/// 状态机：
/// - 未选内容源：左栏内容源 + 右栏占位；
/// - 已选内容源：[_articleSource] != null，右栏显示文章列表；
/// - 已选文章：[_article] != null，文章列表滑到左栏，右栏挂载 webview 预览。
class StudyDesktopView extends StatefulWidget {
  const StudyDesktopView({
    super.key,
    required this.source,
    required this.onSourceChanged,
    required this.topics,
    required this.favorites,
    required this.topicsLoading,
    required this.topicsError,
    required this.favoritesLoading,
    required this.favoritesError,
    required this.onReloadTopics,
    required this.onReloadFavorites,
    this.initialSplit = 0.5,
    this.onSplitChanged,
    this.articleSourceBuilder,
    this.previewBuilder,
    this.engagementBuilder,
    this.onEditFavorites,
  });

  final StudySourceKind source;
  final ValueChanged<StudySourceKind> onSourceChanged;

  final List<TopicSpecial> topics;
  final List<ColumnCatalog> favorites;
  final bool topicsLoading;
  final String? topicsError;
  final bool favoritesLoading;
  final String? favoritesError;
  final Future<void> Function() onReloadTopics;
  final Future<void> Function() onReloadFavorites;

  /// 左栏初始占比（0..1），拖动分界线时会被替换。
  final double initialSplit;

  /// 拖动后的左栏占比，外层可保存下来在重建时传回。
  final ValueChanged<double>? onSplitChanged;

  /// 可选：替换文章列表的数据源（测试 / 复用其他内容来源）。
  final StudyArticleSource Function(StudySourceKind kind, int id, String title)?
  articleSourceBuilder;

  /// 可选：替换右侧文章预览的实现（默认是内嵌 webview）。
  final Widget Function(int pageId, int colId, String colName)? previewBuilder;

  /// 可选：替换文章互动数据源（点赞 / 收藏 / 评论），测试或复用其它接口。
  final ArticleEngagementController Function(int pageId)? engagementBuilder;

  /// 打开「编辑收藏夹」弹层；为空时不显示收藏夹编辑按钮（测试 / 复用）。
  final VoidCallback? onEditFavorites;

  @override
  State<StudyDesktopView> createState() => _StudyDesktopViewState();
}

class _StudyDesktopViewState extends State<StudyDesktopView>
    with SingleTickerProviderStateMixin {
  final TextEditingController _sourceSearchController = TextEditingController();
  final TextEditingController _articleSearchController =
      TextEditingController();

  late final TabController _sourceTabController;
  late int _lastReportedSourceIndex;

  bool _sourceSearching = false;
  String _sourceKeyword = '';

  StudyArticleSource? _articleSource;
  StudyArticleItem? _article;
  ArticleEngagementController? _engagement;
  bool _articleSearching = false;
  String _articleKeyword = '';
  int _articleTotal = 0;

  @override
  void initState() {
    super.initState();
    _lastReportedSourceIndex = widget.source.index;
    _sourceTabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.source.index,
    );
    _sourceTabController.addListener(_onSourceTabChanged);
  }

  @override
  void didUpdateWidget(covariant StudyDesktopView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _clearSelection();
      _lastReportedSourceIndex = widget.source.index;
      if (_sourceTabController.index != widget.source.index) {
        _sourceTabController.animateTo(widget.source.index);
      }
    }
    if (!identical(oldWidget.favorites, widget.favorites)) {
      // 收藏夹被重命名 / 删除后，右栏正在用的内容源要跟着更新或收起。
      _syncFavoriteSource();
    }
  }

  /// 把当前内容源与最新的收藏夹列表对齐。
  void _syncFavoriteSource() {
    final source = _articleSource;
    if (source == null || source.kind != StudySourceKind.favorite) return;
    ColumnCatalog? match;
    for (final favorite in widget.favorites) {
      if (favorite.id == source.id) {
        match = favorite;
        break;
      }
    }
    if (match == null) {
      _clearSelection();
      return;
    }
    if (match.name != source.title) {
      _articleSource = FavoriteArticleSource(
        catalogId: match.id,
        name: match.name,
      );
    }
  }

  @override
  void dispose() {
    _sourceTabController.removeListener(_onSourceTabChanged);
    _sourceTabController.dispose();
    _sourceSearchController.dispose();
    _articleSearchController.dispose();
    _engagement?.dispose();
    super.dispose();
  }

  void _onSourceTabChanged() {
    final index = _sourceTabController.index;
    if (index == _lastReportedSourceIndex) return;
    _lastReportedSourceIndex = index;
    widget.onSourceChanged(
      index == 0 ? StudySourceKind.column : StudySourceKind.favorite,
    );
  }

  void _clearSelection() {
    _articleSource = null;
    _article = null;
    _clearEngagement();
    _articleTotal = 0;
    _articleSearching = false;
    _articleKeyword = '';
    _articleSearchController.clear();
    _sourceSearching = false;
    _sourceKeyword = '';
    _sourceSearchController.clear();
  }

  ArticleEngagementController _newEngagement(int pageId) {
    final controller =
        widget.engagementBuilder?.call(pageId) ??
        ArticleEngagementController(pageId: pageId);
    // 与右侧 webview 并行加载正文互动数据。
    controller.load();
    return controller;
  }

  void _clearEngagement() {
    _engagement?.dispose();
    _engagement = null;
  }

  void _openArticle(StudyArticleItem item) {
    if (_article?.pageId == item.pageId) return;
    final controller = _newEngagement(item.pageId);
    final previous = _engagement;
    setState(() {
      _article = item;
      _engagement = controller;
    });
    previous?.dispose();
  }

  /// 收起右侧预览（回到文章列表），同时释放互动数据。
  void _closePreview() {
    if (_article == null) return;
    final controller = _engagement;
    setState(() {
      _article = null;
      _engagement = null;
    });
    controller?.dispose();
  }

  Future<void> _openComments(int pageId) async {
    await context.push('/article/$pageId/comments');
    if (!mounted) return;
    // 评论页可能新增了评论，回来后刷新一次计数。
    _engagement?.load();
  }

  void _selectColumn(ColumnSummary column) {
    _selectSource(StudySourceKind.column, column.id, column.name);
  }

  void _selectCatalog(ColumnCatalog catalog) {
    _selectSource(StudySourceKind.favorite, catalog.id, catalog.name);
  }

  void _selectSource(StudySourceKind kind, int id, String title) {
    final source =
        widget.articleSourceBuilder?.call(kind, id, title) ??
        (kind == StudySourceKind.column
            ? ColumnArticleSource(colId: id, name: title)
            : FavoriteArticleSource(catalogId: id, name: title));
    // 点的是当前已选中的项：保留列表状态，只收起可能打开的预览。
    if (_articleSource?.identity == source.identity) {
      _closePreview();
      return;
    }
    _clearEngagement();
    setState(() {
      _articleSource = source;
      _article = null;
      _articleTotal = 0;
      _resetArticleSearch();
    });
  }

  void _resetArticleSearch() {
    _articleSearching = false;
    _articleKeyword = '';
    _articleSearchController.clear();
  }

  void _toggleSourceSearch() {
    setState(() {
      _sourceSearching = !_sourceSearching;
      if (!_sourceSearching) {
        _sourceKeyword = '';
        _sourceSearchController.clear();
        FocusManager.instance.primaryFocus?.unfocus();
      }
    });
  }

  void _toggleArticleSearch() {
    setState(() {
      _articleSearching = !_articleSearching;
      if (!_articleSearching) {
        _articleKeyword = '';
        _articleSearchController.clear();
        FocusManager.instance.primaryFocus?.unfocus();
      }
    });
  }

  void _clearSourceKeyword() {
    _sourceSearchController.clear();
    setState(() => _sourceKeyword = '');
  }

  void _clearArticleKeyword() {
    _articleSearchController.clear();
    setState(() => _articleKeyword = '');
  }

  void _applyArticleKeyword(String value) {
    final next = value.trim();
    if (next == _articleKeyword) return;
    setState(() => _articleKeyword = next);
  }

  @override
  Widget build(BuildContext context) {
    return MasterDetailStage(
      initialSplit: widget.initialSplit,
      onSplitChanged: widget.onSplitChanged,
      sourcePane: _buildSourcePane(context),
      listPane: _buildArticlePane(context),
      detailPane: _article == null ? null : _buildPreviewPane(context),
    );
  }

  Widget _buildSourcePane(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isColumn = widget.source == StudySourceKind.column;
    final selectedId =
        _articleSource != null && _articleSource!.kind == widget.source
        ? _articleSource!.id
        : null;

    return Column(
      children: [
        SizedBox(
          height: 56,
          child: Row(
            children: [
              Expanded(
                child: TabBar(
                  controller: _sourceTabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  dividerColor: Colors.transparent,
                  indicatorColor: scheme.primary,
                  indicatorWeight: 2.5,
                  indicatorSize: TabBarIndicatorSize.label,
                  labelColor: scheme.primary,
                  unselectedLabelColor: scheme.onSurfaceVariant,
                  labelStyle: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  unselectedLabelStyle: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: const [
                    Tab(text: '在线专栏'),
                    Tab(text: '我的收藏'),
                  ],
                ),
              ),
              if (isColumn) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: _sourceSearching ? '收起搜索' : '搜索专栏',
                  visualDensity: VisualDensity.compact,
                  onPressed: _toggleSourceSearch,
                  icon: Icon(
                    _sourceSearching ? Icons.search_off : Icons.search,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHigh,
                  ),
                ),
              ] else if (widget.onEditFavorites != null &&
                  !widget.favoritesLoading) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: '编辑收藏夹',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onEditFavorites,
                  icon: const Icon(Icons.edit_outlined),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHigh,
                  ),
                ),
              ],
              const SizedBox(width: 12),
            ],
          ),
        ),
        if (isColumn)
          Md3SearchReveal(
            visible: _sourceSearching,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Md3SearchField(
              controller: _sourceSearchController,
              hintText: '搜索专栏名称',
              autoFocus: true,
              onChanged: (value) => setState(() => _sourceKeyword = value),
              onSubmitted: (value) => setState(() => _sourceKeyword = value),
              onClear: _clearSourceKeyword,
            ),
          ),
        Expanded(
          child: isColumn
              ? StudyTopicsList(
                  topics: widget.topics,
                  keyword: _sourceKeyword,
                  selectedColumnId: selectedId,
                  loading: widget.topicsLoading,
                  error: widget.topicsError,
                  onSelect: _selectColumn,
                  onRetry: widget.onReloadTopics,
                  onRefresh: widget.onReloadTopics,
                )
              : StudyFavoritesList(
                  favorites: widget.favorites,
                  selectedCatalogId: selectedId,
                  loading: widget.favoritesLoading,
                  error: widget.favoritesError,
                  onSelect: _selectCatalog,
                  onRetry: widget.onReloadFavorites,
                  onRefresh: widget.onReloadFavorites,
                ),
        ),
      ],
    );
  }

  Widget _buildArticlePane(BuildContext context) {
    final source = _articleSource;
    return AnimatedSwitcher(
      duration: AppMotion.effectsDefaultDuration,
      switchInCurve: AppMotion.effectsDefaultCurve,
      switchOutCurve: AppMotion.effectsDefaultCurve,
      child: source == null
          ? _RightPlaceholder(
              key: const ValueKey<String>('study-placeholder'),
              source: widget.source,
            )
          : KeyedSubtree(
              key: ValueKey<String>('study-articles-${source.identity}'),
              child: _buildArticleContent(context, source),
            ),
    );
  }

  Widget _buildArticleContent(BuildContext context, StudyArticleSource source) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final hasArticle = _article != null;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 4),
          child: Row(
            children: [
              if (hasArticle) ...[
                IconButton.filledTonal(
                  tooltip: '返回文章列表',
                  onPressed: _closePreview,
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
                      source.title.isEmpty ? '文章列表' : source.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      // 固定保留一行高度，总篇数异步返回时列表不会跳动。
                      _articleTotal > 0 ? '共 $_articleTotal 篇' : ' ',
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (source.supportsSearch)
                IconButton.filledTonal(
                  tooltip: _articleSearching ? '收起搜索' : '搜索文章',
                  visualDensity: VisualDensity.compact,
                  onPressed: _toggleArticleSearch,
                  icon: Icon(
                    _articleSearching ? Icons.search_off : Icons.search,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHigh,
                  ),
                ),
            ],
          ),
        ),
        if (source.supportsSearch)
          Md3SearchReveal(
            visible: _articleSearching,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Md3SearchField(
              controller: _articleSearchController,
              hintText: '搜索专栏里的文章',
              autoFocus: true,
              onSubmitted: _applyArticleKeyword,
              onClear: _clearArticleKeyword,
            ),
          ),
        Expanded(
          child: StudyArticleList(
            key: ValueKey<String>(source.identity),
            source: source,
            keyword: _articleKeyword,
            selectedPageId: _article?.pageId,
            onTotalChanged: (total) {
              if (total == _articleTotal || !mounted) return;
              setState(() => _articleTotal = total);
            },
            onOpenArticle: _openArticle,
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewPane(BuildContext context) {
    final article = _article;
    if (article == null) return const SizedBox.shrink();
    final engagement = _engagement;
    final source = _articleSource;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final colId = source?.kind == StudySourceKind.column ? source!.id : 0;
    final colName = source?.title ?? '';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  article.title.isEmpty ? '文章预览' : article.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (engagement != null)
                ArticleEngagementActions(
                  controller: engagement,
                  onComment: () => _openComments(article.pageId),
                ),
              WebViewBrowserButton(
                target: WebViewBrowserTarget.article,
                visualDensity: VisualDensity.compact,
                onPressed: () => openArticleInBrowser(context, article.pageId),
              ),
              PluginActionButton(
                posId: PluginPositions.columnDetail,
                pageContext: {
                  'posId': PluginPositions.columnDetail,
                  'pageId': article.pageId,
                  'columnId': colId,
                  'columnName': colName,
                  'url': articleEntryUrl(article.pageId),
                },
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
              widget.previewBuilder?.call(article.pageId, colId, colName) ??
              ArticleWebView(
                key: ValueKey<int>(article.pageId),
                pageId: article.pageId,
                colId: colId,
                colName: colName,
              ),
        ),
      ],
    );
  }
}

/// 右栏还没有选中内容源时的占位。
class _RightPlaceholder extends StatelessWidget {
  const _RightPlaceholder({super.key, required this.source});

  final StudySourceKind source;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isColumn = source == StudySourceKind.column;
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
                isColumn
                    ? Icons.auto_stories_outlined
                    : Icons.bookmarks_outlined,
                size: 44,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              isColumn ? '从左侧选择一个专栏' : '从左侧选择一个收藏夹',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '文章列表会显示在这里，选中文章即可在右侧阅读',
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
