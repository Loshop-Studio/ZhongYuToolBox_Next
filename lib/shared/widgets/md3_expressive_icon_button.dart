import 'package:flutter/material.dart';

import '../../core/theme/app_motion.dart';

/// Material 3 Expressive 图标按钮。
///
/// 和 M3 基础 `IconButton` 的区别（对应 M3E 的 button / icon button 规范）：
/// - 容器用 tonal 配色（`secondaryContainer`），浮在 AppBar 上时也不加投影；
/// - 形状是 16dp 圆角方块（或带文字时的全圆角胶囊），比传统圆形更有体积感；
/// - 按压时用效果弹簧把缩放压到 0.92，松开回弹，而不是只做 ripple。
///
/// [label] 不为空且 [showLabel] 为 true 时渲染「图标 + 文字」的胶囊按钮，
/// 适合桌面端顶部操作；窄屏只显示图标（用 [tooltip] 兜底可访问性）。
class Md3ExpressiveIconButton extends StatefulWidget {
  const Md3ExpressiveIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.label,
    this.showLabel = false,
    this.toggled = false,
    this.enabled = true,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final String? label;
  final bool showLabel;

  /// 选中态：用 `primary` 容器强调（例如搜索按钮展开时）。
  final bool toggled;
  final bool enabled;

  @override
  State<Md3ExpressiveIconButton> createState() =>
      _Md3ExpressiveIconButtonState();
}

class _Md3ExpressiveIconButtonState extends State<Md3ExpressiveIconButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final labelled = widget.showLabel && (widget.label?.isNotEmpty ?? false);
    final background = widget.toggled
        ? scheme.primary
        : scheme.secondaryContainer;
    final foreground = widget.toggled
        ? scheme.onPrimary
        : scheme.onSecondaryContainer;
    final radius = labelled ? 999.0 : 16.0;

    final content = labelled
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: 18, color: foreground),
                const SizedBox(width: 8),
                Text(
                  widget.label!,
                  style: textTheme.labelLarge?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          )
        : SizedBox(
            width: 40,
            height: 40,
            child: Icon(widget.icon, size: 20, color: foreground),
          );

    return Tooltip(
      message: widget.tooltip,
      child: Listener(
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: AnimatedScale(
          scale: _pressed ? 0.92 : 1,
          duration: AppMotion.effectsDefaultDuration,
          curve: AppMotion.effectsDefaultCurve,
          child: Material(
            color: background,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.enabled ? widget.onPressed : null,
              child: Opacity(
                opacity: widget.enabled ? 1 : 0.38,
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
