import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/storage/session_manager.dart';
import '../../data/api/tb_api.dart';
import '../../features/about/changelog.dart';
import '../../features/about/feedback_dialog.dart';
import '../../features/about/update_prompt.dart';
import '../../shared/widgets/common.dart';

/// 关于与支持（复刻 AboutView / DonateView）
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
    _startBackgroundMusic();
    _loadChangelog();
    if (SessionManager.instance.isLoggedIn) {
      _loadUsage();
    }
  }

  Future<void> _loadUsage() async {
    setState(() => _loadingUsage = true);
    try {
      final info = await SessionManager.instance.fetchTbInfo();
      if (!mounted) return;
      if (info == null) {
        setState(() => _usageText = '暂时无法获取');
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
    } finally {
      if (mounted) setState(() => _loadingUsage = false);
    }
  }

  Future<void> _startBackgroundMusic() async {
    try {
      await _backgroundPlayer.open(Media('asset:///assets/about_theme.aac'));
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
      final result = await TbApi.checkUpdate(current: AppConfig.appVersion);
      if (!mounted) return;
      if (result.latest.hasUpdate) {
        setState(() => _versionMessage = '发现新版本 ${result.latest.version}');
        await UpdatePrompt.show(context, result);
      } else {
        final latest = result.latest.version.isEmpty
            ? AppConfig.appVersion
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
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              ListTile(
                leading: const Icon(Icons.apps),
                title: Row(
                  children: [
                    Flexible(child: Text(AppConfig.brandName)),
                    if (AppConfig.isDev) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '开发版',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Text('版本 ${AppConfig.appVersion}'),
              ),
              ListTile(
                leading: const Icon(Icons.timelapse),
                title: const Text('使用时长'),
                subtitle: Text(_usageText),
                onTap: _loadingUsage ? null : _loadUsage,
              ),
              ListTile(
                leading: const Icon(Icons.system_update_alt),
                title: const Text('检查更新'),
                subtitle: Text(
                  _versionMessage.isEmpty ? '从服务器获取最新版本' : _versionMessage,
                ),
                trailing: _checking
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: _checking ? null : _checkUpdate,
              ),
              const Divider(),
              const ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('说明'),
                subtitle: Text(
                  '本工具用于快捷查看中育账号资源，与中育智慧（无锡）数字技术有限公司及其关联公司无关。',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.bug_report_outlined),
                title: const Text('问题反馈'),
                subtitle: const Text('直接提交问题与截图，我们会在后台处理'),
                onTap: () => FeedbackDialog.show(context),
              ),
              ListTile(
                leading: const Icon(Icons.groups_outlined),
                title: const Text('交流群'),
                subtitle: const Text('QQ 群 ${AppConfig.supportQqGroup}'),
              ),
              ListTile(
                leading: const Icon(Icons.code),
                title: const Text('项目主页'),
                subtitle: Text(AppConfig.projectUrl),
                onTap: () => _openUrl(AppConfig.projectUrl),
              ),
              ListTile(
                leading: const Icon(Icons.favorite_outline),
                title: const Text('支持作者'),
                subtitle: const Text('打赏与赞助（爱发电）'),
                onTap: () => _openUrl('https://afdian.com/a/loshopwu'),
              ),
              const Divider(),
              if (_changelog.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text(
                    '更新日志',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                for (final line in _changelog)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.history, size: 18),
                    title: Text(line, style: const TextStyle(fontSize: 13)),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
