import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'video_extractor.dart';
import 'video_probe.dart';

/// Android/iOS decoder backed by the platform media frameworks.
///
/// The channel mirrors the desktop extractor: probe → frames → audio. It is
/// used when [isSupported] is true, which keeps the whole pipeline identical
/// on every platform while the implementation stays native.
class NativeVideoDecoder {
  NativeVideoDecoder._();

  static const MethodChannel _channel = MethodChannel('cn.com.loshop.zhongyu_toolbox/video');

  /// iOS 暂不提供视频画板（媒体框架无法稳定逐帧解码），界面会直接提示不可用。
  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// 通道未注册（旧 APK / 平台不支持）时给出可读提示，而不是 MissingPluginException。
  static Future<void> _ensureChannel() async {
    try {
      final ready = await _channel.invokeMethod<bool>('available');
      if (ready == true) return;
    } on MissingPluginException {
      throw VideoProbeException('当前安装包没有视频导入解码通道，请更新 APK。');
    } on PlatformException catch (error) {
      throw VideoProbeException(error.message ?? '视频解码通道不可用。');
    }
    throw VideoProbeException('当前安装包没有视频导入解码通道，请更新 APK。');
  }

  static Future<VideoProbe> probe(String path) async {
    await _ensureChannel();
    final result = await _channel.invokeMethod<Map<Object?, Object?>>('probe', {
      'path': path,
    });
    if (result == null) throw VideoProbeException('无法读取视频信息');
    int read(String key) => int.tryParse('${result[key] ?? 0}') ?? 0;
    String text(String key) => '${result[key] ?? ''}';
    return VideoProbe(
      durationMs: read('durationMs'),
      width: read('width'),
      height: read('height'),
      videoStreamIndex: 0,
      codec: text('codec'),
      pixelFormat: '',
      hasAudio: result['hasAudio'] == true,
      colorSpace: '',
      colorTransfer: text('colorTransfer'),
      colorPrimaries: '',
      colorRange: '',
      rotated: result['rotated'] == true,
    );
  }

  /// Decodes the range into `frames/000001.jpg…` and returns the file paths.
  static Future<List<String>> extractFrames({
    required String source,
    required String outputDirectory,
    required VideoExtractOptions options,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    await _ensureChannel();
    final frameDir = Directory('$outputDirectory${Platform.pathSeparator}frames');
    if (await frameDir.exists()) await frameDir.delete(recursive: true);
    await frameDir.create(recursive: true);
    final total = options.frameCount;
    // Progress arrives as platform callbacks while the call itself is pending.
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress') {
        final done = call.arguments is int ? call.arguments as int : 0;
        onProgress?.call(done, total);
      }
      return null;
    });
    try {
      final count = await _channel.invokeMethod<int>('extractFrames', {
        'path': source,
        'outputDirectory': frameDir.path,
        'startMs': options.startMs,
        'durationMs': options.durationMs,
        'fps': options.fps,
        'exposure': options.exposure,
      });
      if ((count ?? 0) <= 0) throw VideoExtractException('没有解码出任何画面');
    } finally {
      _channel.setMethodCallHandler(null);
    }
    final files = await frameDir
        .list()
        .where((entity) => entity is File && entity.path.endsWith('.jpg'))
        .cast<File>()
        .map((file) => file.path)
        .toList()
      ..sort();
    if (files.isEmpty) throw VideoExtractException('没有解码出任何画面');
    return files;
  }

  /// Copies the audio track into `audio.m4a`; returns null when the source has
  /// no audio so the caller can synthesise a silent track instead.
  static Future<String?> extractAudio({
    required String source,
    required String outputDirectory,
    required VideoExtractOptions options,
    required bool hasAudio,
    bool Function()? isCancelled,
  }) async {
    if (!hasAudio) return null;
    await _ensureChannel();
    final target = '$outputDirectory${Platform.pathSeparator}audio.m4a';
    final file = File(target);
    if (await file.exists()) await file.delete();
    final ok = await _channel.invokeMethod<bool>('extractAudio', {
      'path': source,
      'outputPath': target,
      'startMs': options.startMs,
      'durationMs': options.durationMs,
    });
    if (ok != true || !await file.exists()) {
      throw VideoExtractException('音轨提取失败');
    }
    return target;
  }
}

