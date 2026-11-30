import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/storage/image_cache_manager.dart';
import '../../core/storage/local_store.dart';
import '../../core/storage/session_manager.dart';
import '../../core/theme/theme_prefs.dart';
import '../../core/web/webview_prefs.dart';
import '../../shared/widgets/common.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import '../qa/board/video/video_tools.dart';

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

  /// 查看随身答画板资源日志（每次加载/发送都会记录 ZIP 与快照地址）。
  Future<void> _showBoardLog() async {
    final directory = await LocalStore.instance.dataDirectoryPath();
    final file = File('$directory${Platform.pathSeparator}qa-board.log');
    if (!mounted) return;
    if (!await file.exists()) {
      if (!mounted) return;
      showToast(context, '还没有画板日志：打开任意问答详情后会自动记录');
      return;
    }
    var text = await file.readAsString();
    if (text.length > 30000) {
      text = '…（仅显示最近 30000 字符）\n${text.substring(text.length - 30000)}';
    }
    if (!mounted) return;
    final cleared = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('画板日志'),
        content: SizedBox(
          width: 720,
          height: 460,
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await file.delete();
              if (dialogContext.mounted) Navigator.pop(dialogContext, true);
            },
            child: const Text('清空'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
    if (cleared == true && mounted) showToast(context, '已清空画板日志');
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
    ThemePrefs.instance.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    ThemePrefs.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  Widget _buildThemeSection() {
    final theme = ThemePrefs.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          leading: const Icon(Icons.palette_outlined),
          title: const Text('主题色'),
          subtitle: const Text('默认跟随系统，读不到时回退蓝色'),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: SegmentedButton<ThemeColorMode>(
            segments: const [
              ButtonSegment<ThemeColorMode>(
                value: ThemeColorMode.system,
                label: Text('跟随系统'),
                icon: Icon(Icons.auto_awesome_outlined),
              ),
              ButtonSegment<ThemeColorMode>(
                value: ThemeColorMode.custom,
                label: Text('自定义'),
                icon: Icon(Icons.build_outlined),
              ),
            ],
            selected: {theme.mode},
            onSelectionChanged: (selected) => theme.setMode(selected.first),
          ),
        ),
        if (theme.mode == ThemeColorMode.custom) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Wrap(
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
          ),
        ],
      ],
    );
  }

  Future<void> _pickCustomColor() async {
    final theme = ThemePrefs.instance;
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
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('设置'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              ListenableBuilder(
                listenable: SessionManager.instance,
                builder: (context, _) {
                  final account = SessionManager.instance.currentAccount;
                  return ListTile(
                    leading: const Icon(Icons.manage_accounts_outlined),
                    title: const Text('账号管理'),
                    subtitle: Text(
                      account == null
                          ? '添加、切换或退出账号'
                          : '${account.schoolLabel} · ${account.userName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/settings/accounts'),
                  );
                },
              ),
              const Divider(),
              _buildThemeSection(),
              const Divider(),
              ListenableBuilder(
                listenable: WebViewPrefs.instance,
                builder: (context, _) {
                  final prefs = WebViewPrefs.instance;
                  return ListTile(
                    leading: const Icon(Icons.open_in_browser),
                    title: const Text('网页「浏览器打开」'),
                    subtitle: Text(
                      '在线专栏：${prefs.showArticleBrowser ? '显示' : '隐藏'}'
                      ' · 优客畅学：${prefs.showLessonBrowser ? '显示' : '隐藏'}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/settings/webview'),
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.menu_book_outlined),
                title: const Text('错题本版本'),
                subtitle: Text(
                  _mistakeBookVersion == 'v1'
                      ? '当前使用旧版错题本'
                      : _mistakeBookVersion == 'v2'
                      ? '当前使用新版错题本'
                      : '首次打开时选择',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _chooseMistakeBookVersion,
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.extension_outlined),
                title: const Text('插件'),
                subtitle: const Text('导入、启用或卸载高权限插件'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/plugins'),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: const Text('画板日志'),
                subtitle: const Text('随身答详情加载/发送时的画板 ZIP 与快照地址'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _showBoardLog,
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.movie_filter_outlined),
                title: const Text('视频导入工具'),
                subtitle: Text(
                  Platform.isIOS
                      ? 'iOS 暂不支持视频导入'
                      : '指定 ffmpeg / ffprobe 路径（视频导入与音轨处理）',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: Platform.isIOS || kIsWeb ? null : _editVideoTools,
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.delete_sweep_outlined),
                title: const Text('清除图片缓存'),
                subtitle: const Text('图库、领创图标和随身答图片'),
                trailing: _clearingImageCache
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: _clearingImageCache ? null : _clearImageCache,
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('版本'),
                subtitle: const Text(AppConfig.appVersion),
              ),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('关于'),
                subtitle: const Text('版本信息、更新日志与支持'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/about'),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.groups_outlined),
                title: const Text('问题反馈'),
                subtitle: Text('QQ 群 ${AppConfig.supportQqGroup}'),
              ),
              FutureBuilder<String>(
                future: LocalStore.instance.dataDirectoryPath(),
                builder: (context, snapshot) => ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: const Text('数据目录'),
                  subtitle: Text(
                    snapshot.data ?? '正在读取…',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 主题色选择圆点；选中时显示描边，自定义项显示「+」。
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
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
        child: custom
            ? const Icon(Icons.add, color: Colors.white, size: 20)
            : null,
      ),
    );
  }
}
