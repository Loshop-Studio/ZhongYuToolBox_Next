import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import '../../core/theme/theme_prefs.dart';
import '../../shared/widgets/md3e_surfaces.dart';

/// 显示与个性化：明暗主题（跟随系统 / 亮色 / 深色）与主题色。
///
/// 设置页只留一个入口，具体选项全部收在这一页，避免设置首页越堆越长。
class DisplayPersonalizationPage extends StatefulWidget {
  const DisplayPersonalizationPage({super.key, this.prefs});

  /// 测试用；默认使用全局 [ThemePrefs.instance]。
  final ThemePrefs? prefs;

  @override
  State<DisplayPersonalizationPage> createState() =>
      _DisplayPersonalizationPageState();
}

class _DisplayPersonalizationPageState
    extends State<DisplayPersonalizationPage> {
  ThemePrefs get _prefs => widget.prefs ?? ThemePrefs.instance;

  static const List<Color> _presets = [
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

  @override
  void initState() {
    super.initState();
    _prefs.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    _prefs.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('显示与个性化'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              _buildBrightnessSection(),
              _buildColorSection(),
              _buildPreviewSection(),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- 明暗主题

  Widget _buildBrightnessSection() {
    final theme = _prefs;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Md3eSectionCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            icon: Icons.brightness_6_outlined,
            title: '主题',
            subtitle: '选择「深色」「亮色」；跟随系统时随系统设置自动切换',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _ThemeChoice(
                  label: '跟随系统',
                  selected:
                      theme.brightnessMode == ThemeBrightnessMode.system,
                  scheme: scheme,
                  previews: [
                    _schemeFor(Brightness.light),
                    _schemeFor(Brightness.dark),
                  ],
                  onTap: () =>
                      theme.setBrightnessMode(ThemeBrightnessMode.system),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ThemeChoice(
                  label: '亮色',
                  selected: theme.brightnessMode == ThemeBrightnessMode.light,
                  scheme: scheme,
                  previews: [_schemeFor(Brightness.light)],
                  onTap: () =>
                      theme.setBrightnessMode(ThemeBrightnessMode.light),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ThemeChoice(
                  label: '深色',
                  selected: theme.brightnessMode == ThemeBrightnessMode.dark,
                  scheme: scheme,
                  previews: [_schemeFor(Brightness.dark)],
                  onTap: () =>
                      theme.setBrightnessMode(ThemeBrightnessMode.dark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            theme.brightnessMode == ThemeBrightnessMode.system
                ? '当前跟随系统，系统为'
                      '${MediaQuery.platformBrightnessOf(context) == Brightness.dark ? '深色' : '亮色'}'
                      '模式'
                : '当前固定为${theme.brightnessLabel}模式，不随系统切换',
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  /// 用当前主题色派生指定亮度的配色，供预览卡片使用。
  ColorScheme _schemeFor(Brightness brightness) => ColorScheme.fromSeed(
    seedColor: _prefs.seedColor,
    brightness: brightness,
  );

  // ------------------------------------------------------------------ 主题色

  Widget _buildColorSection() {
    final theme = _prefs;
    final scheme = Theme.of(context).colorScheme;
    return Md3eSectionCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            icon: Icons.palette_outlined,
            title: '主题色',
            subtitle: '默认跟随系统强调色，读不到时回退蓝色',
          ),
          const SizedBox(height: 16),
          SegmentedButton<ThemeColorMode>(
            segments: const [
              ButtonSegment<ThemeColorMode>(
                value: ThemeColorMode.system,
                label: Text('跟随系统'),
                icon: Icon(Icons.auto_awesome_outlined, size: 18),
              ),
              ButtonSegment<ThemeColorMode>(
                value: ThemeColorMode.custom,
                label: Text('自定义'),
                icon: Icon(Icons.tune, size: 18),
              ),
            ],
            selected: {theme.mode},
            showSelectedIcon: false,
            onSelectionChanged: (selected) => theme.setMode(selected.first),
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              shape: WidgetStatePropertyAll<OutlinedBorder>(StadiumBorder()),
            ),
          ),
          if (theme.mode == ThemeColorMode.custom) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final color in _presets)
                  _ColorSwatch(
                    color: color,
                    selected: theme.customColor.toARGB32() == color.toARGB32(),
                    onTap: () => theme.setCustomColor(color),
                  ),
                _ColorSwatch(
                  color: theme.customColor,
                  custom: true,
                  selected: !_presets.any(
                    (c) => c.toARGB32() == theme.customColor.toARGB32(),
                  ),
                  onTap: _pickCustomColor,
                ),
              ],
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Text(
                    '系统强调色',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _ColorDot(color: theme.seedColor, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickCustomColor() async {
    final theme = _prefs;
    Color pickerColor = theme.customColor;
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
    if (result == true && mounted) {
      await theme.setCustomColor(pickerColor);
    }
  }

  // -------------------------------------------------------------------- 预览

  Widget _buildPreviewSection() {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Md3eSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            icon: Icons.tune,
            title: '预览',
            subtitle: '主题色与明暗会作用到整个界面，包括导航、卡片和按钮',
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Md3eIconBadge(
                  icon: Icons.school_outlined,
                  containerColor: scheme.primaryContainer,
                  tint: scheme.onPrimaryContainer,
                  size: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '示例卡片',
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '标题、正文与图标都跟随主题',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () {},
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('按钮'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.tonal(
                onPressed: () {},
                child: const Text('色调按钮'),
              ),
              OutlinedButton(onPressed: () {}, child: const Text('描边按钮')),
              TextButton(onPressed: () {}, child: const Text('文字按钮')),
            ],
          ),
        ],
      ),
    );
  }
}

/// 分组里的小标题：图标 + 标题 + 说明。
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Md3eIconBadge(
          icon: icon,
          containerColor: scheme.secondaryContainer,
          tint: scheme.onSecondaryContainer,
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
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 单个明暗选项：迷你界面预览 + 名称，选中时用主题色描边。
class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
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
                        Expanded(child: _SchemePreview(scheme: preview)),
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
class _SchemePreview extends StatelessWidget {
  const _SchemePreview({required this.scheme});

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
class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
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
class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color, this.size = 16});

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
