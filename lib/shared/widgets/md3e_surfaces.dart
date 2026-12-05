import 'package:flutter/material.dart';

/// Material 3 Expressive 的容器零件。
///
/// 统一约定（和 [AppTheme] 中「层次只由色调表面表达」一致）：
/// - 面板只用 `surfaceContainerLow` 这类色调表面，不加投影、不加描边；
/// - 圆角给到 26dp 这种 M3E 的大圆角，使面板看起来像一整块「瓷砖」；
/// - 组内条目之间不画分隔线，靠留白与图标容器区分，避免 M3 列表那种
///   一条条横线的老派排版；
/// - 图标一律放进 tonal 小方块（40dp / 圆角 14dp），比裸图标更有体积感。

/// 分组标题：`labelLarge` + 中等字重，左内边距比面板内容多 4dp。
class Md3eSectionTitle extends StatelessWidget {
  const Md3eSectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 8, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 圆角面板：可包任意内容（例如设置页的主题色选择区）。
class Md3ePanel extends StatelessWidget {
  const Md3ePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.onTap,
    this.margin = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final VoidCallback? onTap;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = Material(
      color: color ?? scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );
    if (margin == EdgeInsets.zero) return content;
    return Padding(padding: margin, child: content);
  }
}

/// 一组条目：可选标题 + 一块面板；条目按顺序铺在面板里，不画分隔线。
class Md3eSection extends StatelessWidget {
  const Md3eSection({
    super.key,
    this.title,
    required this.children,
    this.margin = const EdgeInsets.only(bottom: 20),
  });

  final String? title;
  final List<Widget> children;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final tiles = children.where((child) => child is! SizedBox).toList();
    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) Md3eSectionTitle(title!),
          Md3ePanel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < tiles.length; index++) ...[
                  if (index > 0) const SizedBox(height: 2),
                  tiles[index],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 标题 + 自定义面板：用于需要塞控件的分组（例如设置页的主题色选择区）。
class Md3eSectionCard extends StatelessWidget {
  const Md3eSectionCard({
    super.key,
    this.title,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.only(bottom: 20),
  });

  final String? title;
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) Md3eSectionTitle(title!),
          Md3ePanel(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// 40dp 的 tonal 图标块：M3E 里图标几乎都装在这种圆角方块里。
class Md3eIconBadge extends StatelessWidget {
  const Md3eIconBadge({
    super.key,
    required this.icon,
    this.tint,
    this.containerColor,
    this.size = 40,
  });

  final IconData icon;
  final Color? tint;
  final Color? containerColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = tint;
    final background =
        containerColor ??
        (accent == null
            ? scheme.surfaceContainerHighest
            : Color.alphaBlend(
                accent.withValues(alpha: 0.16),
                scheme.surfaceContainerLow,
              ));
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * 0.35),
      ),
      child: Icon(
        icon,
        size: size * 0.5,
        color: accent ?? scheme.onSurfaceVariant,
      ),
    );
  }
}

/// 列表条目：tonal 图标块 + 标题 / 副标题 + 尾部。
///
/// [tint] 不为空时图标块与图标都用它强调（例如危险操作用 `error`）。
class Md3eTile extends StatelessWidget {
  const Md3eTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.showChevron = false,
    this.tint,
    this.iconContainerColor,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;
  final Color? tint;
  final Color? iconContainerColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            Md3eIconBadge(
              icon: icon,
              tint: tint,
              containerColor: iconContainerColor,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null)
              Padding(padding: const EdgeInsets.only(left: 12), child: trailing)
            else if (showChevron)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 品牌页顶部的小胶囊标签（开发版 / 版本号之类）。
class Md3eTag extends StatelessWidget {
  const Md3eTag(
    this.label, {
    super.key,
    this.color,
    this.foreground,
    this.icon,
  });

  final String label;
  final Color? color;
  final Color? foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = color ?? scheme.secondaryContainer;
    final textColor = foreground ?? scheme.onSecondaryContainer;
    return Container(
      padding: EdgeInsets.fromLTRB(icon == null ? 10 : 8, 4, 10, 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: textColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
