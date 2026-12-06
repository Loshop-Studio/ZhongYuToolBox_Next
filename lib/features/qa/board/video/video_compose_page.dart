import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../shared/widgets/common.dart';
import '../../../../shared/widgets/tb_progress.dart';
import '../../quora_board_upload.dart';
import '../video/video_board_pipeline.dart';
import '../video/video_extractor.dart';
import '../video/native_video_decoder.dart';
import '../video/video_probe.dart';
import '../video/video_tools.dart';

/// Sends one generated video part: `content` is the board ZIP URL and
/// `snapshot` the poster image URL.
typedef VideoSend = Future<void> Function(String content, String snapshot);

/// Video board studio: pick a local video, tune fps/exposure/range and publish
/// ten-minute parts in order.
class VideoComposePage extends StatefulWidget {
  const VideoComposePage({
    super.key,
    required this.sessionId,
    required this.send,
    this.sessionName = '',
  });

  final String sessionId;
  final VideoSend send;
  final String sessionName;

  @override
  State<VideoComposePage> createState() => _VideoComposePageState();
}

class _VideoComposePageState extends State<VideoComposePage> {
  VideoTools? _tools;
  bool _resolving = true;

  String? _videoPath;
  String _videoName = '';
  VideoProbe? _probe;
  bool _probing = false;

  int _fps = 15;
  bool _exposure = false;
  double _startSeconds = 0;
  double _durationSeconds = 20;

  String _outputRoot = '';
  bool _busy = false;
  bool _cancelled = false;
  String _stage = '';
  double _percent = 0;
  String _error = '';

  final List<_PartState> _parts = <_PartState>[];
  String _jobDirectory = '';

  @override
  void initState() {
    super.initState();
    unawaited(_init());
    WidgetsBinding.instance.addPostFrameCallback((_) => _pickVideoOnEnter());
  }

  Future<void> _pickVideoOnEnter() async {
    try {
      final picked = await _pickVideo();
      if (!picked && mounted) Navigator.of(context).maybePop();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _init() async {
    final tools = await VideoTools.resolve();
    final directory = await getApplicationSupportDirectory();
    final root = '${directory.path}${Platform.pathSeparator}video-jobs';
    if (!mounted) return;
    setState(() {
      _tools = tools;
      _resolving = false;
      _outputRoot = root;
    });
  }

  bool get _decoderAvailable =>
      NativeVideoDecoder.isSupported || _tools != null;

  bool get _ready => _decoderAvailable && _videoPath != null && _probe != null;

  int get _startMs => (_startSeconds * 1000).round();

  int get _durationMs => (_durationSeconds * 1000).round();

  Future<bool> _pickVideo() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>[
        'mp4',
        'mkv',
        'mov',
        'webm',
        'avi',
        'flv',
        'ts',
        'm2ts',
        'wmv',
        'mpg',
        'mpeg',
        '3gp',
        'ogv',
        'm4v',
      ],
    );
    final file = picked?.files.singleOrNull;
    if (file?.path == null) return false;
    final path = file!.path!;
    setState(() {
      _videoPath = path;
      _videoName = file.name;
      _probing = true;
      _probe = null;
      _error = '';
      _parts.clear();
    });
    try {
      final VideoProbe probe;
      if (NativeVideoDecoder.isSupported) {
        probe = await NativeVideoDecoder.probe(path);
      } else {
        final tools = _tools;
        if (tools == null) throw StateError('未找到 ffmpeg，请先在设置中指定路径');
        probe = await probeVideo(tools, path);
      }
      if (!mounted) return false;
      setState(() {
        _probe = probe;
        _probing = false;
        final maxSeconds = probe.durationMs / 1000;
        _startSeconds = _startSeconds.clamp(0, maxSeconds);
        _durationSeconds = _durationSeconds.clamp(
          0.5,
          (maxSeconds - _startSeconds).clamp(0.5, maxSeconds),
        );
        if (_durationSeconds > maxSeconds) _durationSeconds = maxSeconds;
      });
    } catch (error) {
      if (!mounted) return false;
      setState(() {
        _probing = false;
        _error = '$error';
      });
    }
    return true;
  }

  Future<void> _pickOutputDirectory() async {
    final path = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择视频生成目录',
    );
    if (path != null && mounted) setState(() => _outputRoot = path);
  }

  List<VideoSegment> get _segments {
    try {
      return segmentRanges(_startMs, _durationMs);
    } catch (_) {
      return const <VideoSegment>[];
    }
  }

  Future<void> _generate() async {
    if (_busy || !_ready) return;
    final tools = _tools;
    final probe = _probe!;
    final source = _videoPath!;
    final segments = _segments;
    if (segments.isEmpty) {
      setState(() => _error = '请选择有效的开始时间与时长');
      return;
    }
    setState(() {
      _busy = true;
      _cancelled = false;
      _error = '';
      _parts
        ..clear()
        ..addAll(<_PartState>[
          for (final segment in segments) _PartState(segment: segment),
        ]);
      _stage = '准备转换';
      _percent = 0;
    });
    final pipeline = VideoBoardPipeline(tools);
    final jobId = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    _jobDirectory = '$_outputRoot${Platform.pathSeparator}$jobId';
    try {
      await Directory(_jobDirectory).create(recursive: true);
      for (var index = 0; index < segments.length; index++) {
        final part = _parts[index];
        if (_cancelled) break;
        setState(() {
          part.status = _PartStatus.converting;
          _stage = '第 ${index + 1}/${segments.length} 段';
        });
        final result = await pipeline.buildSegment(
          sourcePath: source,
          probe: probe,
          segment: segments[index],
          options: VideoExtractOptions(
            fps: _fps,
            startMs: segments[index].startMs,
            durationMs: segments[index].durationMs,
            exposure: _exposure,
          ),
          jobDirectory: _jobDirectory,
          onStage: (stage, percent) {
            if (!mounted) return;
            setState(() {
              part.stage = stage;
              part.progress = percent;
              _stage = '第 ${index + 1}/${segments.length} 段 · $stage';
              _percent = (index + percent) / segments.length;
            });
          },
          isCancelled: () => _cancelled,
        );
        if (!mounted) return;
        setState(() {
          part
            ..result = result
            ..status = _PartStatus.ready
            ..progress = 1
            ..posterBytes = null;
        });
        final posterFile = File(result.posterPngPath);
        if (await posterFile.exists()) {
          final bytes = await posterFile.readAsBytes();
          if (mounted) setState(() => part.posterBytes = bytes);
        }
      }
      if (mounted) {
        setState(() {
          _busy = false;
          _stage = _cancelled ? '已取消' : '画板已生成';
          _percent = 1;
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$error';
        for (final part in _parts) {
          if (part.status == _PartStatus.converting) {
            part.status = _PartStatus.failed;
          }
        }
      });
    }
  }

  Future<void> _sendAll() async {
    if (_busy) return;
    final ready = _parts
        .where(
          (part) => part.status == _PartStatus.ready && part.result != null,
        )
        .toList();
    if (ready.isEmpty) return;
    setState(() {
      _busy = true;
      _error = '';
      _stage = '上传并发送';
      _percent = 0;
    });
    try {
      for (var index = 0; index < ready.length; index++) {
        final part = ready[index];
        final result = part.result!;
        setState(() {
          part.status = _PartStatus.uploading;
          _stage = '第 ${index + 1}/${ready.length} 段 · 上传画板';
          _percent = index / ready.length;
        });
        final files = await QuoraBoardUpload.uploadPaths(
          zipPath: result.board.zipPath,
          png: part.posterBytes!,
          onProgress: (sent, total) {
            if (!mounted || total <= 0) return;
            setState(() {
              part.progress = sent / total;
              _stage =
                  '第 ${index + 1}/${ready.length} 段 · 上传 '
                  '${(sent / 1024 / 1024).toStringAsFixed(1)}/'
                  '${(total / 1024 / 1024).toStringAsFixed(1)} MB';
            });
          },
        );
        if (!mounted) return;
        setState(() {
          part.status = _PartStatus.sending;
          _stage = '第 ${index + 1}/${ready.length} 段 · 发送问答';
        });
        await widget.send(files.zipUrl, files.pngUrl);
        if (!mounted) return;
        setState(() {
          part.status = _PartStatus.sent;
          part.progress = 1;
          _percent = (index + 1) / ready.length;
        });
      }
      if (mounted) {
        setState(() {
          _busy = false;
          _stage = '已发送';
        });
        showToast(context, '已发送 ${ready.length} 段画板');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$error';
      });
    }
  }

  Future<void> _cleanup() async {
    if (_jobDirectory.isEmpty) return;
    try {
      await Directory(_jobDirectory).delete(recursive: true);
      if (!mounted) return;
      setState(() {
        for (final part in _parts) {
          part.status = _PartStatus.cleaned;
        }
        _jobDirectory = '';
      });
      showToast(context, '已清理本地生成文件');
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  void _cancel() {
    if (!_busy) return;
    setState(() => _cancelled = true);
  }

  String _formatTime(double seconds) {
    final total = seconds.round();
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxSeconds = (_probe?.durationMs ?? 0) / 1000;
    return Scaffold(
      appBar: AppBar(
        title: const Text('导入视频'),
        bottom: _busy
            ? PreferredSize(
                preferredSize: const Size.fromHeight(18),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
              )
            : null,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
        children: [
          if (_resolving)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_tools == null)
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  Platform.isIOS
                      ? '视频导入在 iOS 上暂不可用，请使用 Windows 或 Android 设备。'
                      : '未找到 ffmpeg。请在「设置 → 视频工具」中选择 ffmpeg 与 ffprobe 的路径。',
                ),
              ),
            ),
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.video_file_outlined),
                  title: Text(
                    _videoPath == null ? '选择视频文件' : _videoName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _probe == null
                        ? '支持常见格式；源文件不超过 2 GiB'
                        : '${_probe!.width}×${_probe!.height} · '
                              '${_formatTime(_probe!.durationMs / 1000)} · '
                              '${_probe!.codec}'
                              '${_probe!.isHdr ? ' · HDR→SDR' : ''}'
                              '${_probe!.hasAudio ? '' : ' · 无音轨'}',
                  ),
                  trailing: _probing
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: _busy ? null : _pickVideo,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '每秒帧数',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        SegmentedButton<int>(
                          segments: const <ButtonSegment<int>>[
                            ButtonSegment<int>(value: 15, label: Text('15fps')),
                            ButtonSegment<int>(value: 12, label: Text('12fps')),
                          ],
                          selected: <int>{_fps},
                          onSelectionChanged: _busy
                              ? null
                              : (value) => setState(() => _fps = value.first),
                        ),
                      ],
                    ),
                  ),
                  SwitchListTile.adaptive(
                    dense: true,
                    title: Text('相机式曝光', style: theme.textTheme.bodyMedium),
                    subtitle: Text(
                      '180° 快门合成，运动更连贯；可能出现拖影',
                      style: theme.textTheme.bodySmall,
                    ),
                    value: _exposure,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _exposure = value),
                  ),
                  if (maxSeconds > 0) ...[
                    _sliderRow(
                      label: '开始',
                      value: _startSeconds,
                      display: _formatTime(_startSeconds),
                      min: 0,
                      max: (maxSeconds - .5).clamp(.5, maxSeconds),
                      divisions: 200,
                      onChanged: (value) => setState(() {
                        _startSeconds = value;
                        final remaining = maxSeconds - value;
                        if (_durationSeconds > remaining) {
                          _durationSeconds = remaining;
                        }
                      }),
                    ),
                    _sliderRow(
                      label: '时长',
                      value: _durationSeconds,
                      display: _formatTime(_durationSeconds),
                      min: .5,
                      max: (maxSeconds - _startSeconds).clamp(.5, maxSeconds),
                      divisions: 200,
                      onChanged: (value) => setState(
                        () => _durationSeconds = value.clamp(
                          .5,
                          maxSeconds - _startSeconds,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '共 ${_segments.length} 段，每段最多 10 分钟；'
                              '按顺序分别发送',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => setState(() {
                                    _startSeconds = 0;
                                    _durationSeconds = maxSeconds;
                                  }),
                            child: const Text('整段'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.folder_outlined),
                    title: Text('生成目录', style: theme.textTheme.bodyMedium),
                    subtitle: Text(
                      _outputRoot.isEmpty ? '（默认）' : _outputRoot,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: '选择目录',
                      onPressed: _busy ? null : _pickOutputDirectory,
                      icon: const Icon(Icons.drive_folder_upload_outlined),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_parts.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final part in _parts)
              Card(
                elevation: 0,
                color: theme.colorScheme.surfaceContainerLow,
                child: ListTile(
                  leading: _thumbnail(part, theme),
                  title: Text(
                    '第 ${part.segment.index + 1} 段 · '
                    '${_formatTime(part.segment.startMs / 1000)}'
                    '–${_formatTime(part.segment.endMs / 1000)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        part.result == null
                            ? part.status.label
                            : '${part.status.label} · '
                                  '${part.result!.board.frameCount} 帧 · '
                                  '${(part.result!.board.byteCount / 1024 / 1024).toStringAsFixed(1)} MB',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (part.status == _PartStatus.converting ||
                          part.status == _PartStatus.uploading)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: TbLinearProgress(
                            value: part.progress <= 0 ? null : part.progress,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _error,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              if (_busy)
                Expanded(
                  child: OutlinedButton(
                    onPressed: _cancel,
                    child: const Text('取消'),
                  ),
                )
              else if (_parts.any((part) => part.status == _PartStatus.sent))
                Expanded(
                  child: OutlinedButton(
                    onPressed: _cleanup,
                    child: const Text('清理本地文件'),
                  ),
                )
              else
                const Spacer(),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _busy || !_ready
                      ? null
                      : _parts.any((part) => part.status == _PartStatus.ready)
                      ? _sendAll
                      : _generate,
                  icon: Icon(
                    _parts.any((part) => part.status == _PartStatus.ready)
                        ? Icons.send_outlined
                        : Icons.movie_filter_outlined,
                  ),
                  label: Text(
                    _busy
                        ? _stage
                        : _parts.any((part) => part.status == _PartStatus.ready)
                        ? '发送全部'
                        : '生成画板',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumbnail(_PartState part, ThemeData theme) {
    final bytes = part.posterBytes;
    if (bytes == null) {
      return CircleAvatar(
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        child: const Icon(Icons.movie_outlined, size: 20),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.memory(bytes, width: 44, height: 44, fit: BoxFit.cover),
    );
  }

  Widget _sliderRow({
    required String label,
    required double value,
    required String display,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          SizedBox(width: 40, child: Text(label)),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: _busy ? null : onChanged,
            ),
          ),
          SizedBox(width: 48, child: Text(display, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}

enum _PartStatus {
  pending('等待生成'),
  converting('正在生成'),
  ready('待发送'),
  uploading('正在上传'),
  sending('正在发送'),
  sent('已发送'),
  failed('失败'),
  cleaned('已清理');

  const _PartStatus(this.label);
  final String label;
}

class _PartState {
  _PartState({required this.segment});

  final VideoSegment segment;
  _PartStatus status = _PartStatus.pending;
  String stage = '';
  double progress = 0;
  VideoBoardResult? result;
  Uint8List? posterBytes;
}
