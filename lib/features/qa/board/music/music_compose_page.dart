import 'dart:async';
import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../../../../shared/widgets/common.dart';
import '../../../../shared/widgets/tb_progress.dart';
import '../lyric/lyric_languages.dart';
import '../lyric/lyric_templates.dart';
import '../native/scene_board_writer.dart';
import '../video/video_tools.dart';
import 'audio_prep.dart';
import 'lyric_renderer.dart';
import 'music_lookup.dart';
import 'music_match_panel.dart';
import '../../board_editor_page.dart' show BoardSubmitRequest;

/// 导出音乐：音频 + 歌词 → 原生画板 → 发到当前随身答会话。
///
/// 面板分「音乐 / 外观 / 高级」三个页签：常用输入、视觉样式、以及只在排查时
/// 才需要动的生成参数。
class MusicComposePage extends StatefulWidget {
  const MusicComposePage({
    super.key,
    required this.sessionId,
    required this.submit,
    this.sessionName = '',
    this.initialLyrics,
  });

  final String sessionId;
  final BoardSubmitRequest submit;
  final String sessionName;
  final String? initialLyrics;

  @override
  State<MusicComposePage> createState() => _MusicComposePageState();
}

class _MusicComposePageState extends State<MusicComposePage> {
  String? _audioPath;
  String _audioName = '';
  AudioInfo? _info;
  bool _reading = false;

  Uint8List? _coverBytes;
  String _coverName = '';

  String _lyrics = '';
  String _lyricsName = '';

  LyricStyle _style = LyricStyle(
    templateId: 'classic',
    fontChoice: 'system',
    fontWeight: 500,
  );
  LyricLanguageSelection _language = const LyricLanguageSelection();

  bool _building = false;
  String _stage = '';
  double _percent = 0;
  String _error = '';
  List<String> _notices = <String>[];

  VideoTools? _tools;
  int? _bitrateKbps;
  String _matchedTitle = '';
  String _matchedArtist = '';
  String _matchedAlbum = '';
  String _matchStatus = '';

  @override
  void initState() {
    super.initState();
    _lyrics = widget.initialLyrics ?? '';
    unawaited(_loadTools());
    // 进入页面先弹文件选择；取消就直接退出，不展示空面板。
    WidgetsBinding.instance.addPostFrameCallback((_) => _pickAudioOnEnter());
  }

  Future<void> _pickAudioOnEnter() async {
    try {
      final picked = await _pickAudio();
      if (!picked && mounted) Navigator.of(context).maybePop();
    } catch (error) {
      // 桌面/移动端选择器不可用时不要整页崩掉，留在面板里让用户手动再点一次。
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _loadTools() async {
    final tools = await VideoTools.resolve();
    if (mounted) setState(() => _tools = tools);
  }

  LyricTemplate get _template => getLyricTemplate(_style.templateId);

  String? get _displayTitle => _matchedTitle.isNotEmpty
      ? _matchedTitle
      : (_info?.title.isEmpty ?? true ? null : _info!.title);

  String? get _displayArtist => _matchedArtist.isNotEmpty
      ? _matchedArtist
      : (_info?.artist.isEmpty ?? true ? null : _info!.artist);

  String? get _displayAlbum => _matchedAlbum.isNotEmpty
      ? _matchedAlbum
      : (_info?.album.isEmpty ?? true ? null : _info!.album);

  // -------------------------------------------------------------------------
  // 输入
  // -------------------------------------------------------------------------

  Future<bool> _pickAudio() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>[
        'mp3',
        'm4a',
        'aac',
        'wav',
        'flac',
        'ogg',
        'opus',
      ],
    );
    final path = picked?.files.singleOrNull?.path;
    if (path == null) return false;
    setState(() {
      _audioPath = path;
      _audioName = picked!.files.single.name;
      _reading = true;
      _info = null;
      _error = '';
    });
    try {
      final info = await readAudioInfo(path, tools: _tools);
      if (!mounted) return false;
      setState(() {
        _info = info;
        if (info.cover != null) {
          _coverBytes = info.cover;
          _coverName = '文件内嵌封面';
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _reading = false);
    }
    return true;
  }

  Future<void> _pickCover() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final file = picked?.files.singleOrNull;
    if (file == null) return;
    final bytes =
        file.bytes ??
        (file.path == null ? null : await File(file.path!).readAsBytes());
    if (bytes == null) return;
    setState(() {
      _coverBytes = bytes;
      _coverName = file.name;
    });
  }

  Future<void> _pickLyrics() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['lrc', 'txt', 'ttml', 'xml', 'lys'],
    );
    final file = picked?.files.singleOrNull;
    if (file == null) return;
    final text = file.bytes != null
        ? String.fromCharCodes(file.bytes!)
        : await File(file.path!).readAsString();
    if (!mounted) return;
    setState(() {
      _lyrics = text;
      _lyricsName = file.name;
    });
  }

  Future<void> _editLyrics() async {
    final controller = TextEditingController(text: _lyrics);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('粘贴歌词'),
        content: SizedBox(
          width: 640,
          height: 420,
          child: TextField(
            controller: controller,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            decoration: const InputDecoration(
              hintText: '支持 LRC / 增强 LRC(.lrc)、TTML、Lyricify Syllable(.lys)',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null && mounted) {
      setState(() {
        _lyrics = result;
        _lyricsName = '手动粘贴';
      });
    }
  }

  Future<void> _openMatch() async {
    if (_audioPath == null || _info == null) {
      showToast(context, '请先选择音频文件');
      return;
    }
    final result = await showMusicMatchPanel(
      context,
      title: _displayTitle ?? _audioName,
      artist: _displayArtist ?? '',
      durationMs: _info!.durationMs,
    );
    if (result == null || !mounted) return;
    final details = result.details;
    setState(() {
      if (details.hasLyrics && result.applyLyrics) {
        _lyrics = details.lyrics;
        _lyricsName = '在线匹配 · ${details.lyricsSource}';
      }
      if (details.candidate.title.isNotEmpty) {
        _matchedTitle = details.candidate.title;
      }
      if (details.candidate.artist.isNotEmpty) {
        _matchedArtist = details.candidate.artist;
      }
      if (details.candidate.album.isNotEmpty) {
        _matchedAlbum = details.candidate.album;
      }
      if (result.cover != null) {
        _coverBytes = result.cover;
        _coverName = '在线匹配封面';
      }
      final provider =
          musicProviderLabels[details.candidate.provider] ??
          details.candidate.provider;
      final lyricState = details.wordLevel
          ? ' · 逐字歌词'
          : details.hasLyrics
          ? ' · 逐行歌词'
          : ' · 无歌词';
      final warning = details.warnings.isEmpty
          ? ''
          : ' · ${details.warnings.first}';
      _matchStatus = '$provider$lyricState$warning';
    });
    if (details.warnings.isNotEmpty && mounted) {
      showToast(context, details.warnings.first);
    }
  }

  void _patch(LyricStyle Function(LyricStyle) update) {
    setState(() => _style = update(_style));
  }

  // -------------------------------------------------------------------------
  // 生成 / 发送
  // -------------------------------------------------------------------------

  Future<void> _generate() async {
    if (_building) return;
    final path = _audioPath;
    final info = _info;
    if (path == null || info == null) {
      setState(() => _error = '请先选择音频文件');
      return;
    }
    setState(() {
      _building = true;
      _stage = '准备音频';
      _percent = 0;
      _error = '';
      _notices = <String>[];
    });
    try {
      final prepared = await prepareAudioBytes(
        path,
        bitrateKbps: _bitrateKbps,
        tools: _tools,
        onStage: (stage) => setState(() => _stage = stage),
      );
      final renderer = LyricBoardRenderer(
        audio: prepared.bytes,
        audioExtension: prepared.extension,
        durationMs: info.durationMs,
        style: _style,
        lyricsText: _lyrics.trim().isEmpty ? null : _lyrics,
        cover: _coverBytes,
        title: _displayTitle,
        artist: _displayArtist,
        album: _displayAlbum,
        language: _language,
        onProgress: (stage, percent) {
          if (!mounted) return;
          setState(() {
            _stage = stage;
            _percent = percent / 100;
          });
        },
      );
      final build = await renderer.build();
      if (!mounted) return;
      setState(() {
        _building = false;
        _stage = '画板已生成';
        _percent = 1;
        _notices = build.notices;
      });
      await _showResult(build);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _building = false;
        _error = '$error';
      });
    }
  }

  Future<void> _showResult(LyricBoardBuild build) async {
    final send = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.album_outlined),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_template.name} · ${build.spriteCount} 个图层',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '文本框 ${build.textureCount} 个 · 时长 '
                '${_formatDuration(build.board.durationMs)} · '
                '${(build.board.zip.length / 1024 / 1024).toStringAsFixed(1)} MB',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (build.notices.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final notice in build.notices)
                  Text(
                    '· $notice',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('重新调整'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(widget.submit.label),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (send != true || !mounted) return;
    await _submit(build.board);
  }

  Future<void> _submit(NativeBoardFile board) async {
    setState(() {
      _building = true;
      _stage = '上传画板';
      _percent = 0;
    });
    try {
      await widget.submit.onSubmit(board.zip, board.snapshot);
      if (!mounted) return;
      setState(() => _building = false);
      showToast(context, '已发送');
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _building = false;
        _error = '$error';
      });
    }
  }

  String _formatDuration(int ms) {
    final seconds = (ms / 1000).round();
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  // -------------------------------------------------------------------------
  // UI
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('导出音乐'),
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(_building ? 64 : 46),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_building)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TbLinearProgress(
                          value: _percent == 0 ? null : _percent,
                          height: 4,
                        ),
                        const SizedBox(height: 4),
                        Text(_stage, style: theme.textTheme.labelSmall),
                      ],
                    ),
                  ),
                const TabBar(
                  tabs: <Widget>[
                    Tab(text: '音乐'),
                    Tab(text: '外观'),
                    Tab(text: '高级'),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(
          // 桌面端 Material 默认把 mouse 放进 dragDevices，横向 PageView 会把
          // 滚轮/触控板手势吃成翻页，表现为"滚界面却在切页签"。
          // 桌面只允许点页签切换，滚轮全部留给页内纵向列表；移动端保留滑动。
          physics: switch (defaultTargetPlatform) {
            TargetPlatform.android ||
            TargetPlatform.iOS => const PageScrollPhysics(),
            _ => const NeverScrollableScrollPhysics(),
          },
          children: <Widget>[
            _musicTab(theme),
            _appearanceTab(theme),
            _advancedTab(theme),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton.icon(
              onPressed: _building ? null : _generate,
              icon: const Icon(Icons.auto_awesome),
              label: Text(_building ? _stage : '生成画板'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _musicTab(ThemeData theme) {
    return ListView(
      // 内容不满一屏时也要接管滚轮，避免信号冒泡到横向 TabBarView。
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _section('音频', [
          _actionTile(
            icon: Icons.music_note,
            title: _audioPath == null ? '选择音频文件' : _audioName,
            subtitle: _info == null
                ? '支持 mp3 / m4a / wav / flac / ogg'
                : '${_formatDuration(_info!.durationMs)} · '
                      '${_info!.hasTags ? '${_info!.title} ${_info!.artist}'.trim() : '无标签'}',
            trailing: _reading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            onTap: _building ? null : _pickAudio,
          ),
          _dropdown<int>(
            label: '音轨编码',
            value: _bitrateKbps ?? 0,
            items: const <int, String>{
              0: '原音（不重编码）',
              128: 'MP3 128k',
              192: 'MP3 192k',
              256: 'MP3 256k',
              320: 'MP3 320k',
            },
            onChanged: (value) =>
                setState(() => _bitrateKbps = value == 0 ? null : value),
          ),
          _actionTile(
            icon: Icons.image_outlined,
            title: _coverBytes == null ? '选择封面（可选）' : _coverName,
            subtitle: '封面会作为画板背景与唱片盒',
            onTap: _building ? null : _pickCover,
          ),
        ]),
        const SizedBox(height: 16),
        _section('歌词', [
          _actionTile(
            icon: Icons.manage_search,
            title: '在线匹配',
            subtitle: _matchStatus.isEmpty
                ? '按歌曲名/歌手匹配网易云、LRCLIB、酷狗、QQ、iTunes、MusicBrainz'
                : _matchStatus,
            onTap: _building ? null : _openMatch,
          ),
          _actionTile(
            icon: Icons.lyrics_outlined,
            title: _lyrics.isEmpty ? '添加歌词（可选）' : _lyricsName,
            subtitle: _lyrics.isEmpty
                ? 'LRC / TTML / LYS，支持逐字时间轴与双语'
                : '${_lyrics.split('\n').length} 行 · 支持逐字与双语',
            onTap: _building ? null : _pickLyrics,
            trailing: IconButton(
              tooltip: '粘贴',
              onPressed: _building ? null : _editLyrics,
              icon: const Icon(Icons.edit_note),
            ),
          ),
          _dropdown<LyricLanguageMode>(
            label: '显示语言',
            value: _language.mode,
            items: const <LyricLanguageMode, String>{
              LyricLanguageMode.autoBilingual: '原文 + 中文译文（自动双语）',
              LyricLanguageMode.original: '仅原文',
              LyricLanguageMode.chinese: '仅中文',
              LyricLanguageMode.language: '指定语言',
            },
            onChanged: (value) => setState(
              () => _language = LyricLanguageSelection(
                mode: value,
                languageCode: _language.languageCode,
                originalLanguage: _language.originalLanguage,
              ),
            ),
          ),
          if (_language.mode == LyricLanguageMode.language)
            _dropdown<String>(
              label: '语言',
              value: _language.languageCode.isEmpty
                  ? 'zho'
                  : _language.languageCode,
              items: const <String, String>{
                'zho': '中文',
                'eng': '英语',
                'jpn': '日语',
                'kor': '韩语',
                'fra': '法语',
                'deu': '德语',
                'spa': '西班牙语',
                'rus': '俄语',
              },
              onChanged: (value) => setState(
                () => _language = LyricLanguageSelection(
                  mode: _language.mode,
                  languageCode: value,
                  originalLanguage: _language.originalLanguage,
                ),
              ),
            ),
          _dropdown<String>(
            label: '原文语言',
            value: _language.originalLanguage.isEmpty
                ? 'auto'
                : _language.originalLanguage,
            items: const <String, String>{
              'auto': '自动（按源文件顺序）',
              'eng': '英语',
              'jpn': '日语',
              'kor': '韩语',
              'fra': '法语',
              'deu': '德语',
            },
            onChanged: (value) => setState(
              () => _language = LyricLanguageSelection(
                mode: _language.mode,
                languageCode: _language.languageCode,
                originalLanguage: value == 'auto' ? '' : value,
              ),
            ),
          ),
          _switch(
            title: '显示译文',
            value: _style.showTranslations,
            onChanged: (value) =>
                _patch((style) => style.copyWith(showTranslations: value)),
          ),
          _switch(
            title: '逐字高亮（关闭则整句高亮）',
            value: _style.wordLevel,
            onChanged: (value) =>
                _patch((style) => style.copyWith(wordLevel: value)),
          ),
        ]),
        const SizedBox(height: 16),
        _statusFooter(theme),
      ],
    );
  }

  Widget _appearanceTab(ThemeData theme) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _section('模板', [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 10.0;
                // 最小 150 宽；能放下几个就用几个，再把整行等分给卡片。
                final columns = math.max(
                  2,
                  ((constraints.maxWidth + spacing) / (150 + spacing)).floor(),
                );
                final cardWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: <Widget>[
                    for (final template in lyricTemplates)
                      _templateCard(template, theme, cardWidth),
                  ],
                );
              },
            ),
          ),
        ]),
        const SizedBox(height: 16),
        _section('字体', [
          _dropdown<String>(
            label: '字体',
            value: _style.fontChoice,
            items: const <String, String>{
              'system': '系统字体（与播放器一致）',
              'apple': '仿 Apple（Inter + Noto Sans SC）',
              'harmony': 'HarmonyOS Sans SC（内置三档字重）',
            },
            onChanged: (value) =>
                setState(() => _style = _style.copyWith(fontChoice: value)),
          ),
          _dropdown<int>(
            label: '字重',
            value: _style.fontWeight,
            items: const <int, String>{
              300: '细体 300',
              400: '常规 400',
              500: '中等 500',
              700: '粗体 700',
            },
            onChanged: (value) =>
                _patch((style) => style.copyWith(fontWeight: value)),
          ),
        ]),
        const SizedBox(height: 16),
        _section('排版', [
          _slider(
            label: '字号',
            value: _style.fontSize ?? _template.fontSize,
            min: 28,
            max: 96,
            divisions: 34,
            onChanged: (value) =>
                _patch((style) => style.copyWith(fontSize: value)),
          ),
          _slider(
            label: '译文字号',
            value: _style.translationSize ?? _template.translationSize,
            min: 14,
            max: 48,
            divisions: 34,
            onChanged: (value) =>
                _patch((style) => style.copyWith(translationSize: value)),
          ),
          _slider(
            label: '行距',
            value: _style.lineGap ?? _template.lineGap,
            min: 60,
            max: 200,
            divisions: 28,
            onChanged: (value) =>
                _patch((style) => style.copyWith(lineGap: value)),
          ),
          _slider(
            label: '背景模糊',
            value: _style.backgroundBlur ?? _template.backgroundBlur,
            min: 0,
            max: 60,
            divisions: 30,
            onChanged: (value) =>
                _patch((style) => style.copyWith(backgroundBlur: value)),
          ),
          _slider(
            label: '背景暗度',
            value: _style.backgroundShade ?? _template.backgroundShade,
            min: 0,
            max: 1,
            divisions: 20,
            onChanged: (value) =>
                _patch((style) => style.copyWith(backgroundShade: value)),
          ),
          _slider(
            label: '滚动时长 (ms)',
            value: (_style.scrollDuration ?? _template.scrollDuration)
                .toDouble(),
            min: 0,
            max: 1600,
            divisions: 32,
            onChanged: (value) => _patch(
              (style) => style.copyWith(scrollDuration: value.round()),
            ),
          ),
          _slider(
            label: '描边',
            value: _style.textStroke,
            min: 0,
            max: 3,
            divisions: 30,
            onChanged: (value) =>
                _patch((style) => style.copyWith(textStroke: value)),
          ),
          _slider(
            label: '淡入淡出 (ms)',
            value: _style.lyricFadeDuration.toDouble(),
            min: 0,
            max: 1200,
            divisions: 24,
            onChanged: (value) => _patch(
              (style) => style.copyWith(lyricFadeDuration: value.round()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 104,
                  child: Text(
                    '高亮色',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.end,
                    children: [
                      for (final color in const <String>[
                        '',
                        '#ffffff',
                        '#ffd166',
                        '#7ee0ff',
                        '#ff8fb1',
                      ])
                        InkWell(
                          onTap: () => _patch(
                            (style) => style.copyWith(highlightColor: color),
                          ),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color.isEmpty
                                  ? Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerHighest
                                  : colorFromHex(color),
                              border: Border.all(
                                width: _style.highlightColor == color ? 2.5 : 1,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            child: color.isEmpty
                                ? const Icon(Icons.block, size: 14)
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 16),
        _statusFooter(theme),
      ],
    );
  }

  Widget _advancedTab(ThemeData theme) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _section('生成质量', [
          _dropdown<LyricRasterQuality>(
            label: '文字纹理质量',
            value: _style.rasterQuality,
            items: const <LyricRasterQuality, String>{
              LyricRasterQuality.balanced: '均衡（1600-2560）',
              LyricRasterQuality.native: '原生 2560',
              LyricRasterQuality.matched: '跟随设备宽度',
              LyricRasterQuality.compact: '精简（内存优先）',
            },
            onChanged: (value) =>
                _patch((style) => style.copyWith(rasterQuality: value)),
          ),
          _slider(
            label: '设备纹理宽度',
            value: _style.rasterPixelWidth.toDouble(),
            min: 1280,
            max: 2560,
            divisions: 16,
            onChanged: (value) => _patch(
              (style) => style.copyWith(rasterPixelWidth: value.round()),
            ),
          ),
          _dropdown<BackgroundQuality>(
            label: '背景质量',
            value: _style.backgroundQuality,
            items: const <BackgroundQuality, String>{
              BackgroundQuality.native: '原生 2560',
              BackgroundQuality.compact: '精简 1280',
            },
            onChanged: (value) =>
                _patch((style) => style.copyWith(backgroundQuality: value)),
          ),
        ]),
        const SizedBox(height: 16),
        _section('时间轴', [
          _dropdown<int>(
            label: '动画帧率',
            value: _style.animationFps,
            items: const <int, String>{30: '30fps（兼容优先）', 60: '60fps（高帧率）'},
            onChanged: (value) =>
                _patch((style) => style.copyWith(animationFps: value)),
          ),
          _slider(
            label: '高亮刷新率 (Hz)',
            value: _style.highlightRate.toDouble(),
            min: 8,
            max: 20,
            divisions: 12,
            onChanged: (value) =>
                _patch((style) => style.copyWith(highlightRate: value.round())),
          ),
          _slider(
            label: '背景行字号',
            value: _style.backgroundFontScale,
            min: .5,
            max: .85,
            divisions: 7,
            onChanged: (value) =>
                _patch((style) => style.copyWith(backgroundFontScale: value)),
          ),
          _switch(
            title: '平滑文字边缘',
            value: _style.smoothTextEdges,
            onChanged: (value) =>
                _patch((style) => style.copyWith(smoothTextEdges: value)),
          ),
        ]),
        const SizedBox(height: 16),
        _statusFooter(theme),
      ],
    );
  }

  Widget _templateCard(LyricTemplate template, ThemeData theme, double width) {
    final selected = template.id == _style.templateId;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _building
          ? null
          : () => _patch((style) => style.copyWith(templateId: template.id)),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: width,
        height: 92,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Color(template.background),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            width: selected ? 2.5 : 1,
            color: selected ? theme.colorScheme.primary : Colors.black12,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              template.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Color(template.accent),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Text(
              template.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Color(template.dim),
                fontSize: 10,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusFooter(ThemeData theme) {
    if (_notices.isEmpty && _error.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final notice in _notices)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text('· $notice', style: theme.textTheme.bodySmall),
          ),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _error,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Text(title, style: Theme.of(context).textTheme.titleSmall),
            ),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return ListTile(
      dense: true,
      leading: Icon(icon),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: trailing,
      onTap: onTap,
    );
  }

  Widget _switch({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile.adaptive(
      dense: true,
      title: Text(title, style: Theme.of(context).textTheme.bodyMedium),
      value: value,
      onChanged: _building ? null : onChanged,
    );
  }

  Widget _slider({
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: _building ? null : onChanged,
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              value >= 10 ? value.round().toString() : value.toStringAsFixed(2),
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _dropdown<T>({
    required String label,
    required T value,
    required Map<T, String> items,
    required ValueChanged<T> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: DropdownButtonFormField<T>(
              initialValue: items.containsKey(value) ? value : items.keys.first,
              isDense: true,
              isExpanded: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
              items: <DropdownMenuItem<T>>[
                for (final entry in items.entries)
                  DropdownMenuItem<T>(
                    value: entry.key,
                    child: Text(entry.value),
                  ),
              ],
              onChanged: _building
                  ? null
                  : (selected) {
                      if (selected != null) onChanged(selected);
                    },
            ),
          ),
        ],
      ),
    );
  }
}
