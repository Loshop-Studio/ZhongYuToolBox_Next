import 'dart:math' as math;

import 'package:xml/xml.dart';

/// One syllable or word of a lyric line.
class LyricWord {
  LyricWord({required this.text, this.time, this.endTime});

  String text;
  int? time;
  int? endTime;

  LyricWord copy() => LyricWord(text: text, time: time, endTime: endTime);
}

/// A parallel row that starts at the same timestamp as the primary row.
///
/// Its own word timings are preserved; language selection only decides which
/// rows are displayed and never rewrites or translates the source text.
class LyricParallelLine {
  const LyricParallelLine({required this.text, this.words, this.language});

  final String text;
  final List<LyricWord>? words;
  final String? language;
}

class LyricLine {
  LyricLine({
    required this.time,
    required this.text,
    this.endTime,
    this.isBG = false,
    this.vocalGroup,
    this.vocalOrder,
    this.agent,
    this.language,
    this.words,
    this.parallelLines,
    this.translation,
    this.translations,
  });

  /// Line start in milliseconds.
  int time;
  int? endTime;
  bool isBG;
  String? vocalGroup;
  int? vocalOrder;
  String? agent;
  String? language;
  String text;
  List<LyricWord>? words;
  List<LyricParallelLine>? parallelLines;
  String? translation;
  List<String>? translations;

  bool get hasWordTiming =>
      words != null && words!.isNotEmpty && words!.every((w) => w.time != null);
}

enum LyricIssueLevel { error, warn }

class LyricIssue {
  const LyricIssue(this.level, this.line, this.message);

  final LyricIssueLevel level;

  /// 1-based; 0 means the whole file.
  final int line;
  final String message;
}

class LyricParseResult {
  const LyricParseResult({
    required this.lines,
    required this.issues,
    required this.meta,
    required this.wordLevel,
    required this.ok,
    this.format = 'lrc',
  });

  final List<LyricLine> lines;
  final List<LyricIssue> issues;
  final Map<String, String> meta;
  final bool wordLevel;
  final bool ok;
  final String format;

  List<LyricIssue> get errors =>
      issues.where((issue) => issue.level == LyricIssueLevel.error).toList();
}

const String _timePattern = r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]';
const String _wordPattern = r'<(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?>';
final RegExp _timeRe = RegExp(_timePattern);
final RegExp _wordRe = RegExp(_wordPattern);
final RegExp _metaRe = RegExp(
  r'^\[(ti|ar|al|by|offset|length|re|ve|tool|au|id):(.*)\]$',
  caseSensitive: false,
);

int _ms(String minutes, String seconds, String? fraction) {
  final fractionMs = fraction == null
      ? 0
      : int.parse('${fraction}000'.substring(0, 3));
  return int.parse(minutes) * 60000 + int.parse(seconds) * 1000 + fractionMs;
}

/// Milliseconds as `mm:ss` for user-facing messages.
String formatLyricMs(int timeMs) {
  final seconds = math.max(0, timeMs ~/ 1000);
  return '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
      '${(seconds % 60).toString().padLeft(2, '0')}';
}

/// Parses LRC, enhanced LRC, TTML or Lyricify Syllable text.
///
/// [audioDurationMs] enables range checks against the selected audio.
LyricParseResult parseLyrics(String text, {int? audioDurationMs}) {
  final structured = parseStructuredLyrics(text, audioDurationMs);
  return structured ?? _parseLrc(text, audioDurationMs);
}

/// Returns null when [text] is not a structured (TTML/LYS) lyric document.
LyricParseResult? parseStructuredLyrics(String text, int? audioDurationMs) {
  final value = text.replaceFirst('\uFEFF', '').trim();
  if (value.startsWith('<')) return _parseTtml(value, audioDurationMs);
  if (RegExp(r'^\[[0-8]\].*\(\d+,\d+\)', multiLine: true).hasMatch(value)) {
    return _parseLys(value, audioDurationMs);
  }
  return null;
}

LyricParseResult _fail(String message, {String format = 'lrc'}) =>
    LyricParseResult(
      lines: const <LyricLine>[],
      issues: <LyricIssue>[LyricIssue(LyricIssueLevel.error, 0, message)],
      meta: const <String, String>{},
      wordLevel: false,
      ok: false,
      format: format,
    );

LyricParseResult _parseLrc(String text, int? audioDurationMs) {
  final issues = <LyricIssue>[];
  final meta = <String, String>{};
  final raw = <({int time, String body, int line})>[];
  final clean = text.replaceFirst('\uFEFF', '').replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final rows = clean.split('\n');

  if (rows.isNotEmpty &&
      !clean.contains('[') &&
      !RegExp(r'[\u4e00-\u9fa5A-Za-z]').hasMatch(clean)) {
    return _fail('文件看起来不是文本歌词（可能是加密的 QRC/KRC 或二进制），请先转换为文本格式。');
  }

  for (var i = 0; i < rows.length; i++) {
    final lineNo = i + 1;
    final line = rows[i].trim();
    if (line.isEmpty) continue;

    final metaMatch = _metaRe.firstMatch(line);
    if (metaMatch != null) {
      meta[metaMatch.group(1)!.toLowerCase()] = metaMatch.group(2)!.trim();
      continue;
    }

    final times = <int>[];
    var lastEnd = 0;
    for (final match in _timeRe.allMatches(line)) {
      if (int.parse(match.group(2)!) >= 60) {
        issues.add(LyricIssue(LyricIssueLevel.error, lineNo, '时间戳的秒必须小于 60。'));
      }
      times.add(_ms(match.group(1)!, match.group(2)!, match.group(3)));
      lastEnd = match.end;
    }
    if (times.isEmpty) {
      if (line.contains('<') ||
          line.contains('>') ||
          RegExp(r'[\u4e00-\u9fa5A-Za-z]').hasMatch(line)) {
        issues.add(
          LyricIssue(
            LyricIssueLevel.warn,
            lineNo,
            '这一行没有时间戳，已忽略（歌词行必须以 [mm:ss.xx] 开头）。',
          ),
        );
      }
      continue;
    }
    if (times.any((t) => t % 1000 == 0) &&
        !RegExp(r'\[\d{1,3}:\d{1,2}[.:]\d{1,3}\]').hasMatch(line)) {
      issues.add(
        LyricIssue(
          LyricIssueLevel.warn,
          lineNo,
          '时间戳缺少小数部分（如 [00:12]），建议写成 [00:12.00] 以保证精度。',
        ),
      );
    }
    final body = line.substring(lastEnd).trim();
    if (body.isEmpty) continue;
    for (final time in times) {
      raw.add((time: time, body: body, line: lineNo));
    }
  }

  if (raw.isEmpty) {
    if (!issues.any((issue) => issue.level == LyricIssueLevel.error)) {
      issues.add(
        const LyricIssue(LyricIssueLevel.error, 0, '没有解析到任何有效歌词行，请确认是 LRC 文本格式。'),
      );
    }
    return LyricParseResult(
      lines: const <LyricLine>[],
      issues: issues,
      meta: meta,
      wordLevel: false,
      ok: false,
    );
  }

  for (var i = 1; i < raw.length; i++) {
    if (raw[i].time < raw[i - 1].time) {
      issues.add(
        const LyricIssue(LyricIssueLevel.warn, 0, '歌词时间戳存在乱序，已自动按时间排序。'),
      );
      break;
    }
  }
  final sorted = [...raw]..sort((a, b) => a.time.compareTo(b.time));

  final lines = <LyricLine>[];
  var wordLevelCount = 0;
  for (final row in sorted) {
    final hasWords = _wordRe.hasMatch(row.body);
    if (hasWords) wordLevelCount++;
    final words = hasWords ? _splitWords(row.body, row.time, row.line, issues) : null;
    lines.add(
      LyricLine(
        time: row.time,
        text: words == null ? row.body : words.map((word) => word.text).join(),
        words: words,
      ),
    );
  }
  final wordLevel = wordLevelCount > 0;
  if (wordLevel && wordLevelCount < lines.length) {
    issues.add(
      LyricIssue(
        LyricIssueLevel.warn,
        0,
        '有 ${lines.length - wordLevelCount} 行缺少逐字时间轴（<mm:ss.xx>），这些行将按整句高亮。',
      ),
    );
  }

  // Rows sharing one timestamp keep every language; the row with word timing
  // becomes the primary row so the karaoke sweep stays intact.
  for (var i = 0; i < lines.length; i++) {
    var end = i + 1;
    while (end < lines.length && lines[end].time == lines[i].time) {
      end++;
    }
    if (end - i < 2) continue;
    final group = lines.sublist(i, end);
    final primary = group.firstWhere(
      (line) => line.words != null && line.words!.isNotEmpty,
      orElse: () => group.first,
    );
    primary.parallelLines = <LyricParallelLine>[
      for (final line in group) LyricParallelLine(text: line.text, words: line.words),
    ];
    final translations = <String>[
      for (final line in group)
        if (!identical(line, primary)) line.text,
    ];
    primary
      ..translations = translations.isEmpty ? null : translations
      ..translation = translations.isEmpty ? null : translations.first;
    lines.replaceRange(i, end, <LyricLine>[primary]);
  }

  final offset = int.tryParse(meta['offset'] ?? '0');
  if (offset == null) {
    issues.add(const LyricIssue(LyricIssueLevel.error, 0, 'offset 必须是毫秒数。'));
  } else if (offset != 0) {
    for (final line in lines) {
      line.time += offset;
      for (final word in line.words ?? const <LyricWord>[]) {
        if (word.time != null) word.time = word.time! + offset;
        if (word.endTime != null) word.endTime = word.endTime! + offset;
      }
      for (final parallel in line.parallelLines ?? const <LyricParallelLine>[]) {
        for (final word in parallel.words ?? const <LyricWord>[]) {
          if (word.time != null) word.time = word.time! + offset;
          if (word.endTime != null) word.endTime = word.endTime! + offset;
        }
      }
      if (line.time < 0) {
        issues.add(
          const LyricIssue(LyricIssueLevel.error, 0, 'offset 导致歌词时间为负数。'),
        );
      }
    }
  }
  _checkAudioRange(lines, audioDurationMs, issues);

  return LyricParseResult(
    lines: lines,
    issues: issues,
    meta: meta,
    wordLevel: wordLevel,
    ok: !issues.any((issue) => issue.level == LyricIssueLevel.error),
  );
}

List<LyricWord> _splitWords(
  String body,
  int lineTime,
  int lineNo,
  List<LyricIssue> issues,
) {
  final marks = <({int time, int index, int length})>[];
  for (final match in _wordRe.allMatches(body)) {
    if (int.parse(match.group(2)!) >= 60) {
      issues.add(
        LyricIssue(LyricIssueLevel.error, lineNo, '逐字时间戳的秒必须小于 60。'),
      );
    }
    marks.add((
      time: _ms(match.group(1)!, match.group(2)!, match.group(3)),
      index: match.start,
      length: match.end - match.start,
    ));
  }
  if (marks.isEmpty) return <LyricWord>[LyricWord(text: body, time: lineTime)];

  final words = <LyricWord>[];
  final prefix = body.substring(0, marks.first.index);
  if (prefix.isNotEmpty) {
    words.add(LyricWord(text: prefix));
    issues.add(
      LyricIssue(
        LyricIssueLevel.warn,
        lineNo,
        '首个逐字标记前有未标记文字，已保留；此行应补齐时间或使用逐句模式。',
      ),
    );
  }
  int? lastTime;
  for (var i = 0; i < marks.length; i++) {
    final segmentEnd = i + 1 < marks.length ? marks[i + 1].index : body.length;
    final text = body.substring(marks[i].index + marks[i].length, segmentEnd);
    if (text.isEmpty) continue;
    if (lastTime != null && marks[i].time < lastTime) {
      issues.add(
        LyricIssue(LyricIssueLevel.error, lineNo, '行内逐字时间戳存在倒退，请修正后生成。'),
      );
    }
    final next = i + 1 < marks.length ? marks[i + 1].time : null;
    if (next != null && next < marks[i].time) {
      issues.add(
        LyricIssue(
          LyricIssueLevel.warn,
          lineNo,
          '无文字的结束标记早于词句开始，已忽略该结束标记；保留原文字与开始时间。',
        ),
      );
    }
    words.add(
      LyricWord(
        text: text,
        time: marks[i].time,
        endTime: next != null && next >= marks[i].time ? next : null,
      ),
    );
    lastTime = marks[i].time;
  }
  return words;
}

void _checkAudioRange(
  List<LyricLine> lines,
  int? audioDurationMs,
  List<LyricIssue> issues,
) {
  if (audioDurationMs == null || lines.isEmpty) return;
  for (final line in lines) {
    for (final word in line.words ?? const <LyricWord>[]) {
      if (word.time != null && word.time! >= audioDurationMs) {
        issues.add(
          const LyricIssue(LyricIssueLevel.error, 0, '逐字时间超出音频时长。'),
        );
      }
    }
  }
  final last = lines.last;
  if (last.time >= audioDurationMs) {
    issues.add(
      LyricIssue(
        LyricIssueLevel.error,
        0,
        '最后一行时间 ${formatLyricMs(last.time)} 超出音频时长 '
        '${formatLyricMs(audioDurationMs)}，播放到不了该行。',
      ),
    );
  } else if (audioDurationMs - last.time > 60000) {
    issues.add(
      LyricIssue(
        LyricIssueLevel.warn,
        0,
        '最后一行歌词在 ${formatLyricMs(last.time)}，音频还有 '
        '${(audioDurationMs - last.time) ~/ 1000} 秒没有歌词。',
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// TTML (Apple Music style) and Lyricify Syllable
// ---------------------------------------------------------------------------

const Map<String, String> _languageCodes = <String, String>{
  'zh': 'zho',
  'en': 'eng',
  'ja': 'jpn',
  'ko': 'kor',
  'fr': 'fra',
  'de': 'deu',
  'es': 'spa',
  'ru': 'rus',
};

String? _language(String? value) {
  if (value == null || value.isEmpty) return null;
  final head = value.split('-').first;
  return _languageCodes[head] ?? head;
}

int? _clock(String value) {
  if (value.isEmpty) return null;
  double result;
  if (RegExp(r'^\d+(?:\.\d+)?ms$').hasMatch(value)) {
    result = double.parse(value.substring(0, value.length - 2));
  } else if (RegExp(r'^\d+(?:\.\d+)?s?$').hasMatch(value)) {
    result = double.parse(value.replaceAll('s', '')) * 1000;
  } else if (RegExp(r'^(?:\d+:)?\d{1,3}:\d{2}(?:\.\d{1,3})?$').hasMatch(value)) {
    final parts = value.split(':').map(double.parse).toList();
    if (parts.last >= 60 || (parts.length == 3 && parts[1] >= 60)) return null;
    result = parts.reduce((a, b) => a * 60 + b) * 1000;
  } else {
    return null;
  }
  if (!result.isFinite || result < 0 || result > 86400000) return null;
  return result.round();
}

String _local(XmlElement element) => element.name.local;

String _attr(XmlElement element, String name) => element.getAttribute(name) ?? '';

List<XmlElement> _descendants(XmlElement element, String name) => element.descendants
    .whereType<XmlElement>()
    .where((child) => _local(child) == name)
    .toList();

LyricParseResult _parseTtml(String value, int? audioDurationMs) {
  if (value.length > 2 * 1024 * 1024 ||
      RegExp(r'<!DOCTYPE|<!ENTITY', caseSensitive: false).hasMatch(value)) {
    return _fail('TTML 过大或包含不支持的文档声明。', format: 'ttml');
  }
  final XmlDocument document;
  try {
    document = XmlDocument.parse(value);
  } on XmlException {
    return _fail('TTML XML 格式无效。', format: 'ttml');
  }
  final root = document.rootElement;
  if (_local(root) != 'tt') return _fail('TTML XML 格式无效。', format: 'ttml');
  final body = _descendants(root, 'body').firstOrNull;
  if (body == null) return _fail('TTML 缺少歌词正文。', format: 'ttml');

  final meta = <String, String>{'format': 'ttml'};
  final issues = <LyricIssue>[];
  for (final element in _descendants(root, 'meta')) {
    final key = _attr(element, 'key'), value2 = _attr(element, 'value');
    if (key.isEmpty || value2.isEmpty) continue;
    meta[key] = meta[key] == null ? value2 : '${meta[key]} / $value2';
  }
  meta['ti'] = meta['musicName'] ??
      (_descendants(root, 'title').firstOrNull?.innerText ?? '');
  meta['ar'] = meta['artists'] ?? '';
  meta['al'] = meta['album'] ?? '';
  final rootLang = _language(_attr(root, 'lang'));

  ({String text, List<LyricWord>? words}) collect(XmlElement element) {
    final words = <LyricWord>[];
    final plain = <String>[];
    var pending = '';
    var missing = false;

    void walk(XmlNode node) {
      if (node is XmlText) {
        final text = node.value;
        if (text.contains('\n') && text.trim().isEmpty) return;
        plain.add(text);
        if (words.isNotEmpty) {
          words.last.text = words.last.text + text;
        } else {
          pending += text;
        }
        return;
      }
      if (node is! XmlElement) return;
      final role = _attr(node, 'role');
      if (node != element &&
          (role == 'x-bg' || role == 'x-translation' || role == 'x-roman')) {
        return;
      }
      final start = _clock(_attr(node, 'begin'));
      final duration = _clock(_attr(node, 'dur'));
      final end = _clock(_attr(node, 'end')) ??
          (start != null && duration != null ? start + duration : null);
      if (node != element && start != null && end != null) {
        final content = node.descendants
            .whereType<XmlText>()
            .map((text) => text.value)
            .join();
        plain.add(content);
        words.add(LyricWord(text: pending + content, time: start, endTime: end));
        pending = '';
        return;
      }
      if (node != element &&
          _attr(node, 'begin').isNotEmpty &&
          (start == null || end == null)) {
        missing = true;
      }
      for (final child in node.children) {
        walk(child);
      }
    }

    walk(element);
    final content = plain.join().trim();
    if (words.isNotEmpty) {
      words.first.text = words.first.text.trimLeft();
      words.last.text = words.last.text.trimRight();
    }
    final timed = !missing &&
        words.isNotEmpty &&
        words.map((word) => word.text).join().trim() == content;
    return (text: content, words: timed ? words : null);
  }

  final parents = _descendants(body, 'p');
  if (parents.length > 10000) {
    return _fail('TTML 歌词行过多。', format: 'ttml');
  }
  final sidecars = _descendants(root, 'text')
      .where((element) => _attr(element, 'for').isNotEmpty)
      .toList();
  final lines = <LyricLine>[];

  for (var index = 0; index < parents.length; index++) {
    final parent = parents[index];
    final key = _attr(parent, 'key').isEmpty ? 'P$index' : _attr(parent, 'key');
    final group = 'ttml:$index';
    final backgrounds = _descendants(parent, 'span')
        .where((element) => _attr(element, 'role') == 'x-bg')
        .toList();
    final linked = sidecars.where((element) => _attr(element, 'for') == key);

    void make(XmlElement element, {required bool isBackground, int bgIndex = 0}) {
      final lyric = collect(element);
      if (lyric.text.isEmpty) return;
      var start = lyric.words?.first.time ??
          _clock(_attr(element, 'begin')) ??
          _clock(_attr(parent, 'begin'));
      var end = lyric.words != null && lyric.words!.isNotEmpty
          ? lyric.words!
                .map((word) => word.endTime ?? 0)
                .reduce((a, b) => a > b ? a : b)
          : _clock(_attr(element, 'end')) ??
                (start != null && _clock(_attr(element, 'dur')) != null
                    ? start + _clock(_attr(element, 'dur'))!
                    : _clock(_attr(parent, 'end')));
      final words = lyric.words;
      if (words != null &&
          words.any((word) => word.time == null || word.endTime == null) == false) {
        for (var i = 1; i < words.length; i++) {
          if (words[i].time! < words[i - 1].time!) {
            start = words.map((word) => word.time!).reduce(math.min);
            end = words.map((word) => word.endTime!).reduce(math.max);
            issues.add(
              LyricIssue(
                LyricIssueLevel.warn,
                index + 1,
                '该行逐字时间先后冲突，保留原有起止范围并改用整句高亮。',
              ),
            );
            break;
          }
        }
      }
      if (start == null || end == null) {
        issues.add(
          LyricIssue(LyricIssueLevel.error, index + 1, 'TTML 歌词缺少可用的开始和结束时间。'),
        );
        return;
      }
      final tracks = <LyricParallelLine>[
        LyricParallelLine(
          text: lyric.text,
          words: lyric.words,
          language: _language(_attr(element, 'lang')) ??
              _language(_attr(parent, 'lang')) ??
              rootLang,
        ),
      ];
      final extras = <XmlElement>[
        ...element.children
            .whereType<XmlElement>()
            .where((child) => _attr(child, 'role') == 'x-translation'),
      ];
      for (final side in linked) {
        final sideParent = side.parent;
        final parentRole =
            sideParent is XmlElement && _local(sideParent) == 'translation';
        if (!parentRole) continue;
        final target = isBackground
            ? _descendants(side, 'span')
                  .where((element) => _attr(element, 'role') == 'x-bg')
                  .elementAtOrNull(bgIndex)
            : side;
        if (target != null) extras.add(target);
      }
      for (final extra in extras) {
        final content =
            isBackground ? extra.innerText.trim() : collect(extra).text;
        final extraParent = extra.parent;
        final language = _language(
          _attr(extra, 'lang').isEmpty
              ? (extraParent is XmlElement
                    ? extraParent.getAttribute('lang')
                    : null)
              : _attr(extra, 'lang'),
        );
        if (content.isEmpty) continue;
        if (tracks.any((track) => track.text == content)) continue;
        tracks.add(LyricParallelLine(text: content, language: language));
      }
      final translations = <String>[
        for (final track in tracks.skip(1)) track.text,
      ];
      lines.add(
        LyricLine(
          time: start,
          endTime: end,
          text: lyric.text,
          words: lyric.words,
          isBG: isBackground,
          vocalGroup: group,
          vocalOrder: index * 100 + (isBackground ? bgIndex + 1 : 0),
          agent: _attr(element, 'agent').isEmpty ? _attr(parent, 'agent') : _attr(element, 'agent'),
          language: tracks.first.language,
          parallelLines: tracks,
          translations: translations.isEmpty ? null : translations,
          translation: translations.isEmpty ? null : translations.first,
        ),
      );
    }

    make(parent, isBackground: false);
    for (var i = 0; i < backgrounds.length; i++) {
      make(backgrounds[i], isBackground: true, bgIndex: i);
    }
  }
  return _validateStructured(lines, issues, meta, audioDurationMs, 'ttml');
}

LyricParseResult _parseLys(String value, int? audioDurationMs) {
  if (value.length > 2 * 1024 * 1024) {
    return _fail('歌词文件过大。', format: 'lys');
  }
  final meta = <String, String>{'format': 'lys'};
  final issues = <LyricIssue>[];
  final lines = <LyricLine>[];
  var group = '';
  var order = 0;

  for (final raw in value.split(RegExp(r'\r?\n'))) {
    final metadata = RegExp(r'^\[(ti|ar|al|by|offset):(.*)\]$').firstMatch(raw);
    if (metadata != null) {
      meta[metadata.group(1)!] = metadata.group(2)!.trim();
      continue;
    }
    final row = RegExp(r'^\[([0-8])\](.*)$').firstMatch(raw);
    if (row == null) continue;
    final property = int.parse(row.group(1)!);
    final body = row.group(2)!;
    final words = <LyricWord>[];
    var last = 0;
    for (final match in RegExp(r'\((\d+),(\d+)\)').allMatches(body)) {
      final start = int.parse(match.group(1)!);
      final duration = int.parse(match.group(2)!);
      words.add(
        LyricWord(
          text: body.substring(last, match.start),
          time: start,
          endTime: start + duration,
        ),
      );
      last = match.end;
    }
    if (words.isEmpty || body.substring(last).trim().isNotEmpty) {
      issues.add(
        LyricIssue(
          LyricIssueLevel.error,
          lines.length + 1,
          'Lyricify Syllable 单词或时间格式无效。',
        ),
      );
      continue;
    }
    final text = words.map((word) => word.text).join();
    final isBackground = property >= 6;
    if (!isBackground) group = 'lys:$order';
    if (isBackground && group.isEmpty) {
      issues.add(
        LyricIssue(LyricIssueLevel.error, lines.length + 1, '背景歌词前没有所属主唱行。'),
      );
    }
    lines.add(
      LyricLine(
        time: words.first.time!,
        endTime: words.map((word) => word.endTime!).reduce(math.max),
        text: text,
        words: words,
        isBG: isBackground,
        vocalGroup: group,
        vocalOrder: order++,
      ),
    );
  }

  final offset = int.tryParse(meta['offset'] ?? '0');
  if (offset == null) return _fail('offset 必须是毫秒数。', format: 'lys');
  for (final line in lines) {
    line.time += offset;
    line.endTime = (line.endTime ?? line.time) + offset;
    for (final word in line.words ?? const <LyricWord>[]) {
      if (word.time != null) word.time = word.time! + offset;
      if (word.endTime != null) word.endTime = word.endTime! + offset;
    }
  }
  return _validateStructured(lines, issues, meta, audioDurationMs, 'lys');
}

LyricParseResult _validateStructured(
  List<LyricLine> lines,
  List<LyricIssue> issues,
  Map<String, String> meta,
  int? audioDurationMs,
  String format,
) {
  if (lines.isEmpty) {
    issues.add(
      const LyricIssue(LyricIssueLevel.error, 0, '没有解析到有效的主唱或背景歌词。'),
    );
  }
  for (final line in lines) {
    final end = line.endTime;
    if (line.time < 0 || end == null || end <= line.time || end > 86400000) {
      issues.add(
        const LyricIssue(LyricIssueLevel.error, 0, '结构化歌词行的开始或结束时间无效。'),
      );
      break;
    }
    if (audioDurationMs != null && end > audioDurationMs + 1) {
      issues.add(
        const LyricIssue(
          LyricIssueLevel.error,
          0,
          '结构化歌词时间超过音频时长，请核对歌曲版本或时间偏移。',
        ),
      );
      break;
    }
  }
  lines.sort((a, b) {
    final byTime = a.time.compareTo(b.time);
    return byTime != 0 ? byTime : (a.vocalOrder ?? 0).compareTo(b.vocalOrder ?? 0);
  });
  return LyricParseResult(
    lines: lines,
    issues: issues,
    meta: meta,
    wordLevel: lines.any((line) => line.words != null && line.words!.isNotEmpty),
    ok: !issues.any((issue) => issue.level == LyricIssueLevel.error),
    format: format,
  );
}

/// Copy-paste prompt that converts arbitrary lyrics into enhanced LRC.
const String lyricFormatPrompt = '''请把我的歌词文件转换成「增强 LRC（Enhanced LRC）」格式，严格按以下规范输出：

【格式规范】
1. 纯文本、UTF-8 编码，扩展名 .lrc，不要任何加密或二进制。
2. 每行以行时间戳开头：[mm:ss.xx]，分:秒.百分秒（两位小数），例如 [00:12.34]。
3. 逐字/逐词时间轴：在行时间戳之后、每个字（词）之前插入 <mm:ss.xx>，例如：
   [00:12.34]<00:12.34>我<00:12.70>们<00:13.10>的<00:13.60>歌
   中文按单字切分，英文按单词切分。
4. 时间戳必须单调不减（后面的时间不能早于前面的）。
5. 行按时间升序排列。
6. 如果原文带翻译：把译文放在原文的下一行，并使用与原文完全相同的行时间戳。
7. 只有行级时间轴时：只保留 [mm:ss.xx] 行时间戳，去掉所有 <> 标记。
8. 不要改写、翻译、删减或合并歌词文字；只调整格式。
9. 可选元信息放文件开头：[ti:标题] [ar:演唱者] [offset:0]
10. 多种翻译分别保留为独立行，使用同一时间戳，不合并、不丢弃语言。
11. 原文没有时间轴时不要猜测或编造时间戳。

【输出要求】
只输出 .lrc 文件内容（可放在代码块里），不要输出任何解释文字。''';
