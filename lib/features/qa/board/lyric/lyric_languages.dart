import 'lyric_parser.dart';

const Map<String, String> _labels = <String, String>{
  'zho': '中文',
  'eng': '英语',
  'fra': '法语',
  'deu': '德语',
  'spa': '西班牙语',
  'ita': '意大利语',
  'por': '葡萄牙语',
  'nld': '荷兰语',
  'rus': '俄语',
  'jpn': '日语',
  'kor': '韩语',
  'ara': '阿拉伯语',
  'hin': '印地语',
  'heb': '希伯来语',
  'tha': '泰语',
  'ell': '希腊语',
  'lat': '外文（拉丁文字）',
  'cyrl': '外文（西里尔文字）',
};

const Set<String> _latinCodes = <String>{
  'eng',
  'fra',
  'deu',
  'spa',
  'ita',
  'por',
  'nld',
};

const Set<String> _cyrillicCodes = <String>{'rus', 'ukr', 'bul', 'srp'};

class LyricLanguageOption {
  const LyricLanguageOption(this.code, this.label);
  final String code;
  final String label;
}

enum LyricLanguageMode { autoBilingual, original, chinese, language }

class LyricLanguageSelection {
  const LyricLanguageSelection({
    this.mode = LyricLanguageMode.autoBilingual,
    this.languageCode = '',
    this.originalLanguage = '',
  });

  final LyricLanguageMode mode;

  /// ISO 639-3 code shown when [mode] is [LyricLanguageMode.language].
  final String languageCode;

  /// Preferred foreign source language when several foreign tracks exist.
  final String originalLanguage;
}

enum LyricDetectMode { chinese, foreign, bilingual, multilingual, unknown }

class LyricLanguageDetection {
  const LyricLanguageDetection({
    required this.mode,
    required this.label,
    required this.languages,
    required this.uncertain,
  });

  final LyricDetectMode mode;
  final String label;
  final List<LyricLanguageOption> languages;
  final bool uncertain;
}

class LyricLanguageResult {
  const LyricLanguageResult({
    required this.lines,
    required this.detection,
    required this.languages,
    required this.originalLanguages,
    required this.notices,
    required this.missingChineseTranslations,
    required this.omittedLines,
  });

  final List<LyricLine> lines;
  final LyricLanguageDetection detection;
  final List<LyricLanguageOption> languages;
  final List<LyricLanguageOption> originalLanguages;
  final List<String> notices;
  final int missingChineseTranslations;
  final int omittedLines;
}

String _label(String code) => _labels[code] ?? code;

String _latinText(String text) {
  final matches = RegExp(
    r"[\p{Script=Latin}\s'’.,!?;:\-]+",
    unicode: true,
  ).allMatches(text);
  return matches.map((match) => match.group(0)!).join(' ').trim();
}

int _count(String text, String property) => RegExp(
  '\\p{Script=$property}',
  unicode: true,
).allMatches(text).length;

bool _chineseTrack(List<String> channel) {
  final text = channel.join(' ');
  final han = _count(text, 'Han');
  final latin = _count(text, 'Latin');
  final syllables = _count(text, 'Hiragana') +
      _count(text, 'Katakana') +
      _count(text, 'Hangul');
  return han > 0 && han >= latin && syllables < (text.length * .02).clamp(1, 1e9);
}

/// Stop words used to guess the Latin language of a whole track.
const Map<String, Set<String>> _stopWords = <String, Set<String>>{
  'eng': {'the', 'and', 'you', 'that', 'with', 'this', 'have', 'for', 'not'},
  'fra': {'les', 'des', 'que', 'une', 'dans', 'pour', 'avec', 'pas', 'est'},
  'deu': {'und', 'der', 'die', 'das', 'nicht', 'mit', 'ist', 'ein', 'ich'},
  'spa': {'que', 'los', 'las', 'una', 'para', 'con', 'por', 'como', 'mi'},
  'ita': {'che', 'non', 'una', 'per', 'con', 'sono', 'mi', 'il', 'la'},
  'por': {'que', 'não', 'uma', 'para', 'com', 'por', 'como', 'meu', 'você'},
  'nld': {'het', 'een', 'niet', 'met', 'van', 'dat', 'ik', 'je', 'zijn'},
};

String? _guessLatin(String text) {
  final words = text
      .toLowerCase()
      .split(RegExp(r'[^a-zà-ÿœæ]+'))
      .where((word) => word.length > 1)
      .toList();
  if (words.length < 4) return null;
  final scores = <String, int>{};
  for (final word in words) {
    for (final entry in _stopWords.entries) {
      if (entry.value.contains(word)) {
        scores[entry.key] = (scores[entry.key] ?? 0) + 1;
      }
    }
  }
  if (scores.isEmpty) return null;
  final ranked = scores.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  if (ranked.length > 1 && ranked[0].value - ranked[1].value < 2) return null;
  return ranked.first.key;
}

/// Detects the scripts (and a best-effort Latin language) of one text run.
List<String> detectTextLanguages(String text) {
  final codes = <String>{};
  final kana =
      RegExp(r'[\p{Script=Hiragana}\p{Script=Katakana}]', unicode: true)
          .hasMatch(text);
  final hangul = RegExp(r'\p{Script=Hangul}', unicode: true).hasMatch(text);
  if (kana) codes.add('jpn');
  if (hangul) codes.add('kor');
  if (_count(text, 'Han') > 0 && !kana && !hangul) codes.add('zho');
  const scriptCodes = <(String, String)>[
    ('Arabic', 'ara'),
    ('Devanagari', 'hin'),
    ('Hebrew', 'heb'),
    ('Thai', 'tha'),
    ('Greek', 'ell'),
  ];
  for (final entry in scriptCodes) {
    if (_count(text, entry.$1) > 0) codes.add(entry.$2);
  }
  if (_count(text, 'Cyrillic') > 0) codes.add('cyrl');
  final latin = _latinText(text);
  final latinLetters = latin.replaceAll(RegExp(r'[^A-Za-z]'), '');
  // Very short upper-case acronyms inside Chinese text are not a second voice.
  final acronymOnly = codes.isNotEmpty &&
      latinLetters.isNotEmpty &&
      latinLetters.length <= 3 &&
      latinLetters == latinLetters.toUpperCase();
  if (latinLetters.isNotEmpty && !acronymOnly) {
    codes.add(_guessLatin(latin) ?? 'lat');
  }
  return codes.toList();
}

List<String> _detectTrackLanguages(List<String> channel) {
  final text = channel.join(' ').substring(
    0,
    channel.join(' ').length > 12000 ? 12000 : channel.join(' ').length,
  );
  final codes = detectTextLanguages(text);
  if (!codes.contains('lat')) return codes;
  final latin = _latinText(text);
  final letters = latin.replaceAll(RegExp(r'[^A-Za-z]'), '').length;
  if (letters < 80) return codes;
  final guess = _guessLatin(latin);
  if (guess == null) return codes;
  return <String>[for (final code in codes) code == 'lat' ? guess : code];
}

List<LyricParallelLine> _parallelLines(LyricLine line) {
  if (line.parallelLines != null && line.parallelLines!.isNotEmpty) {
    return <LyricParallelLine>[
      for (final part in line.parallelLines!)
        LyricParallelLine(
          text: part.text,
          words: part.words?.map((word) => word.copy()).toList(),
          language: part.language,
        ),
    ];
  }
  return <LyricParallelLine>[
    LyricParallelLine(
      text: line.text,
      words: line.words?.map((word) => word.copy()).toList(),
      language: line.language,
    ),
    for (final text in line.translations ??
        (line.translation != null ? <String>[line.translation!] : const <String>[]))
      LyricParallelLine(text: text),
  ];
}

LyricLanguageDetection detectLyricLanguages(List<LyricLine> lines) {
  final codes = <String>{};
  final channels = <int, List<String>>{};
  for (final line in lines) {
    final texts = <String>[
      line.text,
      ...?line.translations,
      if (line.translations == null && line.translation != null) line.translation!,
    ];
    for (var i = 0; i < texts.length; i++) {
      (channels[i] ??= <String>[]).add(texts[i]);
    }
  }
  for (final channel in channels.values) {
    codes.addAll(_chineseTrack(channel) ? <String>['zho'] : _detectTrackLanguages(channel));
  }
  final uncertain = codes.contains('lat') || codes.contains('cyrl');
  if (codes.contains('lat') && codes.any(_latinCodes.contains)) codes.remove('lat');
  final languages = <LyricLanguageOption>[
    for (final code in codes) LyricLanguageOption(code, _label(code)),
  ];
  final chinese = codes.contains('zho');
  final foreign = codes.where((code) => code != 'zho').toList();
  final mode = codes.isEmpty
      ? LyricDetectMode.unknown
      : chinese && foreign.isEmpty
      ? LyricDetectMode.chinese
      : chinese && foreign.length == 1
      ? LyricDetectMode.bilingual
      : codes.length > 1
      ? LyricDetectMode.multilingual
      : LyricDetectMode.foreign;
  return LyricLanguageDetection(
    mode: mode,
    label: const <LyricDetectMode, String>{
      LyricDetectMode.chinese: '仅中文',
      LyricDetectMode.foreign: '仅外文',
      LyricDetectMode.bilingual: '双语',
      LyricDetectMode.multilingual: '多语',
      LyricDetectMode.unknown: '未检测到文字',
    }[mode]!,
    languages: languages,
    uncertain: uncertain,
  );
}

List<String> _lineCodes(LyricParallelLine part, List<String> channelCodes) {
  if (part.language != null && part.language!.isNotEmpty) return <String>[part.language!];
  var codes = detectTextLanguages(part.text);
  final latinHint = channelCodes.where(_latinCodes.contains).toList();
  if (latinHint.length == 1) {
    codes = <String>[
      for (final code in codes)
        code == 'lat' || _latinCodes.contains(code) ? latinHint.first : code,
    ];
  }
  if (codes.contains('cyrl')) {
    final hint = channelCodes.where(_cyrillicCodes.contains).toList();
    if (hint.length == 1) {
      codes = <String>[for (final code in codes) code == 'cyrl' ? hint.first : code];
    }
  }
  if (channelCodes.contains('jpn') && !channelCodes.contains('zho')) {
    codes = <String>[for (final code in codes) code == 'zho' ? 'jpn' : code];
  }
  return codes.toSet().toList();
}

/// Chooses which rows are displayed. The source text is never rewritten.
LyricLanguageResult selectLyricLanguages(
  List<LyricLine> input, [
  LyricLanguageSelection selection = const LyricLanguageSelection(),
]) {
  final groups = <List<LyricParallelLine>>[
    for (final line in input) _parallelLines(line),
  ];
  final channels = <int, List<String>>{};
  for (final group in groups) {
    for (var index = 0; index < group.length; index++) {
      (channels[index] ??= <String>[]).add(group[index].text);
    }
  }
  final hints = <int, List<String>>{
    for (final entry in channels.entries) entry.key: _detectTrackLanguages(entry.value),
  };
  final chineseChannels = <int, bool>{
    for (final entry in channels.entries) entry.key: _chineseTrack(entry.value),
  };

  final coded = <List<_CodedPart>>[];
  for (final group in groups) {
    final list = <_CodedPart>[];
    for (var index = 0; index < group.length; index++) {
      final part = group[index];
      final untagged = part.language == null || part.language!.isEmpty;
      final isChinese = untagged && (chineseChannels[index] ?? false);
      list.add(
        _CodedPart(
          part,
          isChinese ? <String>['zho'] : _lineCodes(part, hints[index] ?? const <String>[]),
          chineseTrack: isChinese,
        ),
      );
    }
    coded.add(list);
  }

  final allCodes = <String>{};
  for (final group in coded) {
    for (final entry in group) {
      allCodes.addAll(entry.codes);
    }
  }
  final languages = <LyricLanguageOption>[
    for (final code in allCodes) LyricLanguageOption(code, _label(code)),
  ];
  final originalLanguages =
      languages.where((language) => language.code != 'zho').toList();
  final detection = detectLyricLanguages(input.map((line) {
    final parts = _parallelLines(line);
    return LyricLine(
      time: line.time,
      text: parts.isEmpty ? '' : parts.first.text,
      translations: parts.length > 1
          ? <String>[for (final part in parts.skip(1)) part.text]
          : null,
    );
  }).toList());

  final notices = <String>[];
  var missingChinese = 0;
  var omitted = 0;
  final lines = <LyricLine>[];

  for (var index = 0; index < input.length; index++) {
    final source = input[index];
    final group = coded[index];
    final chinese = group.where((entry) => entry.codes.contains('zho')).toList();
    final foreign = group
        .where((entry) => entry.codes.any((code) => code != 'zho'))
        .toList();
    _CodedPart? preferred;
    if (selection.originalLanguage.isNotEmpty) {
      for (final entry in foreign) {
        if (entry.codes.contains(selection.originalLanguage)) {
          preferred = entry;
          break;
        }
      }
    }
    final original = selection.originalLanguage.isNotEmpty
        ? (preferred ?? (foreign.isEmpty ? chinese.firstOrNull : foreign.first))
        : (foreign.firstOrNull ?? chinese.firstOrNull ?? group.firstOrNull);

    _CodedPart? primary;
    List<_CodedPart> translated = const <_CodedPart>[];
    switch (selection.mode) {
      case LyricLanguageMode.chinese:
        primary = chinese.firstOrNull;
      case LyricLanguageMode.language:
        for (final entry in group) {
          if (entry.codes.contains(selection.languageCode)) {
            primary = entry;
            break;
          }
        }
      case LyricLanguageMode.original:
        primary = original;
      case LyricLanguageMode.autoBilingual:
        primary = original;
        if (original != null && original.codes.any((code) => code != 'zho')) {
          translated = chinese
              .where((entry) => !identical(entry, original))
              .toList();
          if (translated.isEmpty) missingChinese++;
        }
    }
    if (primary == null) {
      omitted++;
      continue;
    }
    final anchors = primary.codes.any((code) => code != 'zho')
        ? primary.codes.where((code) => code != 'zho').toList()
        : primary.codes;
    bool sameLanguage(_CodedPart entry) =>
        identical(entry, primary) ||
        ((!entry.chineseTrack || anchors.contains('zho')) &&
            entry.codes.any(
              (code) =>
                  anchors.contains(code) ||
                  (code == 'lat' && anchors.any(_latinCodes.contains)) ||
                  (anchors.contains('lat') && _latinCodes.contains(code)),
            ));
    final candidates = switch (selection.mode) {
      LyricLanguageMode.chinese => chinese,
      LyricLanguageMode.language => group
          .where((entry) => entry.codes.contains(selection.languageCode))
          .toList(),
      _ => group.where(sameLanguage).toList(),
    };
    final unique = <String, _CodedPart>{};
    for (final entry in <_CodedPart>[primary, ...candidates]) {
      final timing = entry.part.words == null || entry.part.words!.isEmpty
          ? 'untimed'
          : entry.part.words!
                .map((word) => '${word.text}@${word.time}')
                .join('|');
      unique['${entry.part.text}\u0000$timing'] = entry;
    }
    final voices = unique.values.toList();
    final allTimedForeign =
        foreign.where((entry) => entry.part.words?.isNotEmpty ?? false).toList();
    final voice = voices.isEmpty ? primary : voices.first;
    var translations = <String>[];
    if (translated.isNotEmpty) {
      if (translated.length == allTimedForeign.length) {
        final paired = allTimedForeign.indexOf(voice);
        if (paired >= 0) translations = <String>[translated[paired].part.text];
      } else if (translated.length == voices.length) {
        translations = <String>[translated[0].part.text];
      } else {
        translations = <String>[for (final entry in translated) entry.part.text];
      }
    }
    lines.add(
      LyricLine(
        time: source.time,
        endTime: source.endTime,
        text: voice.part.text,
        words: voice.part.words?.map((word) => word.copy()).toList(),
        translation: translations.isEmpty ? null : translations.first,
        translations: translations.isEmpty ? null : translations,
        parallelLines: groups[index],
        isBG: source.isBG,
        vocalGroup: source.vocalGroup,
        vocalOrder: source.vocalOrder,
      ),
    );
  }

  if (missingChinese > 0) {
    notices.add('有 $missingChinese 行没有对应中文译文，显示已有原文；不会自动编写翻译。');
  }
  if (selection.mode == LyricLanguageMode.language && selection.languageCode.isEmpty) {
    notices.add('请选择要显示的语言。');
  } else if (omitted > 0) {
    notices.add('有 $omitted 个时间点没有所选语言，画板不显示这些行；原始歌词仍保留。');
  }
  if (selection.originalLanguage.isEmpty &&
      originalLanguages.length > 1 &&
      (selection.mode == LyricLanguageMode.autoBilingual ||
          selection.mode == LyricLanguageMode.original)) {
    notices.add('检测到多种外文，自动按源文件同时间行顺序选择原文。可在「原文语言」中指定。');
  }
  return LyricLanguageResult(
    lines: lines,
    detection: detection,
    languages: languages,
    originalLanguages: originalLanguages,
    notices: notices,
    missingChineseTranslations: missingChinese,
    omittedLines: omitted,
  );
}

class _CodedPart {
  _CodedPart(this.part, this.codes, {this.chineseTrack = false});
  final LyricParallelLine part;
  final List<String> codes;
  final bool chineseTrack;
}
