import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/board/lyric/lyric_templates.dart';
import 'package:zhongyu_toolbox/features/qa/board/music/lyric_renderer.dart';
import 'package:zy_board_renderer/board_renderer.dart';

const _lyrics = '''
[ti:测试]
[ar:歌手]
[00:00.00]<00:00.00>第<00:00.50>一<00:01.00>句<00:01.50>歌<00:02.00>词
[00:03.00]<00:03.00>第<00:03.50>二<00:04.00>句
[00:05.00]Hello world
[00:05.00]你好世界
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('builds a native sprite board that the archive reader accepts', () async {
    final build = await LyricBoardRenderer(
      audio: Uint8List.fromList(List<int>.filled(2048, 0)),
      audioExtension: 'mp3',
      durationMs: 8000,
      style: LyricStyle(templateId: 'classic', animationFps: 30, fontChoice: 'apple'),
      lyricsText: _lyrics,
      title: '测试',
    ).build();

    expect(build.board.durationMs, 8000);
    expect(build.spriteCount, greaterThan(0));
    expect(build.textureCount, greaterThan(0));

    final archive = BoardArchive.open('lyric.zip', build.board.zip);
    expect(archive.current.size.width, greaterThan(0));
    expect(archive.current.size.height, greaterThan(0));
    expect(archive.current, isA<BlackboardPage>());
    final page = archive.current as BlackboardPage;
    expect(page.artwork, isNotEmpty);
    expect(page.pageAudio.durationMs, 8000);
  });

  test('audio-only templates skip every lyric layer', () async {
    final build = await LyricBoardRenderer(
      audio: Uint8List.fromList(List<int>.filled(1024, 0)),
      audioExtension: 'mp3',
      durationMs: 4000,
      style: LyricStyle(templateId: 'black', animationFps: 30, fontChoice: 'apple'),
      lyricsText: _lyrics,
    ).build();
    expect(build.spriteCount, 0);
    final archive = BoardArchive.open('black.zip', build.board.zip);
    expect(archive.current, isA<BlackboardPage>());
    expect((archive.current as BlackboardPage).pageAudio.durationMs, 4000);
  });
}
