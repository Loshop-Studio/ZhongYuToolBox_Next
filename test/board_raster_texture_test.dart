import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/board/lyric/lyric_templates.dart';
import 'package:zhongyu_toolbox/features/qa/board/music/lyric_renderer.dart';

const _lyrics = '''
[00:01.00]开始的时候动力十足
[00:03.00]准备好零食和水笔
[00:05.00]自信满满
[00:07.00]觉得一切都来得及
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // 画板字体来自 pubspec 声明；测试里必须手动注册，否则栅格纹理是空图。
    final inter = FontLoader('Board Inter')
      ..addFont(rootBundle.load('assets/fonts/board/InterVariable.ttf'));
    await inter.load();
    final noto = FontLoader('Board Noto SC')
      ..addFont(rootBundle.load('assets/fonts/board/NotoSansSC.ttf'));
    await noto.load();
  });

  test('raster fonts produce textures with real glyphs, system font does not', () async {
    for (final font in <String>['apple', 'harmony']) {
      final build = await LyricBoardRenderer(
        audio: Uint8List.fromList(List<int>.filled(1024, 0)),
        audioExtension: 'mp3',
        durationMs: 12000,
        style: LyricStyle(templateId: 'classic', fontChoice: font),
        lyricsText: _lyrics,
      ).build();
      final archive = ZipDecoder().decodeBytes(build.board.zip);
      final images = archive.files
          .where((file) => file.isFile && file.name.startsWith('res/image/'))
          .toList();
      // 背景 + 进度填充 + 遮罩 + 2 条渐隐 + 署名 + 1×1 边框 = 7 个固定资源
      expect(images.length, greaterThan(7), reason: '$font 应有歌词纹理');
      final lyricTextures = images
          .where((image) => image.size > 2000)
          .toList();
      expect(
        lyricTextures, isNotEmpty,
        reason: '$font 的文字纹理必须含真实字形（描边不填充会得到接近空白的 PNG）',
      );
    }

    final systemBuild = await LyricBoardRenderer(
      audio: Uint8List.fromList(List<int>.filled(1024, 0)),
      audioExtension: 'mp3',
      durationMs: 12000,
      style: LyricStyle(templateId: 'classic', fontChoice: 'system'),
      lyricsText: _lyrics,
    ).build();
    final systemArchive = ZipDecoder().decodeBytes(systemBuild.board.zip);
    final systemImages = systemArchive.files
        .where((file) => file.isFile && file.name.startsWith('res/image/'))
        .toList();
    expect(systemImages.length, 7, reason: '系统字体走原生文字图元，不应有歌词位图');
  });
}
