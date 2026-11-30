import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'video_tools.dart';

/// Stream/colour facts the frame pipeline needs from `ffprobe`.
class VideoProbe {
  const VideoProbe({
    required this.durationMs,
    required this.width,
    required this.height,
    required this.videoStreamIndex,
    required this.codec,
    required this.pixelFormat,
    required this.hasAudio,
    required this.colorSpace,
    required this.colorTransfer,
    required this.colorPrimaries,
    required this.colorRange,
    required this.rotated,
  });

  final int durationMs;
  final int width;
  final int height;
  final int videoStreamIndex;
  final String codec;
  final String pixelFormat;
  final bool hasAudio;
  final String colorSpace;
  final String colorTransfer;
  final String colorPrimaries;
  final String colorRange;
  final bool rotated;

  bool get isHdr =>
      colorTransfer == 'smpte2084' || colorTransfer == 'arib-std-b67';

  Map<String, Object?> toJson() => <String, Object?>{
    'durationMs': durationMs,
    'width': width,
    'height': height,
    'codec': codec,
    'pixelFormat': pixelFormat,
    'hasAudio': hasAudio,
    'colorTransfer': colorTransfer,
    'hdr': isHdr,
  };

  /// Serialises the colour plan into the ffmpeg `-vf` prefix.
  ///
  /// SDR BT.709 input stays untouched; HDR is tonemapped through zimg so the
  /// SDR board keeps its dynamic range instead of clipping highlights.
  String get colorFilter {
    if (!isHdr) return '';
    final space = colorSpace.isEmpty || colorSpace == 'unknown' ? 'bt2020nc' : colorSpace;
    final primaries =
        colorPrimaries.isEmpty || colorPrimaries == 'unknown' ? 'bt2020' : colorPrimaries;
    final range = colorRange == 'pc' || colorRange == 'jpeg' ? 'pc' : 'tv';
    final transfer = colorTransfer;
    return 'zscale=min=$space:pin=$primaries:tin=$transfer:rin=$range'
        ':t=linear:npl=100,format=gbrpf32le,'
        'zscale=p=bt709,tonemap=tonemap=mobius:param=0.3:desat=2,'
        'zscale=t=bt709:m=gbr:r=pc:d=error_diffusion,format=gbrp,';
  }
}

class VideoProbeException implements Exception {
  VideoProbeException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Reads stream metadata with `ffprobe`, falling back to parsing `ffmpeg -i`.
Future<VideoProbe> probeVideo(VideoTools tools, String path) async {
  if (tools.canProbe) {
    final result = await Process.run(tools.ffprobe!, [
      '-v',
      'error',
      '-print_format',
      'json',
      '-show_format',
      '-show_streams',
      path,
    ]);
    if (result.exitCode != 0) {
      throw VideoProbeException(_shortError(result.stderr as String));
    }
    return _parseProbeJson(result.stdout as String);
  }
  return _probeWithFfmpeg(tools, path);
}

String _shortError(String raw) {
  final lines = raw
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  final tail = lines.isEmpty ? '' : lines.last;
  return tail.isEmpty ? '无法读取视频信息' : tail;
}

VideoProbe _parseProbeJson(String raw) {
  final decoded = jsonDecode(raw);
  final map = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  final streams = (map['streams'] as List? ?? const <Object?>[])
      .whereType<Map<String, dynamic>>()
      .toList();
  final videos = streams
      .where(
        (stream) =>
            stream['codec_type'] == 'video' &&
            (stream['disposition'] as Map?)?['attached_pic'] != 1,
      )
      .toList();
  if (videos.isEmpty) throw VideoProbeException('需要包含视频画面的本地文件');
  final video = videos.first;
  final format = map['format'] as Map<String, dynamic>? ?? const {};
  final videoDuration = _seconds(video['duration']);
  final formatDuration = _seconds(format['duration']);
  final durationMs = ((formatDuration > 0 ? formatDuration : videoDuration) * 1000).round();
  if (durationMs <= 0) throw VideoProbeException('无法确认视频时长');
  final rotation = _rotation(video);
  return VideoProbe(
    durationMs: durationMs,
    width: (video['width'] as num?)?.toInt() ?? 0,
    height: (video['height'] as num?)?.toInt() ?? 0,
    videoStreamIndex: (video['index'] as num?)?.toInt() ?? 0,
    codec: '${video['codec_name'] ?? ''}',
    pixelFormat: '${video['pix_fmt'] ?? ''}',
    hasAudio: streams.any((stream) => stream['codec_type'] == 'audio'),
    colorSpace: '${video['color_space'] ?? ''}',
    colorTransfer: '${video['color_transfer'] ?? ''}',
    colorPrimaries: '${video['color_primaries'] ?? ''}',
    colorRange: '${video['color_range'] ?? ''}',
    rotated: rotation,
  );
}

double _seconds(Object? value) {
  final parsed = double.tryParse('$value') ?? 0;
  return parsed.isFinite && parsed > 0 ? parsed : 0;
}

bool _rotation(Map<String, dynamic> stream) {
  final tag = stream['tags'] as Map<String, dynamic>?;
  final tagRotation = double.tryParse('${tag?['rotate'] ?? ''}') ?? 0;
  if (tagRotation.abs() % 360 > 0) return true;
  for (final side in (stream['side_data_list'] as List? ?? const <Object?>[])
      .whereType<Map<String, dynamic>>()) {
    final value = double.tryParse('${side['rotation'] ?? ''}') ?? 0;
    if (value.abs() % 360 > 0) return true;
  }
  return false;
}

/// Fallback for installs without `ffprobe`: parse the `ffmpeg -i` banner.
Future<VideoProbe> _probeWithFfmpeg(VideoTools tools, String path) async {
  final result = await Process.run(tools.ffmpeg, ['-hide_banner', '-i', path]);
  final text = '${result.stderr}';
  if (text.contains('No such file') || text.contains('Invalid data')) {
    throw VideoProbeException(_shortError(text));
  }
  final duration = RegExp(r'Duration:\s*(\d+):(\d{2}):(\d{2})\.(\d{2})').firstMatch(text);
  if (duration == null) throw VideoProbeException('无法确认视频时长');
  final durationMs =
      ((int.parse(duration.group(1)!) * 3600 +
                  int.parse(duration.group(2)!) * 60 +
                  int.parse(duration.group(3)!)) *
              1000 +
          int.parse(duration.group(4)!) * 10);
  final video = RegExp(r'Stream #\d+:\d+.*?Video:\s*(\w+).*?(\d{2,5})x(\d{2,5})')
      .firstMatch(text);
  if (video == null) throw VideoProbeException('需要包含视频画面的本地文件');
  final pixFmt = RegExp(r'Video:.*?,\s*(yuv\w+|gbr\w+|rgb\w+)').firstMatch(text);
  return VideoProbe(
    durationMs: durationMs,
    width: int.parse(video.group(2)!),
    height: int.parse(video.group(3)!),
    videoStreamIndex: 0,
    codec: video.group(1)!.toLowerCase(),
    pixelFormat: pixFmt?.group(1) ?? '',
    hasAudio: text.contains(' Audio:'),
    colorSpace: '',
    colorTransfer: '',
    colorPrimaries: '',
    colorRange: '',
    rotated: text.contains('rotation of'),
  );
}
