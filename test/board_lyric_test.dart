import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/board/lyric/lyric_languages.dart';
import 'package:zhongyu_toolbox/features/qa/board/lyric/lyric_layout.dart';
import 'package:zhongyu_toolbox/features/qa/board/lyric/lyric_parser.dart';

const _enhanced = '''
[ti:测试歌曲]
[ar:歌手]
[00:00.00]<00:00.00>第<00:00.40>一<00:00.80>句
[00:01.00]<00:01.00>第二句
[00:02.00]Hello world
[00:02.00]你好世界
''';

void main() {
  test('parses enhanced LRC with word timing and parallel translation', () {
    final result = parseLyrics(_enhanced);
    expect(result.ok, isTrue, reason: result.errors.map((e) => e.message).join(';'));
    expect(result.meta['ti'], '测试歌曲');
    expect(result.wordLevel, isTrue);
    expect(result.lines.length, 3);
    final first = result.lines.first;
    expect(first.words, isNotNull);
    expect(first.words!.map((w) => w.text).join(), '第一句');
    expect(first.words!.first.time, 0);
    final bilingual = result.lines.last;
    expect(bilingual.text, 'Hello world');
    expect(bilingual.translation, '你好世界');
    expect(bilingual.parallelLines!.length, 2);
  });

  test('reports time range errors against the audio duration', () {
    final result = parseLyrics('[00:05.00]太晚\n[00:06.00]结尾', audioDurationMs: 3000);
    expect(result.ok, isFalse);
    expect(result.errors.map((e) => e.message).join(), contains('超出音频时长'));
  });

  test('detects Chinese/English bilingual lyrics and keeps the foreign line', () {
    final parsed = parseLyrics(_enhanced);
    final selection = selectLyricLanguages(parsed.lines);
    // 短英文行没有足够的停用词证据时会标记为「外文（拉丁文字）」，两者都必须被识别为外文。
    final codes = selection.detection.languages.map((l) => l.code).toList();
    expect(codes.any((code) => const ['eng', 'lat'].contains(code)), isTrue);
    expect(selection.lines.length, 3);
    final last = selection.lines.last;
    expect(last.text, 'Hello world');
    expect(last.translations, contains('你好世界'));
  });

  test('chinese-only mode omits rows without a translation', () {
    final parsed = parseLyrics(_enhanced);
    final selection = selectLyricLanguages(
      parsed.lines,
      const LyricLanguageSelection(mode: LyricLanguageMode.chinese),
    );
    expect(selection.lines, isNotEmpty);
    expect(selection.lines.every((line) => line.text.isNotEmpty), isTrue);
  });

  test('line ends follow the next line and background rows stay attached', () {
    final parsed = parseLyrics(_enhanced);
    final ends = lyricLineEnds(parsed.lines, 5000);
    expect(ends.length, parsed.lines.length);
    // 末词没有结束时间时按 1.6 秒的可视回退延长，不钳制到下一行（与官方播放器一致）。
    expect(ends.first, 2400);
    expect(ends.last, 5000);
    expect(activeLyricLines(parsed.lines, ends, 0), [0]);
  });

  test('credits rows are removed without touching real lyric lines', () {
    final parsed = parseLyrics(
      '[00:00.00]作词：张三\n[00:00.50]作曲：李四\n[00:01.00]真正的歌词',
    );
    final kept = withoutLyricCredits(parsed.lines);
    expect(kept.map((line) => line.text).toList(), ['真正的歌词']);
  });

  test('wraps Latin words without splitting them', () {
    final rows = wrapLyricText('hello wonderful world', (text) => text.length * 10.0, 160);
    expect(rows, ['hello wonderful ', 'world']);
  });
}
