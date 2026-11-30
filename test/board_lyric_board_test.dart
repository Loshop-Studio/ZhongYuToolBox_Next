import 'dart:ui';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/board/lyric/lyric_templates.dart';
import 'package:zhongyu_toolbox/features/qa/board/music/lyric_renderer.dart';
import 'package:zy_board_renderer/board_renderer.dart';

const _lyrics = '''
[00:00.00]<00:00.00>第<00:00.40>一<00:00.80>句
[00:02.00]<00:02.00>第<00:02.40>二<00:02.80>句
[00:04.00]Hello world
[00:04.00]你好世界
[00:06.00]最后一句
''';

LyricBoardRenderer _renderer({String template = 'classic'}) => LyricBoardRenderer(
  audio: Uint8List.fromList(List<int>.filled(4096, 0)),
  audioExtension: 'mp3',
  durationMs: 9000,
  style: LyricStyle(templateId: template, animationFps: 30, fontChoice: 'apple'),
  lyricsText: _lyrics,
  title: '测试歌曲',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every image resource in the archive has real bytes', () async {
    final build = await _renderer().build();
    final archive = ZipDecoder().decodeBytes(build.board.zip);
    final images = archive.files.where((file) => file.isFile && file.name.startsWith('res/image/'));
    expect(images.length, greaterThan(3));
    var substantial = 0;
    for (final image in images) {
      // 1×1 black border tiles are legitimately tiny; text textures are not.
      expect(image.size, greaterThan(50), reason: image.name);
      if (image.size > 400) substantial++;
      final content = image.content as List<int>;
      expect(content.take(4).toList(), <int>[0x89, 0x50, 0x4e, 0x47]);
    }
    expect(substantial, greaterThan(2));
    // The board still opens with the vendored reader.
    final page = BoardArchive.open('lyric.zip', build.board.zip).current
        as BlackboardPage;
    expect(page.artwork, isNotEmpty);
  });

  test('command stream contains karaoke image swaps after the first line', () async {
    final build = await _renderer().build();
    final archive = ZipDecoder().decodeBytes(build.board.zip);
    final commandFile = archive.files.firstWhere(
      (file) => file.name.endsWith('_command.bin'),
    );
    final bytes = commandFile.content as List<int>;
    // Count field 4 (commandEnum) varint tags: 0x20 followed by the enum value.
    var swaps = 0;
    for (var i = 0; i + 1 < bytes.length; i++) {
      if (bytes[i] == 0x20 && bytes[i + 1] == 4) swaps++;
    }
    expect(swaps, greaterThan(2), reason: '至少应有逐字/换行带来的图像替换命令');
  });

  test('preview frame paints the layout at several timestamps', () async {
    final preview = await _renderer().preparePreview();
    addTearDown(preview.dispose);
    expect(preview.durationMs, 9000);
    for (final time in <int>[0, 1500, 3000, 6500]) {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      preview.paint(canvas, time);
      final picture = recorder.endRecording();
      picture.dispose();
    }
  });

  test('preview honours the audio-only templates', () async {
    final preview = await _renderer(template: 'black').preparePreview();
    addTearDown(preview.dispose);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    preview.paint(canvas, 1000);
    recorder.endRecording().dispose();
  });
}
