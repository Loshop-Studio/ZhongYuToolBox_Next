import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../../core/storage/local_store.dart';

/// Resolved external media tools used by the video board pipeline.
///
/// Windows and desktop Linux/macOS spawn `ffmpeg`/`ffprobe` as processes;
/// Android and iOS use the platform channel instead and therefore return null
/// here. Users can override both paths from 设置 → 视频工具.
class VideoTools {
  const VideoTools({required this.ffmpeg, this.ffprobe});

  final String ffmpeg;
  final String? ffprobe;

  bool get canProbe => ffprobe != null && ffprobe!.isNotEmpty;

  static const String settingsFfmpeg = 'zy_ffmpeg_path';
  static const String settingsFfprobe = 'zy_ffprobe_path';

  /// Well-known Windows installs, checked when the settings are still empty.
  static const List<String> _ffmpegCandidates = <String>[
    r'C:\Program Files\bilidown\resources\bin\ffmpeg.exe',
    r'C:\ffmpeg\bin\ffmpeg.exe',
    r'C:\Program Files\ffmpeg\bin\ffmpeg.exe',
  ];

  static const List<String> _ffprobeCandidates = <String>[
    r'C:\Users\losho\AppData\Local\GhostDownloader\FFmpeg\ffprobe.exe',
    r'C:\Program Files\bilidown\resources\bin\ffprobe.exe',
    r'C:\ffmpeg\bin\ffprobe.exe',
    r'C:\Program Files\ffmpeg\bin\ffprobe.exe',
  ];

  /// Settings value first, then well-known locations, then PATH.
  static Future<VideoTools?> resolve() async {
    if (kIsWeb || (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS)) {
      return null;
    }
    final store = LocalStore.instance;
    final configuredFfmpeg = store.getString(settingsFfmpeg) ?? '';
    final configuredFfprobe = store.getString(settingsFfprobe) ?? '';
    final ffmpeg = await _pick(configuredFfmpeg, _ffmpegCandidates, 'ffmpeg');
    if (ffmpeg == null) return null;
    final ffprobe = await _pick(configuredFfprobe, _ffprobeCandidates, 'ffprobe');
    return VideoTools(ffmpeg: ffmpeg, ffprobe: ffprobe);
  }

  static Future<String?> _pick(
    String configured,
    List<String> candidates,
    String name,
  ) async {
    if (configured.isNotEmpty && await File(configured).exists()) {
      return configured;
    }
    for (final candidate in candidates) {
      if (await File(candidate).exists()) return candidate;
    }
    return _fromPath(name);
  }

  static Future<String?> _fromPath(String name) async {
    try {
      final result = await Process.run(
        Platform.isWindows ? 'where' : 'which',
        [name],
      );
      if (result.exitCode != 0) return null;
      final first = (result.stdout as String)
          .split(RegExp(r'\r?\n'))
          .map((line) => line.trim())
          .firstWhere((line) => line.isNotEmpty, orElse: () => '');
      return first.isEmpty ? null : first;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> savePaths({required String ffmpeg, required String ffprobe}) async {
    final store = LocalStore.instance;
    if (ffmpeg.isNotEmpty) await store.setString(settingsFfmpeg, ffmpeg);
    if (ffprobe.isNotEmpty) await store.setString(settingsFfprobe, ffprobe);
    return (await resolve()) != null;
  }
}
