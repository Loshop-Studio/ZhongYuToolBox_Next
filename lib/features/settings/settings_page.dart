import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/network/proxy_settings.dart';
import '../../core/storage/image_cache_manager.dart';
import '../../core/storage/local_store.dart';
import '../../core/storage/session_manager.dart';
import '../../core/theme/theme_prefs.dart';
import '../../core/web/webview_prefs.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/md3e_surfaces.dart';
import '../../shared/widgets/user_avatar.dart';
import '../qa/board/board_studio_flag.dart';
import '../qa/board/video/video_tools.dart';
import '../search/global_search_prefs.dart';
import '../oobe/oobe_agreement.dart';
import '../oobe/oobe_page.dart';

/// 设置页：账号、外观、通用、关于四组。
///
/// 版式按 Material 3 Expressive：顶部一张 primaryContainer 的账号卡，
/// 下面每组都是「标题 + 一块 26dp 圆角面板」，组内不画分隔线。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _clearingImageCache = false;

  String get _mistakeBookVersion =>
      LocalStore.instance.getString(LocalStore.keyMistakeBookVersion) ?? '';

  Future<void> _editVideoTools() async {
    final store = LocalStore.instance;
    final ffmpeg = TextEditingController(
      text: store.getString(VideoTools.settingsFfmpeg) ?? '',
    );
    final ffprobe = TextEditingController(
      text: store.getString(VideoTools.settingsFfprobe) ?? '',
    );
    final resolved = await VideoTools.resolve();
    if (!mounted) {
      ffmpeg.dispose();
      ffprobe.dispose();
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('视频导入工具'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ffmpeg,
                decoration: InputDecoration(
                  labelText: 'ffmpeg 路径',
                  hintText: r'例如 C:\ffmpeg\bin\ffmpeg.exe',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: '选择文件',
                    icon: const Icon(Icons.folder_open),
                    onPressed: () async {
                      final path = await _pickBinary();
                      if (path != null) ffmpeg.text = path;
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ffprobe,
                decoration: InputDecoration(
                  labelText: 'ffprobe 路径（可选）',
                  hintText: '留空时用 ffmpeg 读取时长',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: '选择文件',
                    icon: const Icon(Icons.folder_open),
                    onPressed: () async {
                      final path = await _pickBinary();
                      if (path != null) ffprobe.text = path;
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                resolved == null
                    ? '当前未检测到可用的 ffmpeg'
                    : '当前可用：${resolved.ffmpeg}',
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    final ffmpegValue = ffmpeg.text.trim();
    final ffprobeValue = ffprobe.text.trim();
    ffmpeg.dispose();
    ffprobe.dispose();
    if (saved != true) return;
    final ok = await VideoTools.savePaths(
      ffmpeg: ffmpegValue,
      ffprobe: ffprobeValue,
    );
    if (!mounted) return;
    showToast(context, ok ? '已保存视频工具路径' : '路径不可用，请检查 ffmpeg');
  }

  Future<String?> _pickBinary() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      dialogTitle: '选择可执行文件',
    );
    return result?.files.singleOrNull?.path;
  }

  Future<void> _chooseMistakeBookVersion() async {
    await LocalStore.instance.init();
    if (!mounted) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('错题本版本'),
        content: SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'v2', label: Text('新版')),
            ButtonSegment(value: 'v1', label: Text('旧版')),
          ],
          selected: {_mistakeBookVersion == 'v1' ? 'v1' : 'v2'},
          onSelectionChanged: (value) => Navigator.pop(context, value.first),
        ),
      ),
    );
    if (selected == null) return;
    await LocalStore.instance.setString(
      LocalStore.keyMistakeBookVersion,
      selected,
    );
    if (mounted) setState(() {});
  }

  /// 选移动端打开全局搜索的手势。
  ///
  /// 三指下拉在不少安卓定制系统上是截屏手势，所以默认是双指下拉；
  /// 这里允许用户换成三指（明知会触发截屏）或直接关掉。
  Future<void> _chooseSearchGesture() async {
    final prefs = GlobalSearchPrefs.instance;
    final selected = await showDialog<MobileSearchGesture>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final scheme = theme.colorScheme;
        return AlertDialog(
          title: const Text('移动端打开全局搜索'),
          contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final gesture in MobileSearchGesture.values)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.pop(dialogContext, gesture),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            gesture == prefs.mobileGesture
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            size: 20,
                            color: gesture == prefs.mobileGesture
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  gesture.label,
                                  style: theme.textTheme.bodyLarge,
                                ),
                                if (gesture.hint.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    gesture.hint,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
          ],
        );
      },
    );
    if (selected == null) return;
    await prefs.setMobileGesture(selected);
    if (mounted) setState(() {});
  }

  /// 显示与个性化只留一个入口，具体选项（主题 / 主题色）在那页里。
  Widget _buildPersonalizationEntry() {
    return Md3eSection(
      children: [
        ListenableBuilder(
          listenable: ThemePrefs.instance,
          builder: (context, _) {
            final theme = ThemePrefs.instance;
            return Md3eTile(
              icon: Icons.palette_outlined,
              title: '显示与个性化',
              subtitle: '主题 ${theme.brightnessLabel} · 主题色 ${theme.colorLabel}',
              showChevron: true,
              onTap: () => context.push('/settings/display'),
            );
          },
        ),
      ],
    );
  }

  Future<void> _clearImageCache() async {
    final confirmed = await confirmDialog(
      context,
      title: '清除图片缓存',
      content: '将删除图库、领创图标和随身答图片的本地缓存。下次查看时会重新下载。',
      confirmText: '清除',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _clearingImageCache = true);
    try {
      await ZyImageCacheManager.clear();
      if (mounted) showToast(context, '图片缓存已清除');
    } catch (e) {
      if (mounted) showToast(context, '清除图片缓存失败：$e');
    } finally {
      if (mounted) setState(() => _clearingImageCache = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('设置'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              _buildAccountHero(),
              const SizedBox(height: 24),
              _buildPersonalizationEntry(),
              Md3eSection(
                title: '通用',
                children: [
                  ListenableBuilder(
                    listenable: WebViewPrefs.instance,
                    builder: (context, _) {
                      final prefs = WebViewPrefs.instance;
                      return Md3eTile(
                        icon: Icons.open_in_browser,
                        title: '网页「浏览器打开」',
                        subtitle:
                            '在线专栏：${prefs.showArticleBrowser ? '显示' : '隐藏'}'
                            ' · 优客畅学：${prefs.showLessonBrowser ? '显示' : '隐藏'}',
                        showChevron: true,
                        onTap: () => context.push('/settings/webview'),
                      );
                    },
                  ),
                  ListenableBuilder(
                    listenable: GlobalSearchPrefs.instance,
                    builder: (context, _) {
                      final gesture = GlobalSearchPrefs.instance.mobileGesture;
                      return Md3eTile(
                        icon: Icons.touch_app_outlined,
                        title: '全局搜索手势',
                        subtitle: '移动端：${gesture.label} · 桌面端 Ctrl+F',
                        showChevron: true,
                        onTap: _chooseSearchGesture,
                      );
                    },
                  ),
                  ListenableBuilder(
                    listenable: ProxySettings.instance,
                    builder: (context, _) => Md3eTile(
                      icon: Icons.lan_outlined,
                      title: '代理设置',
                      subtitle: ProxySettings.instance.summaryText,
                      showChevron: true,
                      onTap: () => context.push('/settings/proxy'),
                    ),
                  ),
                  Md3eTile(
                    icon: Icons.menu_book_outlined,
                    title: '错题本版本',
                    subtitle: _mistakeBookVersion == 'v1'
                        ? '当前使用旧版错题本'
                        : _mistakeBookVersion == 'v2'
                        ? '当前使用新版错题本'
                        : '首次打开时选择',
                    showChevron: true,
                    onTap: _chooseMistakeBookVersion,
                  ),
                  if (boardStudioEntryEnabled)
                    Md3eTile(
                      icon: Icons.movie_filter_outlined,
                      title: '视频导入工具',
                      subtitle: Platform.isIOS
                          ? 'iOS 暂不支持视频导入'
                          : '指定 ffmpeg / ffprobe 路径（视频导入与音轨处理）',
                      showChevron: !Platform.isIOS && !kIsWeb,
                      onTap: Platform.isIOS || kIsWeb ? null : _editVideoTools,
                    ),
                  Md3eTile(
                    icon: Icons.delete_sweep_outlined,
                    title: '清除图片缓存',
                    subtitle: '图库、领创图标和随身答图片',
                    tint: scheme.error,
                    showChevron: !_clearingImageCache,
                    trailing: _clearingImageCache
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    onTap: _clearingImageCache ? null : _clearImageCache,
                  ),
                ],
              ),
              Md3eSection(
                title: '关于',
                children: [
                  Md3eTile(
                    icon: Icons.info_outline,
                    title: '关于与支持',
                    subtitle: '版本 ${AppConfig.appVersion} · 更新日志与支持',
                    showChevron: true,
                    onTap: () => context.push('/about'),
                  ),
                  Md3eTile(
                    icon: Icons.group_outlined,
                    title: '问题反馈',
                    subtitle: '提交问题与截图 · QQ 群 ${AppConfig.supportQqGroup}',
                    showChevron: true,
                    onTap: () => context.push('/feedback'),
                  ),
                  Md3eTile(
                    icon: Icons.description_outlined,
                    title: '用户协议',
                    subtitle: '与安装包一致的《中育Toolbox 客户端安装协议》',
                    showChevron: true,
                    onTap: () => context.push(AgreementPage.route),
                  ),
                  Md3eTile(
                    icon: Icons.tips_and_updates_outlined,
                    title: '重新查看新手引导',
                    subtitle: '重看首次启动的 6 步引导（不会清掉已有设置）',
                    showChevron: true,
                    onTap: () =>
                        context.push('${OobePage.route}?replay=1'),
                  ),
                  FutureBuilder<String>(
                    future: LocalStore.instance.dataDirectoryPath(),
                    builder: (context, snapshot) => Md3eTile(
                      icon: Icons.folder_outlined,
                      title: '数据目录',
                      subtitle: snapshot.data ?? '正在读取…',
                    ),
                  ),
                ],
              ),
              Text(
                '${AppConfig.brandName} ${AppConfig.appVersion}',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 顶部账号卡：primaryContainer 大色块，点按进账号管理。
  Widget _buildAccountHero() {
    return ListenableBuilder(
      listenable: SessionManager.instance,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final textTheme = Theme.of(context).textTheme;
        final session = SessionManager.instance;
        final account = session.currentAccount;
        final loggedIn = session.isLoggedIn;
        final name = loggedIn ? session.displayName : '未登录';
        final detail = loggedIn
            ? [
                if (session.schoolLabel.isNotEmpty) session.schoolLabel,
                if (session.session.userName.isNotEmpty)
                  session.session.userName,
              ].join(' · ')
            : '点按登录或添加账号';

        return Md3ePanel(
          color: scheme.primaryContainer,
          padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
          onTap: () => context.push('/settings/accounts'),
          child: Row(
            children: [
              // 头像本身是 primaryContainer 底色，垫一圈 surface 才不会糊在卡片上。
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  shape: BoxShape.circle,
                ),
                child: UserAvatar(
                  name: name,
                  photo: loggedIn ? session.session.photo : '',
                  apiBaseUrl: loggedIn ? session.session.apiBaseUrl : '',
                  radius: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onPrimaryContainer.withValues(
                          alpha: 0.78,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => context.push('/settings/accounts'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: const StadiumBorder(),
                ),
                child: Text(account == null ? '登录' : '管理'),
              ),
            ],
          ),
        );
      },
    );
  }
}
