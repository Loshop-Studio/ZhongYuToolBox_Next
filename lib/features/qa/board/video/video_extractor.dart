import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'video_probe.dart';
import 'video_tools.dart';

/// Frame/audio extraction options shared by the panel and the pipeline.
class VideoExtractOptions {
  const VideoExtractOptions({
    required this.fps,
    required this.startMs,
    required this.durationMs,
    this.exposure = false,
    this.audioBitrateKbps = 128,
  });

  /// 12 or 15 — the rates the native player can animate reliably.
  final int fps;
  final int startMs;
  final int durationMs;

  /// 180-degree shutter exposure (= camera-style motion blur).
  final bool exposure;
  final int audioBitrateKbps;

  int get frameCount =>
      (durationMs * fps / 1000).ceil().clamp(1, 1 << 20);
}

class VideoExtractException implements Exception {
  VideoExtractException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Runs the external converter. Every command is argument-vector based (never
/// a shell string) and every child process is killed on cancellation.
class VideoFrameExtractor {
  VideoFrameExtractor(this.tools);

  final VideoTools tools;

  /// Writes `frames/000001.jpg…` into [outputDirectory] and returns their paths.
  Future<List<String>> extractFrames({
    required String source,
    required String outputDirectory,
    required VideoProbe probe,
    required VideoExtractOptions options,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final frameDir = Directory('$outputDirectory${Platform.pathSeparator}frames');
    if (await frameDir.exists()) await frameDir.delete(recursive: true);
    await frameDir.create(recursive: true);
    final total = options.frameCount;
    final filters = <String>[
      if (probe.colorFilter.isNotEmpty) probe.colorFilter,
      if (options.exposure) ...<String>[
        'fps=60',
        _exposureBlend(options.fps),
        'fps=${options.fps}',
      ] else 'fps=${options.fps}',
      'scale=1920:1080:force_original_aspect_ratio=decrease:flags=lanczos',
      'pad=1920:1080:(ow-iw)/2:(oh-ih)/2:color=black',
      'setsar=1',
      'format=yuvj420p',
    ];
    final separator = Platform.pathSeparator;
    final args = <String>[
      '-hide_banner',
      '-nostdin',
      '-y',
      '-ss',
      (options.startMs / 1000).toStringAsFixed(3),
      '-t',
      (options.durationMs / 1000).toStringAsFixed(3),
      '-i',
      source,
      '-map',
      // 0:v:N 的 N 是“第几个视频流”，不是文件里的绝对流序号；
      // 音频在前、视频在后的文件用绝对序号会得到 "matches no streams"。
      '0:v:0',
      '-an',
      '-vf',
      filters.join(','),
      '-q:v',
      '3',
      '-f',
      'image2',
      '${frameDir.path}$separator%06d.jpg',
      '-progress',
      'pipe:1',
      '-nostats',
    ];
    final exit = await _run(
      tools.ffmpeg,
      args,
      onStdout: (line) {
        final match = RegExp(r'^frame=(\d+)').firstMatch(line);
        if (match != null) {
          final done = int.parse(match.group(1)!);
          onProgress?.call(done > total ? total : done, total);
        }
      },
      isCancelled: isCancelled,
      failureMessage: '视频解码失败，请检查文件格式或更换编码',
    );
    if (exit != 0) throw VideoExtractException('视频解码失败，请检查文件格式');
    final files = await frameDir
        .list()
        .where((entity) => entity is File && entity.path.endsWith('.jpg'))
        .cast<File>()
        .map((file) => file.path)
        .toList()
      ..sort();
    if (files.isEmpty) throw VideoExtractException('没有解码出任何画面，请更换视频');
    return files;
  }

  /// Extracts the selected range as MP3; generates silence when the source has
  /// no audio track so the board always has a playable timeline.
  Future<String> extractAudio({
    required String source,
    required String outputDirectory,
    required VideoProbe probe,
    required VideoExtractOptions options,
    void Function(String stage)? onStage,
    bool Function()? isCancelled,
  }) async {
    final output = '$outputDirectory${Platform.pathSeparator}audio.mp3';
    final target = File(output);
    if (await target.exists()) await target.delete();
    final duration = options.durationMs;
    final start = (options.startMs / 1000).toStringAsFixed(3);
    final length = (duration / 1000).toStringAsFixed(3);
    final filters =
        'aresample=44100,aformat=channel_layouts=stereo,apad,'
        'atrim=end_sample=${(duration * 44100 / 1000).round()}';
    final args = <String>[
      '-hide_banner',
      '-nostdin',
      '-y',
      if (probe.hasAudio) ...<String>['-ss', start, '-t', length, '-i', source],
      if (!probe.hasAudio) ...<String>[
        '-f',
        'lavfi',
        '-i',
        'anullsrc=r=44100:cl=stereo',
        '-t',
        length,
      ],
      if (probe.hasAudio) ...<String>['-map', '0:a:0'],
      '-vn',
      '-af',
      filters,
      '-ar',
      '44100',
      '-ac',
      '2',
      '-c:a',
      'libmp3lame',
      '-b:a',
      probe.hasAudio ? '${options.audioBitrateKbps}k' : '32k',
      output,
    ];
    onStage?.call(probe.hasAudio ? '提取原音轨' : '生成等长静音轨');
    final exit = await _run(
      tools.ffmpeg,
      args,
      isCancelled: isCancelled,
      failureMessage: '音轨处理失败',
    );
    if (exit != 0 || !await target.exists()) {
      throw VideoExtractException('音轨处理失败，请检查源视频的音频编码');
    }
    return output;
  }

  /// Weighted blend approximating a 180° shutter at [fps] after resampling to
  /// 60 Hz: two or three source samples per output frame, centred on the frame.
  String _exposureBlend(int fps) {
    if (fps == 15) {
      return "tmix=frames=2:weights='0.5 0.5'";
    }
    return "tmix=frames=3:weights='0.25 0.5 0.25'";
  }

  Future<int> _run(
    String executable,
    List<String> args, {
    void Function(String line)? onStdout,
    bool Function()? isCancelled,
    required String failureMessage,
  }) async {
    if (isCancelled?.call() ?? false) {
      throw VideoExtractException('已取消');
    }
    final process = await Process.start(executable, args);
    final stderr = StringBuffer();
    var cancelled = false;
    final watcher = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (isCancelled?.call() ?? false) {
        cancelled = true;
        process.kill(ProcessSignal.sigkill);
      }
    });
    final stdoutDone = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          onStdout?.call(line);
        })
        .asFuture<void>();
    final stderrDone = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(stderr.writeln)
        .asFuture<void>();
    final exit = await process.exitCode;
    watcher.cancel();
    await Future.wait(<Future<void>>[stdoutDone, stderrDone]);
    if (cancelled || (isCancelled?.call() ?? false)) {
      throw VideoExtractException('已取消');
    }
    if (exit != 0) {
      final message = _tail(stderr.toString());
      throw VideoExtractException(message.isEmpty ? failureMessage : message);
    }
    return exit;
  }

  /// 取最后一条有信息量的 stderr：跳过进度行和笼统的 "Conversion failed!"。
  String _tail(String value) {
    final lines = value
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .where((line) => !line.startsWith('frame='))
        .where((line) => !line.startsWith('video:'))
        .where((line) => line != 'Conversion failed!')
        .where((line) => !line.startsWith('To ignore this'))
        .toList();
    if (lines.isEmpty) return '';
    final last = lines.last;
    return last.length > 180 ? last.substring(last.length - 180) : last;
  }
}
