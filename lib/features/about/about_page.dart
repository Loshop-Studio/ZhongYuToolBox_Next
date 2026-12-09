import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/storage/session_manager.dart';
import '../../data/api/tb_api.dart';
import '../../features/about/changelog.dart';
import '../../features/about/update_prompt.dart';
import '../../features/oobe/oobe_agreement.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/md3e_shapes.dart';
import '../../shared/widgets/md3e_surfaces.dart';

/// 关于与支持（复刻 AboutView / DonateView）。
///
/// 版式按 Material 3 Expressive 重做：
/// - 顶部是 M3E 的「曲奇 / 花」形状家族底纹 + TB logo 徽标，形状会缓慢
///   旋转呼吸，换主题色时整块底纹跟着走；
/// - 下面用 [Md3eSection] 分组，条目之间不画分隔线；
/// - 打开本页时循环播放 `assets/about_theme.ogg`（DYNAMITE 的 XM 转码）。
class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  late final Player _backgroundPlayer;
  bool _checking = false;
  String _versionMessage = '';
  String _usageText = '点按查看';
  bool _loadingUsage = false;
  List<String> _changelog = const <String>[];

  @override
  void initState() {
    super.initState();
    _backgroundPlayer = Player();
    _backgroundPlayer.setPlaylistMode(PlaylistMode.loop);
    // 背景音乐不该盖过别的声音，压低到 45%。
    _backgroundPlayer.setVolume(45);
    _startBackgroundMusic();
    _loadChangelog();
    if (SessionManager.instance.isLoggedIn) {
      _loadUsage();
    }
  }

  Future<void> _loadUsage() async {
    final session = SessionManager.instance;
    setState(() {
      _loadingUsage = true;
      _usageText = '读取中…';
    });
    try {
      final info = await session.fetchTbInfo();
      if (!mounted) return;
      if (info == null) {
        final reason = session.tbInfoError;
        setState(() => _usageText = '获取失败：$reason');
        return;
      }
      final seconds = (info['totalSeconds'] as num?)?.toInt() ?? 0;
      final firstSeen = (info['firstSeen'] as num?)?.toInt() ?? 0;
      final days = Duration(seconds: seconds).inDays;
      final hours = Duration(seconds: seconds).inHours;
      final first = firstSeen > 0
          ? DateTime.fromMillisecondsSinceEpoch(firstSeen)
          : null;
      final from = first == null
          ? ''
          : '自 ${first.year}-${first.month.toString().padLeft(2, '0')}-'
                '${first.day.toString().padLeft(2, '0')} 起，';
      setState(() => _usageText = '$from共 $days 天（$hours 小时）');
    } catch (error) {
      // 兜底：别把异常抛成未处理错误，但要把原因显示出来便于排查。
      if (mounted) setState(() => _usageText = '获取失败：$error');
    } finally {
      if (mounted) setState(() => _loadingUsage = false);
    }
  }

  Future<void> _startBackgroundMusic() async {
    try {
      await _backgroundPlayer.open(Media('asset:///assets/about_theme.ogg'));
    } catch (_) {
      // 音乐资源不可用时不影响关于页。
    }
  }

  @override
  void dispose() {
    _backgroundPlayer.dispose();
    super.dispose();
  }

  Future<void> _loadChangelog() async {
    try {
      final json = await rootBundle.loadString('assets/changelog.json');
      // 发布流程把新版本追加到数组末尾，所以按版本号取最高的一条，
      // 不能直接取数组第一个（那可能是最早的版本）。
      final latest = latestChangelogEntry(json);
      if (latest == null) return;
      if (mounted) setState(() => _changelog = <String>[latest.display]);
    } catch (_) {
      /* 配置文件缺失不影响其余功能 */
    }
  }

  Future<void> _checkUpdate() async {
    setState(() {
      _checking = true;
      _versionMessage = '';
    });
    try {
      final result = await TbApi.checkUpdate(
        current: AppConfig.effectiveVersion,
      );
      if (!mounted) return;
      if (result.latest.hasUpdate) {
        setState(() => _versionMessage = '发现新版本 ${result.latest.version}');
        await UpdatePrompt.show(context, result);
      } else {
        final latest = result.latest.version.isEmpty
            ? AppConfig.effectiveVersion
            : result.latest.version;
        setState(() => _versionMessage = '已是最新版本 $latest');
      }
    } on TbApiException catch (error) {
      if (mounted) {
        setState(() => _versionMessage = '检查更新失败：${error.message}');
      }
    } catch (_) {
      if (mounted) setState(() => _versionMessage = '检查更新失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      showToast(context, '无法打开链接');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('关于与支持'),
      ),
      body: AboutContent(
        usageText: _usageText,
        loadingUsage: _loadingUsage,
        versionMessage: _versionMessage,
        checking: _checking,
        changelog: _changelog,
        onLoadUsage: _loadUsage,
        onCheckUpdate: _checkUpdate,
        onFeedback: () => context.push('/feedback'),
        onOpenUrl: _openUrl,
        onShowAgreement: () => context.push(AgreementPage.route),
      ),
    );
  }
}

/// 关于页的纯展示部分：不碰网络、不碰播放器，方便单独渲染与测试。
class AboutContent extends StatelessWidget {
  const AboutContent({
    super.key,
    required this.usageText,
    required this.loadingUsage,
    required this.versionMessage,
    required this.checking,
    required this.changelog,
    required this.onLoadUsage,
    required this.onCheckUpdate,
    required this.onFeedback,
    required this.onOpenUrl,
    this.onShowAgreement,
  });

  final String usageText;
  final bool loadingUsage;
  final String versionMessage;
  final bool checking;
  final List<String> changelog;
  final VoidCallback onLoadUsage;
  final VoidCallback onCheckUpdate;
  final VoidCallback onFeedback;
  final ValueChanged<String> onOpenUrl;

  /// 打开 App 内《用户协议》；为空时不显示该条目（测试里只关心其它分组）。
  final VoidCallback? onShowAgreement;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            const AboutHero(),
            const SizedBox(height: 28),
            Md3eSection(
              title: '应用',
              children: [
                Md3eTile(
                  icon: Icons.timelapse,
                  title: '使用时长',
                  subtitle: usageText,
                  showChevron: !loadingUsage,
                  trailing: loadingUsage
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: loadingUsage ? null : onLoadUsage,
                ),
                Md3eTile(
                  icon: Icons.system_update_alt,
                  title: '检查更新',
                  subtitle: versionMessage.isEmpty
                      ? '当前 ${AppConfig.effectiveVersion} · 从服务器获取最新版本'
                      : versionMessage,
                  showChevron: !checking,
                  trailing: checking
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: checking ? null : onCheckUpdate,
                ),
              ],
            ),
            Md3eSection(
              title: '支持与反馈',
              children: [
                Md3eTile(
                  icon: Icons.bug_report_outlined,
                  title: '问题反馈',
                  subtitle: '直接提交问题与截图，我们会在后台处理',
                  showChevron: true,
                  onTap: onFeedback,
                ),
                const Md3eTile(
                  icon: Icons.groups_outlined,
                  title: '交流群',
                  subtitle: 'QQ 群 ${AppConfig.supportQqGroup}',
                ),
                Md3eTile(
                  icon: Icons.code,
                  title: '项目主页',
                  subtitle: AppConfig.projectUrl,
                  showChevron: true,
                  onTap: () => onOpenUrl(AppConfig.projectUrl),
                ),
                Md3eTile(
                  icon: Icons.favorite_outline,
                  title: '支持作者',
                  subtitle: '打赏与赞助（爱发电）',
                  tint: scheme.primary,
                  showChevron: true,
                  onTap: () => onOpenUrl('https://afdian.com/a/loshopwu'),
                ),
              ],
            ),
            if (changelog.isNotEmpty)
              Md3eSection(
                title: '更新日志',
                children: [
                  for (final line in changelog)
                    Md3eTile(
                      icon: Icons.history,
                      title: line,
                      subtitle: '最新一版更新内容',
                    ),
                ],
              ),
            const Md3eSection(
              title: '声明',
              children: [
                Md3eTile(
                  icon: Icons.info_outline,
                  title: '与官方无关',
                  subtitle: '本工具用于快捷查看中育账号资源，与中育智慧（无锡）数字技术有限公司及其关联公司无关。',
                ),
              ],
            ),
            if (onShowAgreement != null)
              Md3eSection(
                title: '协议',
                children: [
                  Md3eTile(
                    icon: Icons.description_outlined,
                    title: '用户协议',
                    subtitle: '《中育Toolbox 客户端安装协议》· 与安装包一致',
                    showChevron: true,
                    onTap: onShowAgreement,
                  ),
                ],
              ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Made with ♥ by Loshop Studio',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 关于页头部：M3E 形状家族底纹 + TB logo + 名称 / 版本。
class AboutHero extends StatelessWidget {
  const AboutHero({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: [
        SizedBox(
          height: 280,
          child: Stack(
            alignment: Alignment.center,
            children: const [
              Md3eExpressiveBackdrop(diameter: 272),
              Md3eLogoBadge(size: 100),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                AppConfig.brandName,
                textAlign: TextAlign.center,
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            if (AppConfig.isDev) ...[
              const SizedBox(width: 8),
              Md3eTag(
                '开发版',
                color: scheme.tertiaryContainer,
                foreground: scheme.onTertiaryContainer,
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            Md3eTag(
              '版本 ${AppConfig.effectiveVersion}',
              icon: Icons.tag,
              color: scheme.surfaceContainerHighest,
              foreground: scheme.onSurfaceVariant,
            ),
            Md3eTag(
              '中育Toolbox',
              icon: Icons.school_outlined,
              color: scheme.surfaceContainerHighest,
              foreground: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ],
    );
  }
}
