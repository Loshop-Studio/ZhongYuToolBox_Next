import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

/// 把普通 npm 包打成 `.zytbplugin`。
///
/// 用法：
///   dart run tool/plugin_pack.dart plugin/js-example
///   dart run tool/plugin_pack.dart plugin/js-example --out D:\dist
///
/// 规则：
/// - 事实来源是 package.json 的 `zytb` 字段；
/// - 自动生成根目录 manifest.json（宿主只读这个）；
/// - 默认排除 node_modules / .git / dist / 测试与数据目录；
/// - 入口文件必须真实存在，否则直接失败。
void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('用法：dart run tool/plugin_pack.dart <插件目录> [--out 目录]');
    exit(64);
  }
  final pluginDir = Directory(args.first).absolute;
  var outDir = Directory('${pluginDir.path}${Platform.pathSeparator}dist');
  for (var i = 1; i < args.length; i += 1) {
    if (args[i] == '--out' && i + 1 < args.length) {
      outDir = Directory(args[i + 1]).absolute;
    }
  }
  if (!pluginDir.existsSync()) {
    stderr.writeln('插件目录不存在：${pluginDir.path}');
    exit(66);
  }

  final packageFile = File('${pluginDir.path}${Platform.pathSeparator}package.json');
  if (!packageFile.existsSync()) {
    stderr.writeln('缺少 package.json：${packageFile.path}');
    exit(65);
  }
  final rawPackage = jsonDecode(packageFile.readAsStringSync());
  if (rawPackage is! Map) {
    stderr.writeln('package.json 格式错误');
    exit(65);
  }
  final package = Map<String, dynamic>.from(rawPackage);
  final rawZytb = package['zytb'];
  if (rawZytb is! Map) {
    stderr.writeln('package.json 缺少 zytb 字段');
    exit(65);
  }
  final zytb = Map<String, dynamic>.from(rawZytb);

  final manifest = <String, Object?>{
    'id': zytb['id'],
    'name': zytb['name'] ?? package['name'],
    'version': package['version'],
    'runtime': 'node',
    'entry': zytb['entry'] ?? 'index.js',
    if ((package['description'] ?? '').toString().isNotEmpty)
      'description': package['description'],
    if ((package['author'] ?? '').toString().isNotEmpty)
      'author': package['author'],
    'pages': zytb['pages'] ?? const <Object?>[],
    'actions': zytb['actions'] ?? const <Object?>[],
  };
  if ((manifest['id'] ?? '').toString().isEmpty) {
    stderr.writeln('zytb.id 不能为空');
    exit(65);
  }

  final bundleMode = (zytb['bundle'] ?? 'esbuild').toString();
  final files = <String, List<int>>{};
  final excludedDirs = <String>{
    '.git',
    '.dart_tool',
    '.zytb-data',
    'test',
    'tests',
    if (bundleMode != 'npm') 'node_modules',
  };

  for (final entity in pluginDir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final relative = entity.path
        .substring(pluginDir.path.length)
        .replaceAll(RegExp(r'^[\\/]+'), '')
        .replaceAll('\\', '/');
    final segments = relative.split('/');
    if (segments.any(excludedDirs.contains)) continue;
    if (relative == 'manifest.json') continue; // 由 zytb 字段重新生成
    if (relative.endsWith('.zytbplugin') || relative.endsWith('.tmp')) continue;
    if (relative == 'README.md') continue;
    files[relative] = entity.readAsBytesSync();
  }

  final entry = (manifest['entry'] ?? 'index.js').toString();
  if (!files.containsKey(entry)) {
    stderr.writeln('入口文件不存在：$entry（先运行 npm run build？）');
    exit(66);
  }
  for (final page in (manifest['pages'] as List)) {
    if (page is! Map) continue;
    final pageEntry = (page['entry'] ?? entry).toString();
    if (!files.containsKey(pageEntry)) {
      stderr.writeln('页面 ${page['id']} 的入口不存在：$pageEntry');
      exit(66);
    }
  }

  files['manifest.json'] = utf8.encode(
    const JsonEncoder.withIndent('  ').convert(manifest),
  );

  final archive = Archive();
  final sorted = files.keys.toList()..sort();
  for (final name in sorted) {
    final bytes = files[name]!;
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }
  final encoded = ZipEncoder().encode(archive);
  if (encoded == null) {
    stderr.writeln('打包失败');
    exit(70);
  }

  outDir.createSync(recursive: true);
  final output = File(
    '${outDir.path}${Platform.pathSeparator}${manifest['id']}.zytbplugin',
  );
  output.writeAsBytesSync(encoded, flush: true);
  stdout.writeln('已生成 ${output.path}');
  stdout.writeln('  id=${manifest['id']} version=${manifest['version']} '
      'files=${sorted.length} size=${(encoded.length / 1024).toStringAsFixed(1)} KB');
}
