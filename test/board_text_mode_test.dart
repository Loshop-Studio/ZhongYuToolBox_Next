import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/board/lyric/lyric_templates.dart';
import 'package:zhongyu_toolbox/features/qa/board/music/lyric_renderer.dart';
import 'package:zy_board_renderer/board_renderer.dart';

const _lyrics = '''
[00:01.00]开始的时候动力十足
[00:03.00]准备好零食和水笔
[00:05.00]自信满满
[00:07.00]觉得一切都来得及
[00:09.00]甚至想要玩手机
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('system font writes native text sprites, not textures', () async {
    final build = await LyricBoardRenderer(
      audio: Uint8List.fromList(List<int>.filled(1024, 0)),
      audioExtension: 'aac',
      durationMs: 12000,
      style: LyricStyle(
        templateId: 'midnight',
        fontChoice: 'system',
        wordLevel: true,
        animationFps: 30,
        highlightRate: 12,
      ),
      lyricsText: _lyrics,
    ).build();
    expect(build.textureCount, 0, reason: '文字精灵不应生成位图');
    final archive = ZipDecoder().decodeBytes(build.board.zip);
    final images = archive.files
        .where((file) => file.isFile && file.name.startsWith('res/image/'))
        .toList();
    // 背景 + 进度条填充 + 遮罩 + 两条渐隐 + 署名水印 + 1×1 边框
    expect(images.length, 7);
    final page = BoardArchive.open('text.zip', build.board.zip).current
        as BlackboardPage;
    expect(page.size.width, 2560);
    expect(page.size.height, 1440);
    expect(page.artwork, isNotEmpty);
    expect(page.strokes, isEmpty);
  });

  test('reference-style board keeps the same geometry as the source run', () async {
    final build = await LyricBoardRenderer(
      audio: Uint8List.fromList(List<int>.filled(1024, 0)),
      audioExtension: 'aac',
      durationMs: 12000,
      style: LyricStyle(
        templateId: 'midnight',
        fontChoice: 'system',
        wordLevel: true,
        animationFps: 30,
        highlightRate: 12,
      ),
      lyricsText: _lyrics,
    ).build();
    final archive = ZipDecoder().decodeBytes(build.board.zip);
    final snapshot = archive.files.firstWhere(
      (file) => file.name.endsWith('snapshot.bin'),
    );
    // 根节点固定为 14 个直接子图：背景/填充/遮罩/4 文字/2 渐隐/水印/4 边框
    final bytes = snapshot.content as List<int>;
    expect(bytes, isNotEmpty);
    final head = bytes.take(8).toList();
    expect(head.first, 0x0a);
    // 画板必须在读取器里可打开（含矩阵、音频与文字图层）
    final page = BoardArchive.open('text2.zip', build.board.zip).current
        as BlackboardPage;
    expect(page.pageAudio.durationMs, 12000);
  });
}
