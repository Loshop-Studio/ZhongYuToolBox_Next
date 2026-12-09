import 'package:flutter/material.dart';

import '../../core/theme/theme_prefs.dart';
import '../../shared/widgets/md3e_surfaces.dart';
import 'theme_controls.dart';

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
                child: ThemeBrightnessChoice(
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
                child: ThemeBrightnessChoice(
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
                child: ThemeBrightnessChoice(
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
                for (final color in themeColorPresets)
                  ThemeColorSwatch(
                    color: color,
                    selected: theme.customColor.toARGB32() == color.toARGB32(),
                    onTap: () => theme.setCustomColor(color),
                  ),
                ThemeColorSwatch(
                  color: theme.customColor,
                  custom: true,
                  selected: !themeColorPresets.any(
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
                  ThemeColorDot(color: theme.seedColor, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickCustomColor() async {
    final theme = _prefs;
    final picked = await showThemeColorPicker(context, theme.customColor);
    if (picked != null && mounted) {
      await theme.setCustomColor(picked);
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

