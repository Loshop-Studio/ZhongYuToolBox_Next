import 'dart:math' as math;

import 'lyric_parser.dart';

/// Singing endpoints. A later timed word stays displayable even when the last
/// endpoint is missing, without touching the source timestamps.
List<int> lyricLineEnds(List<LyricLine> lines, int durationMs) {
  return List<int>.generate(lines.length, (index) {
    final line = lines[index];
    var next = durationMs;
    for (var i = index + 1; i < lines.length; i++) {
      if (lines[i].time > line.time) {
        next = lines[i].time;
        break;
      }
    }
    final explicit = <int>[
      for (final word in line.words ?? const <LyricWord>[])
        if (word.endTime != null && word.endTime! > line.time) word.endTime!,
    ];
    var end = line.endTime ?? (explicit.isEmpty ? next : explicit.reduce(math.max));
    final words = line.words;
    if (words != null && words.isNotEmpty) {
      final last = words.last;
      if (last.time != null && last.endTime == null && last.time! >= end) {
        end = last.time! + 1600;
      }
    }
    return math.min(durationMs, end);
  });
}

List<int> activeLyricLines(List<LyricLine> lines, List<int> ends, int time) {
  final active = <int>[];
  for (var index = 0; index < lines.length && lines[index].time <= time; index++) {
    if (time < ends[index]) active.add(index);
  }
  return active;
}

bool hasSimultaneousLyrics(List<LyricLine> lines, List<int> ends) {
  for (var index = 1; index < lines.length; index++) {
    for (var previous = 0; previous < index; previous++) {
      if (lines[previous].time <= lines[index].time &&
          ends[previous] > lines[index].time) {
        return true;
      }
    }
  }
  return false;
}

/// Background rows stay attached to their lead even when they start earlier.
List<int> lyricDisplayOrder(List<LyricLine> lines, List<int> members) {
  final leads = <String, int>{};
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (!line.isBG && line.vocalGroup != null) {
      leads[line.vocalGroup!] = i;
    }
  }
  int parent(int index) =>
      lines[index].vocalGroup == null
      ? index
      : (leads[lines[index].vocalGroup!] ?? index);
  final sorted = [...members];
  sorted.sort((a, b) {
    var result = lines[parent(a)].time.compareTo(lines[parent(b)].time);
    if (result != 0) return result;
    result = parent(a).compareTo(parent(b));
    if (result != 0) return result;
    result = (lines[a].isBG ? 1 : 0).compareTo(lines[b].isBG ? 1 : 0);
    if (result != 0) return result;
    return lines[a].time.compareTo(lines[b].time);
  });
  return sorted;
}

List<int> lyricDisplayMembers(List<LyricLine> lines, List<int> active) {
  final members = <int>{...active};
  final leads = <String, int>{};
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (!line.isBG && line.vocalGroup != null) {
      leads[line.vocalGroup!] = i;
    }
  }
  for (final index in active) {
    final line = lines[index];
    if (line.isBG && line.vocalGroup != null) {
      final lead = leads[line.vocalGroup!];
      if (lead != null) members.add(lead);
    }
  }
  return lyricDisplayOrder(lines, members.toList());
}

/// Lead presentation spans a silent gap; singing endpoints stay immutable.
List<int> lyricPresentationEnds(
  List<LyricLine> lines,
  List<int> singingEnds,
  int duration,
) {
  return List<int>.generate(lines.length, (index) {
    final line = lines[index];
    if (line.isBG) return singingEnds[index];
    var next = duration;
    for (var i = index + 1; i < lines.length; i++) {
      if (!lines[i].isBG && lines[i].time > line.time) {
        next = lines[i].time;
        break;
      }
    }
    return math.min(duration, math.max(singingEnds[index], next));
  });
}

/// Retired lead rows fade as context; temporary backgrounds keep reserving
/// space until their fade finishes.
List<int> lyricLayoutMembers(
  List<LyricLine> lines,
  List<int> active,
  List<int> fading,
) {
  return lyricDisplayMembers(lines, <int>[
    ...active,
    for (final index in fading)
      if (lines[index].isBG) index,
  ]);
}

/// Previous/next lead rows shown as dim context.
List<int> lyricContextMembers(
  List<LyricLine> lines,
  Set<int> displayed,
  int latest,
) {
  final leads = <int>[
    for (var i = 0; i < lines.length; i++)
      if (!lines[i].isBG) i,
  ];
  final ranks = <int, int>{for (var r = 0; r < leads.length; r++) leads[r]: r};
  if (leads.isEmpty) return const <int>[];
  final activeRanks = <int>[
    for (final index in displayed)
      if (ranks[index] != null) ranks[index]!,
  ];
  final time = latest >= 0 && latest < lines.length ? lines[latest].time : -1;
  var anchor = 0;
  for (var rank = 0; rank < leads.length; rank++) {
    if (lines[leads[rank]].time <= time) anchor = rank;
  }
  final first = activeRanks.isEmpty ? anchor : activeRanks.reduce(math.min);
  final last = activeRanks.isEmpty ? anchor : activeRanks.reduce(math.max);
  final from = math.max(0, first - 2).clamp(0, leads.length);
  final before = from < first ? leads.sublist(from, first) : const <int>[];
  final afterStart = math.min(last + 1, leads.length);
  final afterEnd = math.min(leads.length, last + 4);
  final after = afterStart < afterEnd ? leads.sublist(afterStart, afterEnd) : const <int>[];
  return lyricDisplayOrder(lines, <int>{
    ...displayed,
    ...before,
    ...after,
    if (displayed.isEmpty) leads[math.min(first, leads.length - 1)],
  }.toList());
}

/// Packs the rows that are on screen into one vertical column and returns the
/// per-row offsets relative to the base layout.
({List<double> offsets, double height, int first}) packLyricMembers(
  List<LyricLine> lines,
  List<int> order,
  List<double> positions,
  List<double> advances,
  List<int> members,
) {
  final offsets = List<double>.filled(lines.length, 0);
  if (members.isEmpty) return (offsets: offsets, height: 0, first: -1);
  final sorted = lyricDisplayOrder(lines, members);
  final first = sorted.first, last = sorted.last;
  var packed = positions[first];
  for (final index in sorted) {
    offsets[index] = packed - positions[index];
    packed += advances[index];
  }
  final tailStart = order.indexOf(last) + 1;
  final tail = tailStart > 0 ? order.sublist(tailStart) : const <int>[];
  int? nextLead;
  for (final index in tail) {
    if (!lines[index].isBG) {
      nextLead = index;
      break;
    }
  }
  var baselineEnd = 0.0;
  if (nextLead == null) {
    for (var i = 0; i < lines.length; i++) {
      if (!lines[i].isBG) baselineEnd += advances[i];
    }
  } else {
    baselineEnd = positions[nextLead];
  }
  final after = packed - baselineEnd;
  for (final index in tail) {
    offsets[index] = after;
  }
  return (offsets: offsets, height: packed - positions[first] - 26, first: first);
}

/// Removes attribution-only rows ("作词：…", "Lyrics by …").
const String _creditPattern =
    r'^\s*(?:(?:作[词詞曲](?:人)?|词|詞|曲|词曲|詞曲|填词|填詞|编曲|編曲|演唱|歌手|原唱|制作人|制作|製作|监制|監製|出品|发行|發行|录音|錄音|混音|母带|母帶|和声编写|歌词(?:制作|编辑|提供))\s*[:：]|(?:artist|singer|lyricist|lyrics?|words?|written|music|compos(?:er|ed)|songwrit(?:er|ten)|arrang(?:er|ed)|produc(?:er|ed)|performed|sung|vocals?)(?:\s+by\b\s*[:：]?|\s*[:：]))\s*\S';

final RegExp _creditRe = RegExp(_creditPattern, caseSensitive: false);

List<LyricLine> withoutLyricCredits(List<LyricLine> lines) =>
    lines.where((line) => !_creditRe.hasMatch(line.text)).toList();

/// Smallest visible/active opacity used for fades in and out.
double lineVisibilityOpacity(
  int index,
  List<int> starts,
  int time,
  int duration,
) {
  if (duration <= 0) return 1;
  final enter = index < 4 || index - 3 >= starts.length
      ? 0.0
      : starts[index - 3].toDouble();
  final exit = index + 3 < starts.length
      ? starts[index + 3].toDouble()
      : double.infinity;
  final incoming = ((time - enter) / duration).clamp(0.0, 1.0);
  final outgoing = exit.isFinite
      ? ((exit - time) / duration).clamp(0.0, 1.0)
      : 1.0;
  return math.min(incoming, outgoing);
}

int mixTextColor(int from, int to, double progress) {
  final p = progress.clamp(0.0, 1.0);
  int channel(int shift) {
    final a = (from >> shift) & 0xff, b = (to >> shift) & 0xff;
    return (a + (b - a) * p).round();
  }

  return ((channel(24) << 24) |
          (channel(16) << 16) |
          (channel(8) << 8) |
          channel(0))
      .toSigned(32);
}

/// Greedy wrap that keeps Latin words intact while preserving every character
/// so the karaoke sweep can map text offsets to lyric words.
List<String> wrapLyricText(
  String text,
  double Function(String) measure,
  double width,
) {
  if (width <= 0) throw ArgumentError('歌词排版宽度无效');
  final tokens = RegExp(
    r"[\p{Script=Latin}\p{M}\p{N}]+(?:['’\-][\p{Script=Latin}\p{M}\p{N}]+)*|[^\p{Script=Latin}\p{M}\p{N}]",
    unicode: true,
  ).allMatches(text).map((match) => match.group(0)!).toList();
  final rows = <String>[];
  var row = '';
  for (final token in tokens) {
    if (row.isNotEmpty &&
        !RegExp(r'^\s+$', unicode: true).hasMatch(token) &&
        measure(row + token) > width) {
      rows.add(row);
      row = token;
    } else {
      row += token;
    }
  }
  if (row.isNotEmpty) rows.add(row);
  return rows.isEmpty ? <String>[''] : rows;
}
