import 'dart:io';

import 'package:zhongyu_toolbox/features/resources/cloud_note_file_source_index.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_mdb_source_index.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_local_document.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_snapshot.dart';
import 'package:zy_board_renderer/cloud_mdb.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    throw ArgumentError('用法: dart run tool/inspect_cloud.dart <笔记目录>');
  }
  final root = args.first;
  final rootDirectory = Directory(root);
  final physical = <CloudNoteLocalPage>[];
  for (final version
      in rootDirectory.listSync(followLinks: false).whereType<Directory>()) {
    for (final pageDirectory
        in version.listSync(followLinks: false).whereType<Directory>()) {
      final snapshot = File(
        '${pageDirectory.path}${Platform.pathSeparator}snapshot.bin',
      );
      final screenshot = File(
        '${pageDirectory.path}${Platform.pathSeparator}screenshot.png',
      );
      if (!snapshot.existsSync() && !screenshot.existsSync()) continue;
      physical.add(
        CloudNoteLocalPage(
          versionDirectory: version,
          directory: pageDirectory,
          versionId: _basename(version.path),
          pageId: _basename(pageDirectory.path),
        ),
      );
    }
  }
  physical.sort(
    (a, b) =>
        '${a.versionId}/${a.pageId}'.compareTo('${b.versionId}/${b.pageId}'),
  );
  print('physicalSnapshots=${physical.length}');
  for (final page in physical) {
    final snapshot = await page.readParsedSnapshot();
    print(
      ' physical ${page.versionId}/${page.pageId} graph=${snapshot?.graphSnapshot?.id} child=${snapshot?.graphSnapshot?.childGraph.length}',
    );
  }
  final doc = await CloudNoteLocalDocument.open(root);
  print('pages=${doc.pages.length}');
  for (final page in doc.pages) {
    print(
      'page ${page.versionId}/${page.pageId} '
      'db=${page.hasPageDatabase} router=${page.hasRouter}',
    );
    final snap = await page.readParsedSnapshot();
    print(
      ' graph=${snap?.graphSnapshot?.id} enum=${snap?.graphSnapshot?.graphEnum} child=${snap?.graphSnapshot?.childGraph.length}',
    );
    _printGraph(snap?.graphSnapshot, indent: '  ');
    final metadata = await page.readHeaderMetadata();
    print(' header=${metadata?.width}x${metadata?.height}');
    if (page.databaseFile.existsSync()) {
      final bytes = await page.databaseFile.readAsBytes();
      final store = CloudMdbStore.read(bytes);
      final idx = CloudNoteMdbSourceIndex.read(bytes, pageId: page.pageId);
      print(' idx empty=${idx.isEmpty} matched=${idx.pageMatched}');
      print(' entityCounts=${store.counts}');
      final rows = store.rows['PageEntity']!.values.where(
        (row) => row.string('dirName') == page.pageId,
      );
      for (final row in rows) {
        final recordId = row.long('recordEntityId');
        print('  recordEntityId=$recordId');
        for (final (recordType, childType) in [
          ('TouchRecordEntity', 'TouchEventEntity'),
          ('TextRecordEntity', 'TextInfoEntity'),
          ('GeometryRecordEntity', 'GeometryInfoEntity'),
          ('FileRecordEntity', 'FileInfoEntity'),
          ('MatrixRecordEntity', 'MatrixEventEntity'),
        ]) {
          final records = (store.rows[recordType]?.values ?? const <MdbRow>[])
              .where((record) => record.long('recordId') == recordId)
              .toList();
          for (final record in records) {
            print(
              '  $recordType ${record.string('fileName')} entries=${store.children(record, childType).length}',
            );
          }
        }
      }
    } else if (page.hasRouter) {
      final index = await CloudNoteFileSourceIndex.read(page);
      print(
        ' routerFiles=${index.declaredFileNames} loaded=${index.isEmpty ? 0 : index.declaredFileNames.length}',
      );
    }
  }
}

void _printGraph(CloudNoteGraph? graph, {required String indent}) {
  if (graph == null) return;
  print(
    '$indent node enum=${graph.graphEnum} source=${graph.sourceFileName}:${graph.sourceId} points=${graph.pointList.length} text=${graph.content?.length ?? 0} file=${graph.filePath}',
  );
  for (final child in graph.childGraph) {
    _printGraph(child, indent: '$indent  ');
  }
}

String _basename(String path) {
  final normalized = path.replaceAll('\\', '/');
  return normalized.substring(normalized.lastIndexOf('/') + 1);
}
