import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/plugins/plugin_models.dart';
import '../../core/web/webview_prefs.dart';
import '../../shared/widgets/plugin_actions.dart';
import '../../shared/widgets/web_view_browser_button.dart';
import 'article_engagement_actions.dart';
import 'article_engagement_controller.dart';
import 'article_web_view.dart';

/// 在线专栏文章：直接加载官方 Web 页面
/// `{webHost}/navPage.html?apiHost=...&apiToken=...`#/ArticlePage?id=xxx
///
/// 正文仍然由 webview 渲染，但官方顶栏 / 底栏由 JS 隐藏；标题、点赞、收藏、
/// 评论按钮改由 AppBar 接管。互动数据与 webview 并行请求。
///
/// webview 正文抽在 [ArticleWebView]，桌面端学习页的右侧预览栏复用它。
class ArticlePage extends StatefulWidget {
  const ArticlePage({
    super.key,
    required this.pageId,
    this.colId = 0,
    this.colName = '',
  });

  final int pageId;
  final int colId;
  final String colName;

  @override
  State<ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends State<ArticlePage> {
  late final ArticleEngagementController _engagement;

  @override
  void initState() {
    super.initState();
    _engagement = ArticleEngagementController(pageId: widget.pageId);
    // 与 webview 并行拉取文章互动数据（点赞 / 收藏 / 评论数）。
    _engagement.load();
  }

  @override
  void dispose() {
    _engagement.dispose();
    super.dispose();
  }

  Future<void> _openComments() async {
    await context.push('/article/${widget.pageId}/comments');
    if (!mounted) return;
    // 评论页可能新增了评论，回来后刷新一次计数。
    _engagement.load();
  }

  @override
  Widget build(BuildContext context) {
    final url = articleEntryUrl(widget.pageId);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: ListenableBuilder(
          listenable: _engagement,
          builder: (context, _) => Text(
            _engagement.title.isEmpty ? '文章详情' : _engagement.title,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        actions: [
          ArticleEngagementActions(
            controller: _engagement,
            onComment: _openComments,
          ),
          WebViewBrowserButton(
            target: WebViewBrowserTarget.article,
            onPressed: () => openArticleInBrowser(context, widget.pageId),
          ),
          PluginActionButton(
            posId: PluginPositions.columnDetail,
            pageContext: {
              'posId': PluginPositions.columnDetail,
              'pageId': widget.pageId,
              'columnId': widget.colId,
              'columnName': widget.colName,
              'url': url,
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ArticleWebView(
        pageId: widget.pageId,
        colId: widget.colId,
        colName: widget.colName,
      ),
    );
  }
}
