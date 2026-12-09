import 'package:flutter/material.dart';

/// 引导最后一页展示的功能卡片。
///
/// 只挑「主页 / 底部标签栏里真能找到」的入口，文案与现有页面保持一致，
/// 避免引导里承诺了不存在的东西。
class OobeFeature {
  const OobeFeature({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;
}

const List<OobeFeature> oobeFeatures = [
  OobeFeature(
    icon: Icons.description_outlined,
    title: '云笔记与图库',
    description: '在「资源」里看学校的云笔记、导出 PDF，图库收着所有截图。',
  ),
  OobeFeature(
    icon: Icons.assignment_outlined,
    title: '测评',
    description: '作业、考试、成绩与错题分析，待处理的有角标提醒。',
  ),
  OobeFeature(
    icon: Icons.menu_book_outlined,
    title: '优客畅学',
    description: '课程目录、章节内容与章节习题，手机上也能看。',
  ),
  OobeFeature(
    icon: Icons.forum_outlined,
    title: '随身答',
    description: '向老师提问、看图搜题，按分类整理自己的问题。',
  ),
  OobeFeature(
    icon: Icons.fact_check_outlined,
    title: '错题本',
    description: '自动收进来的错题按知识点复习，也能自己建错题集。',
  ),
  OobeFeature(
    icon: Icons.search,
    title: '全局搜索',
    description: '主页右上角或 Ctrl+F，一次搜遍笔记、错题、文章和功能。',
  ),
  OobeFeature(
    icon: Icons.hub_outlined,
    title: 'MCP 服务',
    description: '把本机资料接给 AI 客户端用；不想要可以一直关着。',
  ),
];
