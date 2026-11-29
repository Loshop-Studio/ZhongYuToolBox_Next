import 'package:flutter/material.dart';

import '../../core/theme/app_motion.dart';

/// Material 3 Expressive 搜索栏。
///
/// 问答、学习（专栏搜索 / 文章搜索）共用同一个视觉：
/// - tonal surface + 全圆角（[StadiumBorder]），无投影；
/// - 前置搜索图标，输入后出现清除按钮；
/// - 键盘回车 / Search 键提交，输入过程中可通过 [onChanged] 实时过滤。
class Md3SearchField extends StatelessWidget {
  const Md3SearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onSubmitted,
    this.onChanged,
    this.onClear,
    this.autoFocus = false,
    this.clearTooltip = '清除',
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final bool autoFocus;
  final String clearTooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return SearchBar(
          controller: controller,
          autoFocus: autoFocus,
          hintText: hintText,
          leading: Icon(Icons.search, color: scheme.onSurfaceVariant),
          trailing: [
            if (value.text.isNotEmpty && onClear != null)
              IconButton(
                tooltip: clearTooltip,
                onPressed: onClear,
                icon: const Icon(Icons.close),
              ),
          ],
          constraints: const BoxConstraints(minHeight: 48, maxHeight: 48),
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
          shadowColor: const WidgetStatePropertyAll(Colors.transparent),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          side: WidgetStatePropertyAll(
            BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.55)),
          ),
          shape: const WidgetStatePropertyAll(StadiumBorder()),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16),
          ),
          textStyle: WidgetStatePropertyAll(textTheme.bodyLarge),
          hintStyle: WidgetStatePropertyAll(
            textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
          ),
          textInputAction: TextInputAction.search,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        );
      },
    );
  }
}

/// 默认隐藏、按需展开的搜索区域。
///
/// 使用 M3E 的空间弹簧时长做高度 + 淡入淡出过渡；收起时保留高度收缩动画，
/// 不会让下方列表瞬间跳动。调用方只需切换 [visible]，并在展开时 focus 输入框
/// （[Md3SearchField.autoFocus]）。
class Md3SearchReveal extends StatelessWidget {
  const Md3SearchReveal({
    super.key,
    required this.visible,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 8),
  });

  final bool visible;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedSwitcher(
        duration: AppMotion.spatialDefaultDuration,
        switchInCurve: AppMotion.spatialDefaultCurve,
        switchOutCurve: AppMotion.effectsDefaultCurve,
        transitionBuilder: (child, animation) => SizeTransition(
          sizeFactor: animation,
          axisAlignment: -1,
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: visible
            ? Padding(
                key: const ValueKey<String>('md3-search-reveal-field'),
                padding: padding,
                child: child,
              )
            : const SizedBox(
                key: ValueKey<String>('md3-search-reveal-empty'),
                width: double.infinity,
              ),
      ),
    );
  }
}
