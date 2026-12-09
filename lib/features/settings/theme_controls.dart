import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import '../../core/theme/theme_prefs.dart';

/// 主题色预设：设置页与新手引导共用同一组颜色。
const List<Color> themeColorPresets = [
  ThemePrefs.defaultBlue,
  Color(0xFFC62828),
  Color(0xFFAD1457),
  Color(0xFF6A1B9A),
  Color(0xFF4527A0),
  Color(0xFF283593),
  Color(0xFF00897B),
  Color(0xFF2E7D32),
  Color(0xFFEF6C00),
  Color(0xFF5D4037),
  Color(0xFF37474F),
];

/// 弹出取色器，返回用户确认的颜色（取消返回 null）。
Future<Color?> showThemeColorPicker(BuildContext context, Color initial) async {
  Color pickerColor = initial;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('自定义主题色'),
      content: SingleChildScrollView(
        child: ColorPicker(
          pickerColor: pickerColor,
          onColorChanged: (c) => pickerColor = c,
          enableAlpha: false,
          labelTypes: const [ColorLabelType.hex],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('确定'),
        ),
      ],
    ),
  );
  return result == true ? pickerColor : null;
}

/// 单个明暗选项：迷你界面预览 + 名称，选中时用主题色描边。
class ThemeBrightnessChoice extends StatelessWidget {
  const ThemeBrightnessChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.scheme,
    required this.previews,
    required this.onTap,
  });

  final String label;
  final bool selected;

  /// 当前页面的配色，用于选中态的高亮。
  final ColorScheme scheme;

  /// 1 个（亮色/深色）或 2 个（跟随系统：亮 + 暗）预览配色。
  final List<ColorScheme> previews;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: selected
                ? scheme.secondaryContainer
                : scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? scheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      for (final preview in previews)
                        Expanded(child: ThemeSchemePreview(scheme: preview)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 20,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (selected) ...[
                      Icon(
                        Icons.check_circle,
                        size: 14,
                        color: scheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? scheme.onSecondaryContainer
                                  : scheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 迷你界面：一个主色圆点 + 三行示意文字条。
class ThemeSchemePreview extends StatelessWidget {
  const ThemeSchemePreview({super.key, required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: scheme.surface,
      padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _bar(scheme.onSurface.withValues(alpha: 0.85), 1),
                const SizedBox(height: 4),
                _bar(scheme.onSurfaceVariant.withValues(alpha: 0.55), 0.62),
                const SizedBox(height: 4),
                _bar(scheme.primary.withValues(alpha: 0.75), 0.82),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(Color color, double widthFactor) => FractionallySizedBox(
    alignment: Alignment.centerLeft,
    widthFactor: widthFactor,
    child: Container(
      height: 5,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
    ),
  );
}

/// 主题色圆点；选中时显示描边和对勾，自定义项未选中时显示「+」。
class ThemeColorSwatch extends StatelessWidget {
  const ThemeColorSwatch({
    super.key,
    required this.color,
    required this.onTap,
    this.selected = false,
    this.custom = false,
  });

  final Color color;
  final VoidCallback onTap;
  final bool selected;
  final bool custom;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 圆点底色可能很浅，图标颜色按底色亮度取反才看得清。
    final onColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: selected
              ? Border.all(color: theme.colorScheme.onSurface, width: 3)
              : null,
        ),
        child: selected
            ? Icon(Icons.check, color: onColor, size: 20)
            : custom
            ? Icon(Icons.add, color: onColor, size: 20)
            : null,
      ),
    );
  }
}

/// 只读的小色点（展示当前解析出的系统强调色）。
class ThemeColorDot extends StatelessWidget {
  const ThemeColorDot({super.key, required this.color, this.size = 16});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
      ),
    );
  }
}
