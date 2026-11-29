import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../shared/widgets/md3_search_field.dart';
import 'study_article_list.dart';
import 'study_article_source.dart';

/// 某个专栏下的文章列表（支持专栏内搜索）。
///
/// 搜索框默认隐藏，点右上角搜索按钮才展开；列表主体与桌面端右栏共用。
class ColumnPagesPage extends StatefulWidget {
  const ColumnPagesPage({super.key, required this.colId, required this.name});

  final int colId;
  final String name;

  @override
  State<ColumnPagesPage> createState() => _ColumnPagesPageState();
}

class _ColumnPagesPageState extends State<ColumnPagesPage> {
  final TextEditingController _searchController = TextEditingController();

  bool _searching = false;
  String _keyword = '';
  int _total = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _keyword = '';
        _searchController.clear();
        FocusManager.instance.primaryFocus?.unfocus();
      }
    });
  }

  void _applyKeyword(String value) {
    final next = value.trim();
    if (next == _keyword) return;
    setState(() => _keyword = next);
  }

  void _clearKeyword() {
    _searchController.clear();
    setState(() => _keyword = '');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(
          widget.name.isEmpty ? '专栏' : widget.name,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: _searching ? '收起搜索' : '搜索文章',
            icon: Icon(_searching ? Icons.search_off : Icons.search),
            onPressed: _toggleSearch,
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
              Md3SearchReveal(
                visible: _searching,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Md3SearchField(
                  controller: _searchController,
                  hintText: '搜索专栏里的文章',
                  autoFocus: true,
                  onSubmitted: _applyKeyword,
                  onClear: _clearKeyword,
                ),
              ),
              if (_total > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '共 $_total 篇',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: StudyArticleList(
                  source: ColumnArticleSource(
                    colId: widget.colId,
                    name: widget.name,
                  ),
                  keyword: _keyword,
                  onTotalChanged: (total) {
                    if (total == _total || !mounted) return;
                    setState(() => _total = total);
                  },
                  onOpenArticle: (item) => context.push(
                    '/article/${item.pageId}?colId=${widget.colId}'
                    '&colName=${Uri.encodeQueryComponent(widget.name)}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
