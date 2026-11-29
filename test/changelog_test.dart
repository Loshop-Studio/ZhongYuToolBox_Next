import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/about/changelog.dart';

void main() {
  group('parseChangelog', () {
    test('按版本号从新到旧排序，与数组顺序无关', () {
      const source = '''
{
  "changelog": [
    { "version": "1.0.0", "text": "迁移到 Flutter" },
    { "version": "0.1.4", "text": "云笔记高清画板" },
    { "version": "1.0.11", "text": "修复下载" },
    { "version": "1.1.0", "text": "插件功能" },
    { "version": "0.1.0", "text": "首版" }
  ]
}
''';
      final entries = parseChangelog(source);
      expect(entries.map((e) => e.version).toList(), <String>[
        '1.1.0',
        '1.0.11',
        '1.0.0',
        '0.1.4',
        '0.1.0',
      ]);
    });

    test('版本按数值比较而不是字符串比较', () {
      const source = '''
{"changelog": [
  {"version": "1.0.9", "text": "旧"},
  {"version": "1.0.10", "text": "新"},
  {"version": "1.0.11", "text": "更新"}
]}
''';
      final entries = parseChangelog(source);
      expect(entries.map((e) => e.version).toList(), <String>[
        '1.0.11',
        '1.0.10',
        '1.0.9',
      ]);
    });

    test('没有版本号的条目排在最后，并保持原相对顺序', () {
      const source = '''
{"changelog": [
  {"version": "", "text": "无版本 A"},
  {"version": "1.0.0", "text": "有版本"},
  {"version": "  ", "text": "无版本 B"},
  {"version": "1.0.2.3", "text": "四段版本号"}
]}
''';
      final entries = parseChangelog(source);
      expect(entries.first.version, '1.0.0');
      expect(entries.map((e) => e.text).toList().sublist(1), <String>[
        '无版本 A',
        '无版本 B',
        '四段版本号',
      ]);
    });

    test('空条目被忽略，只剩空白文本时不报错', () {
      const source = '''
{"changelog": [
  {"version": "", "text": ""},
  {"version": "2.0.0", "text": ""},
  {"version": "1.0.0", "text": "旧"}
]}
''';
      final entries = parseChangelog(source);
      expect(entries.length, 2);
      expect(entries.first.display, '2.0.0');
    });

    test('格式异常时返回空列表而不是抛异常', () {
      expect(parseChangelog('not json'), isEmpty);
      expect(parseChangelog('[]'), isEmpty);
      expect(parseChangelog('{"changelog": {}}'), isEmpty);
      expect(parseChangelog('{}'), isEmpty);
      expect(parseChangelog(''), isEmpty);
    });
  });

  group('latestChangelogEntry', () {
    test('取到追加在数组末尾的最新版本', () {
      // origin/main 的真实形态：新版本由发布流程追加到末尾。
      const source = '''
{"changelog": [
  {"version": "1.0.0", "text": "迁移到 Flutter，重构登录（多账号）、资源、测评、学习、问答五大模块"},
  {"version": "0.1.4", "text": "云笔记支持高清画板预览与导出"},
  {"version": "0.1.2", "text": "新测评支持自动识别本人错题并加入官方错题本"},
  {"version": "0.1.0", "text": "首版：云笔记、图库、测评、专栏、优客畅学、随身答"},
  {"version": "1.0.10", "text": "修复了编译流程"}
]}
''';
      final latest = latestChangelogEntry(source);
      expect(latest, isNotNull);
      expect(latest!.version, '1.0.10');
      expect(latest.display, '1.0.10 修复了编译流程');
    });

    test('没有可用条目时返回 null', () {
      expect(latestChangelogEntry('{"changelog": []}'), isNull);
      expect(latestChangelogEntry('broken'), isNull);
    });
  });

  group('ChangelogEntry.display', () {
    test('有版本号时拼接版本号与正文', () {
      const entry = ChangelogEntry(version: '1.2.3', text: '修复若干问题');
      expect(entry.display, '1.2.3 修复若干问题');
    });

    test('无版本号时只显示正文', () {
      const entry = ChangelogEntry(version: '', text: '仅正文');
      expect(entry.display, '仅正文');
    });
  });

  test('仓库里的 assets/changelog.json 能解析出最新一条', () {
    final source = File('assets/changelog.json').readAsStringSync();
    final entries = parseChangelog(source);
    expect(entries, isNotEmpty);
    final latest = latestChangelogEntry(source);
    expect(latest!.version, entries.first.version);
    expect(latest.text, entries.first.text);
    expect(latest.display, startsWith(latest.version));
  });
}
