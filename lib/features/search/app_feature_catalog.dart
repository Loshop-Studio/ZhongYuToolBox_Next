import 'dart:io';

import 'package:flutter/material.dart';

import 'global_search_models.dart';

/// 一个可搜索的 App 功能入口。
class AppFeatureEntry {
  const AppFeatureEntry({
    required this.label,
    required this.icon,
    required this.location,
    this.keywords = const <String>[],
    this.replace = false,
  });

  final String label;
  final IconData icon;

  /// go_router 地址。
  final String location;

  /// 别名 / 关键词，方便用「笔记」「课程」这类叫法也能搜到。
  final List<String> keywords;

  /// true 时用 `go`（切换底部 tab），false 时 `push`（压栈）。
  final bool replace;

  bool matches(String query) {
    if (query.isEmpty) return true;
    final lower = query.toLowerCase();
    if (label.toLowerCase().contains(lower)) return true;
    return keywords.any((keyword) => keyword.toLowerCase().contains(lower));
  }

  GlobalSearchResult toResult() => GlobalSearchResult(
    category: GlobalSearchCategory.feature,
    title: label,
    icon: icon,
    route: location,
    replace: replace,
  );
}

/// 「功能」分类的数据源，与主页的功能入口、设置页保持同步。
final List<AppFeatureEntry> appFeatureEntries = <AppFeatureEntry>[
  AppFeatureEntry(
    label: '资源',
    icon: Icons.folder_outlined,
    location: '/resources',
    keywords: ['文件', '资源库'],
    replace: true,
  ),
  AppFeatureEntry(
    label: '云笔记',
    icon: Icons.description_outlined,
    location: '/resources',
    keywords: ['笔记', '云笔记', '文件'],
    replace: true,
  ),
  AppFeatureEntry(
    label: '图库',
    icon: Icons.photo_library_outlined,
    location: '/resources?tab=gallery',
    keywords: ['图片', '照片', '相册', '截图'],
    replace: true,
  ),
  AppFeatureEntry(
    label: '测评',
    icon: Icons.assignment_outlined,
    location: '/assessment',
    keywords: ['作业', '考试', '任务'],
    replace: true,
  ),
  AppFeatureEntry(
    label: '主页',
    icon: Icons.home_outlined,
    location: '/home',
    keywords: ['首页', '个人中心'],
    replace: true,
  ),
  AppFeatureEntry(
    label: '学习',
    icon: Icons.menu_book_outlined,
    location: '/study',
    keywords: ['专栏', '文章', '收藏'],
    replace: true,
  ),
  AppFeatureEntry(
    label: '问答',
    icon: Icons.forum_outlined,
    location: '/qa',
    keywords: ['随身答', '问题', '提问', '答疑'],
    replace: true,
  ),
  AppFeatureEntry(
    label: '错题本',
    icon: Icons.fact_check_outlined,
    location: '/mistake',
    keywords: ['错题', '复习', '题目'],
  ),
  AppFeatureEntry(
    label: '选课',
    icon: Icons.school_outlined,
    location: '/course',
    keywords: ['课程', '优客畅学'],
  ),
  AppFeatureEntry(
    label: '教师分享',
    icon: Icons.cast_for_education_outlined,
    location: '/teacher-share',
    keywords: ['老师', '分享', '资料'],
  ),
  AppFeatureEntry(
    label: '消息中心',
    icon: Icons.notifications_outlined,
    location: '/messages',
    keywords: ['消息', '通知', '公告', '未读'],
  ),
  AppFeatureEntry(
    label: '设置',
    icon: Icons.settings_outlined,
    location: '/settings',
    keywords: ['偏好', '配置'],
  ),
  AppFeatureEntry(
    label: '账号管理',
    icon: Icons.manage_accounts_outlined,
    location: '/settings/accounts',
    keywords: ['账号', '切换', '用户', '登录'],
  ),
  AppFeatureEntry(
    label: '代理设置',
    icon: Icons.vpn_lock_outlined,
    location: '/settings/proxy',
    keywords: ['代理', 'proxy', '网络'],
  ),
  AppFeatureEntry(
    label: '网页设置',
    icon: Icons.language_outlined,
    location: '/settings/webview',
    keywords: ['网页', '浏览器', 'webview'],
  ),
  AppFeatureEntry(
    label: '显示与个性化',
    icon: Icons.palette_outlined,
    location: '/settings/display',
    keywords: ['主题', '颜色', '深色', '外观'],
  ),
  AppFeatureEntry(
    label: '插件管理',
    icon: Icons.extension_outlined,
    location: '/plugins',
    keywords: ['插件', '扩展', 'plugin'],
  ),
  AppFeatureEntry(
    label: '中育应用下载',
    icon: Icons.download_outlined,
    location: '/downloads',
    keywords: ['下载', '应用', '安装包', 'apk'],
  ),
  AppFeatureEntry(
    label: '网阅联考',
    icon: Icons.edit_note,
    location: '/net-read',
    keywords: ['网阅', '联考', '成绩'],
  ),
  AppFeatureEntry(
    label: '问卷调查',
    icon: Icons.ballot_outlined,
    location: '/questionnaire',
    keywords: ['问卷', '调查'],
  ),
  AppFeatureEntry(
    label: '领创',
    icon: Icons.cast_for_education_outlined,
    location: '/linspirer',
    keywords: ['领创', '设备', '应用', '管理员密码'],
  ),
  AppFeatureEntry(
    label: 'MCP 服务',
    icon: Icons.hub_outlined,
    location: '/mcp',
    keywords: ['mcp', 'ai', '工具'],
  ),
  AppFeatureEntry(
    label: '开发工具',
    icon: Icons.build_outlined,
    location: '/dev',
    keywords: ['开发', '调试', 'debug'],
  ),
  AppFeatureEntry(
    label: '修改密码',
    icon: Icons.lock_reset,
    location: '/change-password',
    keywords: ['密码', '账号安全'],
  ),
  AppFeatureEntry(
    label: '笔记搜索',
    icon: Icons.search,
    location: '/note-search',
    keywords: ['笔记搜索', '搜索笔记'],
  ),
  AppFeatureEntry(
    label: '笔记回收站',
    icon: Icons.delete_outline,
    location: '/note-recycle',
    keywords: ['回收站', '删除', '笔记'],
  ),
  if (Platform.isWindows)
    AppFeatureEntry(
      label: '笔记截图助手',
      icon: Icons.screenshot_monitor_outlined,
      location: '/screenshot-assistant',
      keywords: ['截图', '笔记'],
    ),
  AppFeatureEntry(
    label: '关于',
    icon: Icons.info_outline,
    location: '/about',
    keywords: ['版本', '更新', '关于我们'],
  ),
  AppFeatureEntry(
    label: '问题反馈',
    icon: Icons.feedback_outlined,
    location: '/feedback',
    keywords: ['反馈', '建议', '报错'],
  ),
];
