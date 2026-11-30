import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as raster;

import 'native_video_board.dart';
import 'native_video_decoder.dart';
import 'silent_wav.dart';
import 'video_extractor.dart';
import 'video_probe.dart';
import 'video_tools.dart';

/// One independently publishable part of a long video.
class VideoSegment {
  const VideoSegment({
    required this.index,
    required this.startMs,
    required this.durationMs,
  });

  final int index;
  final int startMs;
  final int durationMs;

  int get endMs => startMs + durationMs;
}

/// A ten-minute cap keeps every part inside one board and one upload; longer
/// selections become several boards sent in order.
const int maxSegmentMs = 600000;

List<VideoSegment> segmentRanges(int startMs, int durationMs) {
  if (startMs < 0 || durationMs <= 0) {
    throw ArgumentError('视频时间范围无效');
  }
  final segments = <VideoSegment>[];
  var offset = 0;
  var index = 0;
  while (offset < durationMs) {
    final length = durationMs - offset > maxSegmentMs
        ? maxSegmentMs
        : durationMs - offset;
    segments.add(
      VideoSegment(index: index, startMs: startMs + offset, durationMs: length),
    );
    offset += length;
    index++;
  }
  return segments;
}

class VideoBoardResult {
  const VideoBoardResult({
    required this.directory,
    required this.board,
    required this.posterPngPath,
    required this.segment,
    required this.fps,
    required this.exposure,
  });

  final String directory;
  final NativeVideoBoard board;
  final String posterPngPath;
  final VideoSegment segment;
  final int fps;
  final bool exposure;
}

/// Orchestrates probe → frames → audio → board for one segment.
///
/// Desktop uses the external ffmpeg tools; Android/iOS use the platform media
/// frameworks through [NativeVideoDecoder]. Both backends produce the same
/// artifacts, so the board writer never needs to know which one ran.
class VideoBoardPipeline {
  VideoBoardPipeline(this.tools);

  final VideoTools? tools;

  bool get usesNative => NativeVideoDecoder.isSupported;

  Future<VideoProbe> probe(String path) async {
    if (usesNative) return NativeVideoDecoder.probe(path);
    final resolved = tools;
    if (resolved == null) throw StateError('未找到 ffmpeg，请先在设置中指定路径');
    return probeVideo(resolved, path);
  }

  Future<VideoBoardResult> buildSegment({
    required String sourcePath,
    required VideoProbe probe,
    required VideoSegment segment,
    required VideoExtractOptions options,
    required String jobDirectory,
    void Function(String stage, double percent)? onStage,
    bool Function()? isCancelled,
  }) async {
    final partDirectory =
        '$jobDirectory${Platform.pathSeparator}part-${segment.index.toString().padLeft(3, '0')}';
    final partDir = Directory(partDirectory);
    if (await partDir.exists()) await partDir.delete(recursive: true);
    await partDir.create(recursive: true);

    onStage?.call('提取音轨', 0.02);
    final String audioPath;
    if (usesNative) {
      final extracted = await NativeVideoDecoder.extractAudio(
        source: sourcePath,
        outputDirectory: partDirectory,
        options: options,
        hasAudio: probe.hasAudio,
        isCancelled: isCancelled,
      );
      audioPath = extracted ?? await writeSilentWav(partDirectory, segment.durationMs);
    } else {
      final extractor = VideoFrameExtractor(_requireTools());
      audioPath = await extractor.extractAudio(
        source: sourcePath,
        outputDirectory: partDirectory,
        probe: probe,
        options: options,
        onStage: (stage) => onStage?.call(stage, 0.04),
        isCancelled: isCancelled,
      );
    }

    onStage?.call('解码画面', 0.06);
    final List<String> frames;
    if (usesNative) {
      frames = await NativeVideoDecoder.extractFrames(
        source: sourcePath,
        outputDirectory: partDirectory,
        options: options,
        onProgress: (done, total) {
          onStage?.call(
            '解码画面 $done/$total',
            0.06 + 0.55 * (done / (total == 0 ? 1 : total)),
          );
        },
        isCancelled: isCancelled,
      );
    } else {
      frames = await VideoFrameExtractor(_requireTools()).extractFrames(
        source: sourcePath,
        outputDirectory: partDirectory,
        probe: probe,
        options: options,
        onProgress: (done, total) {
          onStage?.call(
            '解码画面 $done/$total',
            0.06 + 0.55 * (done / (total == 0 ? 1 : total)),
          );
        },
        isCancelled: isCancelled,
      );
    }

    onStage?.call('生成预览图', 0.63);
    final posterPath = '$partDirectory${Platform.pathSeparator}poster.png';
    final firstFrame = await File(frames.first).readAsBytes();
    final decoded = raster.decodeJpg(firstFrame);
    if (decoded == null) throw VideoExtractException('无法生成预览图');
    final posterBytes = raster.encodePng(decoded);
    await File(posterPath).writeAsBytes(posterBytes);

    onStage?.call('打包画板', 0.66);
    final board = await buildNativeVideoBoard(
      width: 1920,
      height: 1080,
      fps: options.fps,
      durationMs: segment.durationMs,
      framePaths: frames,
      audioPath: audioPath,
      outputZipPath: '$partDirectory${Platform.pathSeparator}video-board.zip',
      screenshotPng: posterBytes,
      onProgress: (percent) => onStage?.call('打包画板', 0.66 + 0.3 * percent),
      isCancelled: isCancelled,
    );
    onStage?.call('画板已生成', 1);
    return VideoBoardResult(
      directory: partDirectory,
      board: board,
      posterPngPath: posterPath,
      segment: segment,
      fps: options.fps,
      exposure: options.exposure,
    );
  }

  VideoTools _requireTools() {
    final resolved = tools;
    if (resolved == null) throw StateError('未找到 ffmpeg，请先在设置中指定路径');
    return resolved;
  }

  /// Removes every generated artifact of one job; the source video is never
  /// touched and the call only accepts directories inside the jobs root.
  Future<void> deleteJobDirectory(String jobDirectory, String jobsRoot) async {
    final directory = Directory(jobDirectory).absolute.path;
    final root = Directory(jobsRoot).absolute.path;
    if (!directory.startsWith(root) || directory == root) {
      throw StateError('拒绝清理任务目录以外的路径');
    }
    final dir = Directory(directory);
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

/// Writes a small PNG poster for the panel from a JPEG frame.
Future<Uint8List> posterFromJpeg(Uint8List jpeg) async {
  final decoded = raster.decodeJpg(jpeg);
  if (decoded == null) throw VideoExtractException('无法读取画面');
  return raster.encodePng(decoded);
}
