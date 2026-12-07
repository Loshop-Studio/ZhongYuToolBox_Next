import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// 全局搜索的结果分组。
///
/// 顺序即界面上的展示顺序（「功能」最前，越靠后越“深”）。
enum GlobalSearchCategory {
  feature('功能', Icons.widgets_outlined),
  column('专栏', Icons.folder_special_outlined),
  article('文章', Icons.article_outlined),
  note('笔记', Icons.description_outlined),
  mistake('错题', Icons.fact_check_outlined),
  quoraSession('随身答问题', Icons.forum_outlined),
  quoraCatalog('随身答分类', Icons.label_outline),
  exam('测评', Icons.assignment_outlined),
  lessonCourse('优客畅学课程', Icons.menu_book_outlined),
  lessonArticle('优客畅学文章', Icons.auto_stories_outlined),
  columnFavorite('专栏收藏夹', Icons.star_outline_rounded),
  teacherShare('教师分享', Icons.cast_for_education_outlined),
  linspirerApp('领创应用', Icons.apps_outlined);

  const GlobalSearchCategory(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// 一条搜索结果。
///
/// 打开方式二选一：
/// - [route]：跳转到路由（[replace] 为 true 时用 `go`，适合切换底部 tab）；
/// - [open]：需要上下文的自定义打开逻辑（例如教师分享里的 office 文件预览）。
class GlobalSearchResult {
  const GlobalSearchResult({
    required this.category,
    required this.title,
    this.subtitle = '',
    this.icon,
    this.route,
    this.replace = false,
    this.open,
  });

  final GlobalSearchCategory category;
  final String title;
  final String subtitle;
  final IconData? icon;
  final String? route;
  final bool replace;
  final FutureOr<void> Function(BuildContext context)? open;

  /// 执行跳转。调用方传入的 context 必须能拿到 go_router（通常是根 Navigator 的 context）。
  Future<void> activate(BuildContext context) async {
    final action = open;
    if (action != null) {
      await action(context);
      return;
    }
    final location = route;
    if (location == null) return;
    if (replace) {
      context.go(location);
    } else {
      await context.push(location);
    }
  }
}

/// 把用户输入规范化成用于匹配的形式（忽略大小写与首尾空白）。
String normalizeSearchText(String value) => value.trim().toLowerCase();

/// 匹配到的名字是否包含关键词（大小写不敏感）。
bool matchesSearchQuery(String value, String query) {
  if (query.isEmpty) return true;
  return value.toLowerCase().contains(query);
}
