import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/app_config.dart';
import '../../core/storage/session_manager.dart';
import '../../core/theme/theme_prefs.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/md3e_shapes.dart';
import '../../shared/widgets/md3e_surfaces.dart';
import '../settings/theme_controls.dart';
import 'oobe_agreement.dart';
import 'oobe_features.dart';
import 'oobe_shapes.dart';

/// 第 1 步：你好。
class OobeWelcomeStep extends StatelessWidget {
  const OobeWelcomeStep({super.key, this.viewHeight = 720});

  /// PageView 这层的高度，用来缩放 M3E 底纹（矮窗口优先保证文案完整）。
  final double viewHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // 底纹按可用高度缩放：矮屏（如 320×640）也要让下面的文案和标签露出来。
    final hero = (viewHeight * 0.45).clamp(160.0, 296.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // M3E 的形状家族底纹 + logo 贴纸，和「关于」页同一个视觉语言。
        SizedBox(
          height: hero + 8,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Md3eExpressiveBackdrop(diameter: hero * 0.97),
              Md3eLogoBadge(size: hero * 0.35),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '你好',
          textAlign: TextAlign.center,
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '欢迎使用${AppConfig.brandName}',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Md3eTag(
              'v${AppConfig.effectiveVersion}',
              icon: Icons.tag,
              color: scheme.surfaceContainerHighest,
              foreground: scheme.onSurfaceVariant,
            ),
            if (AppConfig.isDev)
              Md3eTag(
                '开发版',
                color: scheme.tertiaryContainer,
                foreground: scheme.onTertiaryContainer,
              ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          '中育Toolbox是由 Loshop Studio 开发的第三方中育深学系统客户端，'
          '优化了官方客户端中的部分问题，并提供了诸多便捷功能。',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.75,
          ),
        ),
      ],
    );
  }
}

/// 第 2 步：同意用户协议。唯一不可跳过的一步。
class OobeAgreementStep extends StatelessWidget {
  const OobeAgreementStep({
    super.key,
    required this.document,
    required this.loading,
    required this.error,
    required this.agreed,
    required this.onToggle,
    required this.onOpenFull,
    required this.onReload,
  });

  final AgreementDocument? document;
  final bool loading;
  final String? error;
  final bool agreed;
  final ValueChanged<bool> onToggle;
  final VoidCallback onOpenFull;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final doc = document;
    final version = doc == null ? '' : '（v${doc.version}）';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepHead(
          icon: Icons.verified_user_outlined,
          title: '请阅读并同意用户协议',
          subtitle: '这是使用${AppConfig.brandName}的前提，'
              '如不同意，将无法使用本软件功能。',
        ),
        const SizedBox(height: 20),
        ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Container(
            height: 232,
            color: scheme.surfaceContainerLow,
            child: Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.zero,
                    child: doc == null
                        ? SizedBox(
                            height: 232,
                            child: Center(
                              child: loading
                                  ? const CircularProgressIndicator()
                                  : Text(
                                      error ?? '协议读取失败',
                                      style: TextStyle(color: scheme.error),
                                    ),
                            ),
                          )
                        : AgreementBody(
                            document: doc,
                            maxSections: 2,
                            compactMeta: true,
                            padding: const EdgeInsets.fromLTRB(18, 18, 18, 64),
                          ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    ignoring: doc == null,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 30, 12, 12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            scheme.surfaceContainerLow.withValues(alpha: 0),
                            scheme.surfaceContainerLow,
                            scheme.surfaceContainerLow,
                          ],
                          stops: const [0, 0.45, 1],
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TextButton.icon(
                            onPressed: doc == null
                                ? (loading ? null : onReload)
                                : onOpenFull,
                            icon: const Icon(Icons.open_in_new, size: 16),
                            label: Text(loading ? '正在读取…' : '查看完整协议'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: agreed ? scheme.secondaryContainer : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onToggle(!agreed),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
              child: Row(
                children: [
                  Checkbox(
                    value: agreed,
                    onChanged: (value) => onToggle(value ?? false),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '我已阅读并同意《${doc?.title ?? '中育Toolbox 客户端安装协议'}》$version',
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.5,
                        color: agreed
                            ? scheme.onSecondaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          agreed ? '点下方「同意并继续」进入下一步。' : '勾选后才能继续；不同意无法使用本软件。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: agreed ? scheme.onSurfaceVariant : scheme.error,
          ),
        ),
      ],
    );
  }
}

/// 第 3 步：加入交流群（可选）。
class OobeQqStep extends StatelessWidget {
  const OobeQqStep({super.key});

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(
      const ClipboardData(text: AppConfig.supportQqGroup),
    );
    if (context.mounted) showToast(context, '群号已复制：${AppConfig.supportQqGroup}');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepHead(
          icon: Icons.groups_outlined,
          title: '加入交流群',
          subtitle: '更新通知、问题反馈、内测版本都先在群里发；遇到用不了的情况也是群里回得最快。',
        ),
        const SizedBox(height: 20),
        Md3ePanel(
          color: scheme.primaryContainer,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'QQ 群号',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onPrimaryContainer.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: 6),
              SelectableText(
                AppConfig.supportQqGroup,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: () => _copy(context),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    icon: const Icon(Icons.content_copy, size: 18),
                    label: const Text('复制群号'),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '在 QQ 里搜索群号即可加入',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Icon(
              Icons.info_outline,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '不加群也能正常使用，之后随时可以在「设置 → 问题反馈」里找到群号。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 第 4 步：添加账号（可「暂不」）。
class OobeAccountStep extends StatelessWidget {
  const OobeAccountStep({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListenableBuilder(
      listenable: SessionManager.instance,
      builder: (context, _) {
        final session = SessionManager.instance;
        final account = session.currentAccount;
        final loggedIn = session.isLoggedIn && account != null;
        final detail = loggedIn
            ? [
                if (session.schoolLabel.isNotEmpty) session.schoolLabel,
                if (session.session.userName.isNotEmpty)
                  session.session.userName,
              ].join(' · ')
            : '还没有添加账号';

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _StepHead(
              icon: Icons.person_add_alt_1_outlined,
              title: '添加你的学校账号',
              subtitle: '选学校 → 填账号密码。账号密码只用本机数据目录保存，用于下次打开自动登录。',
            ),
            const SizedBox(height: 20),
            Md3ePanel(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              color: loggedIn
                  ? scheme.secondaryContainer
                  : scheme.surfaceContainerLow,
              child: Row(
                children: [
                  Md3eIconBadge(
                    icon: loggedIn
                        ? Icons.verified_user_outlined
                        : Icons.person_add_alt_1_outlined,
                    size: 44,
                    tint: loggedIn ? scheme.onSecondaryContainer : scheme.primary,
                    containerColor: loggedIn
                        ? Color.alphaBlend(
                            scheme.onSecondaryContainer.withValues(alpha: 0.12),
                            scheme.secondaryContainer,
                          )
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loggedIn ? session.displayName : '未添加账号',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: loggedIn
                                ? scheme.onSecondaryContainer
                                : scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: loggedIn
                                ? scheme.onSecondaryContainer.withValues(
                                    alpha: 0.78,
                                  )
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (loggedIn) const Md3eTag('已添加'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              loggedIn
                  ? '账号已就绪，可以直接下一步；也可以在「设置 → 账号管理」里随时切换。'
                  : '点下方「添加账号」开始。没装好网络或暂时不想加？点「暂不」先看看客户端，'
                        '之后在登录页还能加。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 18),
            _InfoLine(
              icon: Icons.lock_outline,
              text: '账号由学校服务端校验，本工具不会把它上传到别处',
            ),
            const SizedBox(height: 10),
            _InfoLine(
              icon: Icons.phone_iphone,
              text: '密码只写在本机数据目录，可在「设置 → 账号管理」里删除',
            ),
            const SizedBox(height: 10),
            _InfoLine(
              icon: Icons.swap_horiz,
              text: '支持多个学校账号，切换账号不会清掉笔记与错题',
            ),
          ],
        );
      },
    );
  }
}

/// 账号步骤里的一行小说明。
class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 16, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

/// 第 5 步：个性化主题（改了立刻生效）。
class OobeThemeStep extends StatelessWidget {
  const OobeThemeStep({super.key, this.prefs});

  /// 测试用；默认使用全局 [ThemePrefs.instance]。
  final ThemePrefs? prefs;

  ThemePrefs get _themePrefs => prefs ?? ThemePrefs.instance;

  ColorScheme _schemeFor(ThemePrefs prefs, Brightness brightness) =>
      ColorScheme.fromSeed(
        seedColor: prefs.seedColor,
        brightness: brightness,
      );

  Future<void> _pickCustom(BuildContext context, ThemePrefs prefs) async {
    final picked = await showThemeColorPicker(context, prefs.customColor);
    if (picked == null) return;
    await prefs.setMode(ThemeColorMode.custom);
    await prefs.setCustomColor(picked);
  }

  Future<void> _selectPreset(ThemePrefs prefs, Color color) async {
    await prefs.setMode(ThemeColorMode.custom);
    await prefs.setCustomColor(color);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final prefs = _themePrefs;

    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) {
        final custom = prefs.mode == ThemeColorMode.custom;
        final current = prefs.customColor;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _StepHead(
              icon: Icons.palette_outlined,
              title: '挑一个顺眼的主题',
              subtitle: '改完立刻生效，之后可以在「设置 → 显示与个性化」里再调。',
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: ThemeBrightnessChoice(
                    label: '跟随系统',
                    selected:
                        prefs.brightnessMode == ThemeBrightnessMode.system,
                    scheme: scheme,
                    previews: [
                      _schemeFor(prefs, Brightness.light),
                      _schemeFor(prefs, Brightness.dark),
                    ],
                    onTap: () =>
                        prefs.setBrightnessMode(ThemeBrightnessMode.system),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ThemeBrightnessChoice(
                    label: '亮色',
                    selected:
                        prefs.brightnessMode == ThemeBrightnessMode.light,
                    scheme: scheme,
                    previews: [_schemeFor(prefs, Brightness.light)],
                    onTap: () =>
                        prefs.setBrightnessMode(ThemeBrightnessMode.light),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ThemeBrightnessChoice(
                    label: '深色',
                    selected: prefs.brightnessMode == ThemeBrightnessMode.dark,
                    scheme: scheme,
                    previews: [_schemeFor(prefs, Brightness.dark)],
                    onTap: () =>
                        prefs.setBrightnessMode(ThemeBrightnessMode.dark),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              '主题色',
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final color in themeColorPresets)
                  ThemeColorSwatch(
                    color: color,
                    selected: custom && current.toARGB32() == color.toARGB32(),
                    onTap: () => _selectPreset(prefs, color),
                  ),
                ThemeColorSwatch(
                  color: current,
                  custom: true,
                  selected: custom &&
                      !themeColorPresets.any(
                        (c) => c.toARGB32() == current.toARGB32(),
                      ),
                  onTap: () => _pickCustom(context, prefs),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Md3ePanel(
              color: scheme.surfaceContainerLow,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                children: [
                  Md3eIconBadge(
                    icon: Icons.school_outlined,
                    size: 40,
                    containerColor: scheme.primaryContainer,
                    tint: scheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '示例卡片',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '按钮、卡片、导航都会跟着变色',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () {},
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(0, 40),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('按钮'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 第 6 步：介绍各项功能。
class OobeFeaturesStep extends StatelessWidget {
  const OobeFeaturesStep({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _StepHead(
          icon: Icons.auto_awesome_outlined,
          title: '这些功能你可能用得上',
          subtitle: '都能在主页的「功能」和底部标签栏里找到，不用记路径。',
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 520 ? 2 : 1;
            final width =
                (constraints.maxWidth - (columns - 1) * 10) / columns;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final feature in oobeFeatures)
                  SizedBox(
                    width: width,
                    child: Md3ePanel(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Md3eIconBadge(
                            icon: feature.icon,
                            size: 40,
                            containerColor: scheme.secondaryContainer,
                            tint: scheme.onSecondaryContainer,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  feature.title,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  feature.description,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        Text(
          '还有选课、网阅联考、问卷调查、中育应用下载、领创等入口，都在主页上，用得到时再点开。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.6,
          ),
        ),
      ],
    );
  }
}

/// 步骤标题：M3E 扇贝花形徽标 + 大标题 + 一行说明。
class _StepHead extends StatelessWidget {
  const _StepHead({required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OobeShapeBadge(icon: icon, size: 56),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    height: 1.2,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.6,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
