import 'dart:convert';

/// 一条更新日志。[version] 为空表示该条没有写版本号。
class ChangelogEntry {
  const ChangelogEntry({required this.version, required this.text});

  final String version;
  final String text;

  /// 关于页用来展示的单行文本。
  String get display {
    if (version.isEmpty) return text;
    if (text.isEmpty) return version;
    return '$version $text';
  }

  @override
  String toString() => display;
}

/// 解析 `assets/changelog.json`，返回按版本从新到旧排序的条目。
///
/// 发布流程（`.github/workflows/prepare-release.yml`）会把新版本追加到数组末尾，
/// 因此数组顺序不可依赖，这里统一按三段式版本号数值排序；没有版本号或版本号
/// 解析失败的条目排在最后，并保持它们在文件里的相对顺序。
List<ChangelogEntry> parseChangelog(String source) {
  final Object? decoded;
  try {
    decoded = jsonDecode(source);
  } on FormatException {
    return const <ChangelogEntry>[];
  }
  if (decoded is! Map) return const <ChangelogEntry>[];
  final raw = decoded['changelog'];
  if (raw is! List) return const <ChangelogEntry>[];

  final versioned = <({int index, List<int> version, ChangelogEntry entry})>[];
  final unversioned = <ChangelogEntry>[];
  var index = 0;
  for (final item in raw) {
    if (item is! Map) continue;
    final version = (item['version'] ?? '').toString().trim();
    final text = (item['text'] ?? '').toString().trim();
    if (version.isEmpty && text.isEmpty) continue;
    final entry = ChangelogEntry(version: version, text: text);
    final parsed = _parseVersion(version);
    if (parsed == null) {
      unversioned.add(entry);
    } else {
      versioned.add((index: index, version: parsed, entry: entry));
    }
    index++;
  }

  versioned.sort((a, b) {
    for (var i = 0; i < 3; i++) {
      final cmp = b.version[i].compareTo(a.version[i]);
      if (cmp != 0) return cmp;
    }
    return a.index.compareTo(b.index);
  });

  return <ChangelogEntry>[
    for (final item in versioned) item.entry,
    ...unversioned,
  ];
}

/// 取最新一条更新日志；文件缺失、格式错误或没有条目时返回 null。
ChangelogEntry? latestChangelogEntry(String source) {
  final entries = parseChangelog(source);
  return entries.isEmpty ? null : entries.first;
}

List<int>? _parseVersion(String version) {
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(version);
  if (match == null) return null;
  return <int>[
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  ];
}
