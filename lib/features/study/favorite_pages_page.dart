import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'study_article_list.dart';
import 'study_article_source.dart';

/// 收藏夹里的文章。
///
/// 收藏接口不支持关键词，因此没有搜索框；列表主体与桌面端共用。
class FavoritePagesPage extends StatefulWidget {
  const FavoritePagesPage({
    super.key,
    required this.catalogId,
    required this.name,
  });

  final int catalogId;
  final String name;

  @override
  State<FavoritePagesPage> createState() => _FavoritePagesPageState();
}

class _FavoritePagesPageState extends State<FavoritePagesPage> {
  int _total = 0;
  final GlobalKey<StudyArticleListState> _listKey =
      GlobalKey<StudyArticleListState>();

  void _reload() {
    _listKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(
          widget.name.isEmpty ? '我的收藏' : widget.name,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            children: [
              if (_total > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '共 $_total 篇收藏',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: StudyArticleList(
                  key: _listKey,
                  source: FavoriteArticleSource(
                    catalogId: widget.catalogId,
                    name: widget.name,
                  ),
                  onTotalChanged: (total) {
                    if (total == _total || !mounted) return;
                    setState(() => _total = total);
                  },
                  onOpenArticle: (item) =>
                      context.push('/article/${item.pageId}'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
