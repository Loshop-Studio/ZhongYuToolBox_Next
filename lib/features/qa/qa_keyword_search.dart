import 'package:flutter/material.dart';

import '../../shared/widgets/md3_search_field.dart';

/// Material 3 Expressive 风格的关键词搜索框。
///
/// 用于问答分类栏右侧（桌面端）和移动端搜索底部弹层，保持同一个视觉：
/// - tonal surface + 全圆角（StadiumBorder），无阴影；
/// - 前置搜索图标，输入后出现清除按钮；
/// - 键盘回车 / Search 键提交。
///
/// 具体样式由 [Md3SearchField] 提供，问答、学习等多个页面共用。
class QaKeywordSearchField extends StatelessWidget {
  const QaKeywordSearchField({
    super.key,
    required this.controller,
    required this.onSubmitted,
    required this.onClear,
    this.autoFocus = false,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final bool autoFocus;

  @override
  Widget build(BuildContext context) {
    return Md3SearchField(
      controller: controller,
      hintText: '搜索关键词',
      onSubmitted: onSubmitted,
      onClear: onClear,
      autoFocus: autoFocus,
    );
  }
}
