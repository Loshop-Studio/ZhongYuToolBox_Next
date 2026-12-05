import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/board/video/video_board_pipeline.dart';
import 'package:zhongyu_toolbox/features/qa/board/video/video_extractor.dart';
import 'package:zhongyu_toolbox/features/qa/board/video/video_tools.dart';
import 'package:zy_board_renderer/board_renderer.dart';

/// 端到端回归：本机 ffmpeg 存在时，生成 4 秒测试视频并跑完整条视频画板流水线。
/// 没有 ffmpeg 的机器上自动跳过，不影响 CI。
void main() {
  test('video pipeline builds a readable board', () async {
    final tools = await VideoTools.resolve();
    if (tools == null) {
      // ignore: avoid_print
      print('跳过：本机没有 ffmpeg');
      return;
    }
    final directory = await Directory.systemTemp.createTemp('zy-video-e2e-');
    addTearDown(() async {
      try {
        await directory.delete(recursive: true);
      } catch (_) {}
    });
    final source = '${directory.path}${Platform.pathSeparator}source.mp4';
    final make = await Process.run(tools.ffmpeg, <String>[
      '-hide_banner',
      '-loglevel',
      'error',
      '-y',
      '-f',
      'lavfi',
      '-i',
      'testsrc2=size=640x360:rate=30:duration=4',
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:duration=4',
      // 故意让音频成为 0 号流、视频成为 1 号流：覆盖“绝对流序号被当成 0:v:N”的回归。
      '-map',
      '1:a:0',
      '-map',
      '0:v:0',
      '-c:v',
      'libx264',
      '-preset',
      'ultrafast',
      '-c:a',
      'aac',
      '-shortest',
      source,
    ]);
    expect(make.exitCode, 0, reason: '无法生成测试视频：${make.stderr}');

    final pipeline = VideoBoardPipeline(tools);
    final probe = await pipeline.probe(source);
    expect(probe.durationMs, greaterThan(3000));
    expect(probe.hasAudio, isTrue);

    final result = await pipeline.buildSegment(
      sourcePath: source,
      probe: probe,
      segment: const VideoSegment(index: 0, startMs: 0, durationMs: 3000),
      options: const VideoExtractOptions(
        fps: 12,
        startMs: 0,
        durationMs: 3000,
        exposure: true,
      ),
      jobDirectory: directory.path,
    );
    expect(result.board.frameCount, 36);
    final bytes = await File(result.board.zipPath).readAsBytes();
    final archive = BoardArchive.open('video.zip', bytes);
    final page = archive.current as BlackboardPage;
    expect(page.pageAudio.durationMs, 3000);
    expect(page.artwork.length, 1, reason: '视频画板是单图元换图');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
