import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:media_kit/media_kit.dart';

import '../video/video_tools.dart';

/// Metadata read from a local audio file.
class AudioInfo {
  const AudioInfo({
    required this.durationMs,
    this.title = '',
    this.artist = '',
    this.album = '',
    this.cover,
  });

  final int durationMs;
  final String title;
  final String artist;
  final String album;
  final Uint8List? cover;

  bool get hasTags => title.isNotEmpty || artist.isNotEmpty || album.isNotEmpty;
}

/// Audio bytes ready for the board archive.
class PreparedAudio {
  const PreparedAudio({required this.bytes, required this.extension});

  final Uint8List bytes;
  final String extension;
}

/// Reads duration (media_kit) and, when `ffprobe` is available, ID3 tags.
Future<AudioInfo> readAudioInfo(String path, {VideoTools? tools}) async {
  final durationMs = await _probeDuration(path, tools: tools);
  var title = '';
  var artist = '';
  var album = '';
  if (tools != null && tools.canProbe) {
    try {
      final result = await Process.run(tools.ffprobe!, [
        '-v',
        'error',
        '-print_format',
        'json',
        '-show_format',
        path,
      ]);
      if (result.exitCode == 0) {
        final decoded = jsonDecode(result.stdout as String);
        Map<dynamic, dynamic>? tags;
        if (decoded is Map) {
          final format = decoded['format'];
          if (format is Map) {
            final rawTags = format['tags'];
            if (rawTags is Map) tags = rawTags;
          }
        }
        String pick(List<String> keys) {
          if (tags == null) return '';
          for (final entry in tags.entries) {
            final key = entry.key.toString().toLowerCase();
            if (keys.contains(key)) return entry.value.toString().trim();
          }
          return '';
        }

        title = pick(const <String>['title', 'ti']);
        artist = pick(const <String>['artist', 'ar']);
        album = pick(const <String>['album', 'al']);
      }
    } catch (_) {
      // Tags are optional; duration alone is enough to build a board.
    }
  }
  Uint8List? cover;
  if (tools != null) {
    cover = await _extractCover(path, tools);
  }
  return AudioInfo(
    durationMs: durationMs,
    title: title,
    artist: artist,
    album: album,
    cover: cover,
  );
}

Future<int> _probeDuration(String path, {VideoTools? tools}) async {
  final player = Player();
  try {
    await player.open(Media(path), play: false);
    final duration = await player.stream.duration
        .firstWhere((value) => value > Duration.zero)
        .timeout(const Duration(seconds: 12));
    final ms = duration.inMilliseconds;
    if (ms > 0) return ms;
  } catch (_) {
    // Fall through to ffprobe.
  } finally {
    await player.dispose();
  }
  if (tools != null && tools.canProbe) {
    final result = await Process.run(tools.ffprobe!, [
      '-v',
      'error',
      '-show_entries',
      'format=duration',
      '-of',
      'default=nw=1:nk=1',
      path,
    ]);
    final seconds = double.tryParse('${result.stdout}'.trim()) ?? 0;
    if (seconds > 0) return (seconds * 1000).round();
  }
  throw StateError('无法读取音频时长，请换一个文件');
}

/// Pulls an embedded cover out of the file through ffmpeg (best effort).
Future<Uint8List?> _extractCover(String path, VideoTools tools) async {
  final temp = Directory.systemTemp.createTempSync('zy-cover-');
  final target = '${temp.path}${Platform.pathSeparator}cover.png';
  try {
    final result = await Process.run(tools.ffmpeg, [
      '-hide_banner',
      '-nostdin',
      '-y',
      '-i',
      path,
      '-map',
      '0:v:0',
      '-frames:v',
      '1',
      target,
    ]);
    final file = File(target);
    if (result.exitCode == 0 && await file.exists()) {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    }
  } catch (_) {
    // No embedded artwork.
  } finally {
    try {
      await temp.delete(recursive: true);
    } catch (_) {}
  }
  return null;
}

/// Keeps the original bytes in 原音 mode; re-encodes to MP3 when a bitrate is
/// requested and ffmpeg is available (mobile without ffmpeg keeps the source).
Future<PreparedAudio> prepareAudioBytes(
  String path, {
  int? bitrateKbps,
  VideoTools? tools,
  void Function(String stage)? onStage,
}) async {
  final file = File(path);
  final extension = _extension(path);
  if (bitrateKbps == null || tools == null) {
    return PreparedAudio(bytes: await file.readAsBytes(), extension: extension);
  }
  if (extension == 'mp3' && bitrateKbps == 320) {
    return PreparedAudio(bytes: await file.readAsBytes(), extension: extension);
  }
  final temp = Directory.systemTemp.createTempSync('zy-audio-');
  final target = '${temp.path}${Platform.pathSeparator}audio.mp3';
  try {
    onStage?.call('重编码音频');
    final result = await Process.run(tools.ffmpeg, [
      '-hide_banner',
      '-nostdin',
      '-y',
      '-i',
      path,
      '-vn',
      '-ac',
      '2',
      '-ar',
      '44100',
      '-c:a',
      'libmp3lame',
      '-b:a',
      '${bitrateKbps}k',
      target,
    ]);
    final out = File(target);
    if (result.exitCode == 0 && await out.exists()) {
      return PreparedAudio(bytes: await out.readAsBytes(), extension: 'mp3');
    }
  } catch (_) {
    // Fall back to the untouched source file.
  } finally {
    try {
      await temp.delete(recursive: true);
    } catch (_) {}
  }
  return PreparedAudio(bytes: await file.readAsBytes(), extension: extension);
}

String _extension(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0 || dot == path.length - 1) return 'mp3';
  final value = path.substring(dot + 1).toLowerCase();
  return RegExp(r'^[a-z0-9]{1,5}$').hasMatch(value) ? value : 'mp3';
}
