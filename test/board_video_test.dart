import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as raster;
import 'package:zhongyu_toolbox/features/qa/board/video/native_video_board.dart';
import 'package:zhongyu_toolbox/features/qa/board/video/silent_wav.dart';
import 'package:zhongyu_toolbox/features/qa/board/video/video_board_pipeline.dart';
import 'package:zy_board_renderer/board_renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('segments split at ten minutes and cover the whole range', () {
    final one = segmentRanges(5000, 60000);
    expect(one.length, 1);
    expect(one.first.startMs, 5000);
    final many = segmentRanges(0, 1500000);
    expect(many.length, 3);
    expect(many[0].durationMs, maxSegmentMs);
    expect(many[2].startMs, 1200000);
    expect(many[2].durationMs, 300000);
    expect(many.fold<int>(0, (sum, part) => sum + part.durationMs), 1500000);
  });

  test('silent wav has a valid header for the requested duration', () {
    final bytes = buildSilentWav(1000, sampleRate: 8000);
    expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
    expect(bytes.length, 44 + 8000 * 2);
  });

  test('video board archive is readable and carries the audio timeline', () async {
    final directory = await Directory.systemTemp.createTemp('zy-video-');
    addTearDown(() async {
      try {
        await directory.delete(recursive: true);
      } catch (_) {}
    });
    final image = raster.Image(width: 64, height: 36);
    raster.fill(image, color: raster.ColorRgb8(20, 30, 40));
    final frame = raster.encodeJpg(image, quality: 80);
    final frames = <String>[];
    for (var i = 0; i < 3; i++) {
      final path = '${directory.path}${Platform.pathSeparator}f$i.jpg';
      await File(path).writeAsBytes(frame);
      frames.add(path);
    }
    final audio = '${directory.path}${Platform.pathSeparator}a.wav';
    await File(audio).writeAsBytes(buildSilentWav(3000, sampleRate: 8000));
    final poster = raster.encodePng(image);
    final board = await buildNativeVideoBoard(
      width: 1920,
      height: 1080,
      fps: 15,
      durationMs: 3000,
      framePaths: frames,
      audioPath: audio,
      outputZipPath: '${directory.path}${Platform.pathSeparator}board.zip',
      screenshotPng: poster,
    );
    expect(board.frameCount, 3);
    final bytes = await File(board.zipPath).readAsBytes();
    expect(bytes.length, greaterThan(1000));    final archive = BoardArchive.open('video.zip', bytes);
    expect(archive.current, isA<BlackboardPage>());
    final page = archive.current as BlackboardPage;
    expect(page.pageAudio.durationMs, 3000);
    expect(page.artwork, isNotEmpty);
  });
}
