import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_local_document.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cloud_note_fixture_');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('keeps one latest copy per timestamp without API indexes', () async {
    final oldPage = Directory(
      '${root.path}${Platform.pathSeparator}100${Platform.pathSeparator}page-b',
    );
    final newPageA = Directory(
      '${root.path}${Platform.pathSeparator}200${Platform.pathSeparator}page-a',
    );
    final newPageB = Directory(
      '${root.path}${Platform.pathSeparator}200${Platform.pathSeparator}page-b',
    );
    await oldPage.create(recursive: true);
    await newPageA.create(recursive: true);
    await newPageB.create(recursive: true);
    await File(
      '${oldPage.path}${Platform.pathSeparator}snapshot.bin',
    ).writeAsBytes(const [0x0a, 0x00]);
    await File(
      '${newPageA.path}${Platform.pathSeparator}screenshot.png',
    ).writeAsBytes(const [1, 2, 3]);
    final newPageBImage = File(
      '${newPageB.path}${Platform.pathSeparator}screenshot.png',
    );
    await newPageBImage.writeAsBytes(const [4, 5, 6]);
    await File(
      '${newPageA.path}${Platform.pathSeparator}screenshot.png',
    ).setLastModified(DateTime(2024));
    await newPageBImage.setLastModified(DateTime(2025));

    final document = await CloudNoteLocalDocument.open(root.path);

    expect(document.pages, hasLength(2));
    expect(document.pages[0].versionId, '100');
    expect(document.pages[0].pageId, 'page-b');
    expect(document.pages[1].versionId, '200');
    expect(document.pages[1].pageId, 'page-b');
    expect(await document.pages[1].readScreenshot(), [4, 5, 6]);
  });

  test('keeps timestamp pages omitted by a partial API index', () async {
    final indexed = Directory(
      '${root.path}${Platform.pathSeparator}100${Platform.pathSeparator}indexed',
    );
    final unindexed = Directory(
      '${root.path}${Platform.pathSeparator}200${Platform.pathSeparator}unindexed',
    );
    for (final page in [indexed, unindexed]) {
      await page.create(recursive: true);
      await File(
        '${page.path}${Platform.pathSeparator}snapshot.bin',
      ).writeAsBytes(const [0x0a, 0x00]);
    }

    final document = await CloudNoteLocalDocument.open(
      root.path,
      pageIndicesByVersion: const {'100': 4},
    );

    expect(document.pages, hasLength(2));
    expect(document.pages.map((page) => page.pageId), ['indexed', 'unindexed']);
    expect(document.pages.map((page) => page.pageIndex), [4, null]);
  });

  test('corrupt MDB still falls back to the latest physical copy', () async {
    final copyA = Directory(
      '${root.path}${Platform.pathSeparator}100${Platform.pathSeparator}copy-a',
    );
    final copyB = Directory(
      '${root.path}${Platform.pathSeparator}100${Platform.pathSeparator}copy-b',
    );
    final database = File(
      '${root.path}${Platform.pathSeparator}100${Platform.pathSeparator}page_mdb${Platform.pathSeparator}data.mdb',
    );
    await copyA.create(recursive: true);
    await copyB.create(recursive: true);
    await database.create(recursive: true);
    final snapshotA = File(
      '${copyA.path}${Platform.pathSeparator}snapshot.bin',
    );
    final snapshotB = File(
      '${copyB.path}${Platform.pathSeparator}snapshot.bin',
    );
    await snapshotA.writeAsBytes(const [0x0a, 0x00]);
    await snapshotB.writeAsBytes(const [0x0a, 0x00]);
    await database.writeAsBytes(const [1, 2, 3]);
    await snapshotA.setLastModified(DateTime(2024));
    await snapshotB.setLastModified(DateTime(2025));

    final document = await CloudNoteLocalDocument.open(root.path);

    expect(document.pages, hasLength(1));
    expect(document.pages.single.pageId, 'copy-b');
  });

  test('uses API page index instead of graph id and keeps newest snapshot', () async {
    final oldPage = Directory(
      '${root.path}${Platform.pathSeparator}100${Platform.pathSeparator}old-id',
    );
    final newerPage = Directory(
      '${root.path}${Platform.pathSeparator}300${Platform.pathSeparator}new-id',
    );
    final otherPage = Directory(
      '${root.path}${Platform.pathSeparator}200${Platform.pathSeparator}other-id',
    );
    for (final page in [oldPage, newerPage, otherPage]) {
      await page.create(recursive: true);
    }
    await File(
      '${oldPage.path}${Platform.pathSeparator}snapshot.bin',
    ).writeAsBytes(_snapshotWithGraphId('logical-page-1'));
    await File(
      '${newerPage.path}${Platform.pathSeparator}snapshot.bin',
    ).writeAsBytes(_snapshotWithGraphId('logical-page-1'));
    await File(
      '${otherPage.path}${Platform.pathSeparator}snapshot.bin',
    ).writeAsBytes(_snapshotWithGraphId('logical-page-2'));

    final document = await CloudNoteLocalDocument.open(
      root.path,
      pageIndicesByVersion: const {'100': 5, '300': 5, '200': 2},
    );

    expect(document.pages, hasLength(2));
    expect(document.pages.map((page) => '${page.versionId}/${page.pageId}'), [
      '200/other-id',
      '300/new-id',
    ]);
    expect(document.pages.map((page) => page.pageIndex), [2, 5]);
  });

  test('orders pages by API page index instead of timestamp or UUID', () async {
    final firstPageOld = Directory(
      '${root.path}${Platform.pathSeparator}100${Platform.pathSeparator}z-first-page',
    );
    final secondPage = Directory(
      '${root.path}${Platform.pathSeparator}200${Platform.pathSeparator}a-second-page',
    );
    final firstPageLatest = Directory(
      '${root.path}${Platform.pathSeparator}300${Platform.pathSeparator}z-current-page',
    );
    for (final page in [firstPageOld, secondPage, firstPageLatest]) {
      await page.create(recursive: true);
    }
    await File(
      '${firstPageOld.path}${Platform.pathSeparator}snapshot.bin',
    ).writeAsBytes(_snapshotWithGraphId('first-logical-page'));
    await File(
      '${secondPage.path}${Platform.pathSeparator}snapshot.bin',
    ).writeAsBytes(_snapshotWithGraphId('second-logical-page'));
    await File(
      '${firstPageLatest.path}${Platform.pathSeparator}snapshot.bin',
    ).writeAsBytes(_snapshotWithGraphId('first-logical-page'));

    final document = await CloudNoteLocalDocument.open(
      root.path,
      pageIndicesByVersion: const {'100': 0, '200': 1, '300': 0},
    );

    expect(document.pages, hasLength(2));
    expect(document.pages.map((page) => '${page.versionId}/${page.pageId}'), [
      '300/z-current-page',
      '200/a-second-page',
    ]);
    expect(document.pages.map((page) => page.pageIndex), [0, 1]);
  });

  test('resolves eight physical snapshots to seven API pages', () async {
    final snapshots = <({String version, String page, String graph})>[
      (version: '1794379736028', page: 'page-one-v1', graph: 'page-one'),
      (version: '1794379857297', page: 'page-two-copy-a', graph: 'page-two'),
      (version: '1794379857297', page: 'page-two-copy-b', graph: 'page-two'),
      (version: '1794379877853', page: 'page-two-v2', graph: 'page-two'),
      (version: '1794379879534', page: 'page-one-v2', graph: 'page-one'),
      (version: '1794379881257', page: 'page-two-v3', graph: 'page-two'),
      (version: '1794379885372', page: 'page-one-v3', graph: 'page-one'),
      (version: '1794379886935', page: 'page-two-v4', graph: 'page-two'),
    ];
    for (final item in snapshots) {
      final page = Directory(
        '${root.path}${Platform.pathSeparator}${item.version}${Platform.pathSeparator}${item.page}',
      );
      await page.create(recursive: true);
      await File(
        '${page.path}${Platform.pathSeparator}snapshot.bin',
      ).writeAsBytes(_snapshotWithGraphId(item.graph));
    }

    final document = await CloudNoteLocalDocument.open(
      root.path,
      pageIndicesByVersion: const {
        '1794379736028': 0,
        '1794379857297': 6,
        '1794379877853': 1,
        '1794379879534': 2,
        '1794379881257': 3,
        '1794379885372': 4,
        '1794379886935': 5,
      },
      preferredPageDirectoriesByVersion: const {
        '1794379857297': {'page-two-copy-b'},
      },
    );

    expect(document.pages, hasLength(7));
    expect(document.pages.map((page) => page.pageIndex), [0, 1, 2, 3, 4, 5, 6]);
    expect(document.pages.last.pageId, 'page-two-copy-b');
  });

  test('prefers the PageEntity directory for duplicate page indexes', () async {
    final orphan = Directory(
      '${root.path}${Platform.pathSeparator}200${Platform.pathSeparator}149d',
    );
    final selected = Directory(
      '${root.path}${Platform.pathSeparator}200${Platform.pathSeparator}bbd4',
    );
    await orphan.create(recursive: true);
    await selected.create(recursive: true);
    for (final page in [orphan, selected]) {
      await File(
        '${page.path}${Platform.pathSeparator}snapshot.bin',
      ).writeAsBytes(_snapshotWithGraphId('logical-page-2'));
    }

    final document = await CloudNoteLocalDocument.open(
      root.path,
      pageIndicesByVersion: const {'200': 6},
      preferredPageDirectoriesByVersion: const <String, Set<String>>{
        '200': {'bbd4'},
      },
    );

    expect(document.pages, hasLength(1));
    expect(document.pages.single.pageId, 'bbd4');
  });

  test('reads API page indexes persisted by resource sync', () async {
    final firstPage = Directory(
      '${root.path}${Platform.pathSeparator}100${Platform.pathSeparator}page-a',
    );
    final secondPage = Directory(
      '${root.path}${Platform.pathSeparator}200${Platform.pathSeparator}page-b',
    );
    for (final page in [firstPage, secondPage]) {
      await page.create(recursive: true);
      await File(
        '${page.path}${Platform.pathSeparator}screenshot.png',
      ).writeAsBytes([1]);
    }
    await File(
      '${root.path}${Platform.pathSeparator}.cloud_note_resource_index.json',
    ).writeAsString(
      '{"fileId":"fixture","pages":[{"versionId":"100","pageIndex":1},{"versionId":"200","pageIndex":0}]}',
    );

    final document = await CloudNoteLocalDocument.open(root.path);

    expect(document.pages.map((page) => page.pageId), ['page-b', 'page-a']);
    expect(document.pages.map((page) => page.pageIndex), [0, 1]);
  });

  test('lists shared images and rejects path traversal', () async {
    final page = Directory(
      '${root.path}${Platform.pathSeparator}100${Platform.pathSeparator}page',
    );
    final imageDirectory = Directory(
      '${root.path}${Platform.pathSeparator}100${Platform.pathSeparator}res${Platform.pathSeparator}image',
    );
    await page.create(recursive: true);
    await imageDirectory.create(recursive: true);
    await File(
      '${page.path}${Platform.pathSeparator}screenshot.png',
    ).writeAsBytes(const [0]);
    await File(
      '${imageDirectory.path}${Platform.pathSeparator}b.webp',
    ).writeAsBytes(const [2]);
    await File(
      '${imageDirectory.path}${Platform.pathSeparator}a.jpg',
    ).writeAsBytes(const [1]);

    final document = await CloudNoteLocalDocument.open(root.path);
    final localPage = document.pages.single;
    expect(
      (await localPage.listImageFiles()).map(
        (file) => file.uri.pathSegments.last,
      ),
      ['a.jpg', 'b.webp'],
    );
    expect(localPage.resolveImage('a.jpg')?.path, endsWith('a.jpg'));
    expect(
      localPage.resolveImage('res/image/a.jpg')?.path,
      localPage.resolveImage('a.jpg')?.path,
    );
    expect(
      localPage.resolveImage('image/a.jpg')?.path,
      localPage.resolveImage('a.jpg')?.path,
    );
    expect(localPage.resolveImage(r'..\secret.txt'), isNull);
    expect(localPage.resolveImage('/tmp/secret.txt'), isNull);
  });

  test('accepts a direct page directory', () async {
    final page = Directory('${root.path}${Platform.pathSeparator}page-id');
    await page.create(recursive: true);
    await File(
      '${page.path}${Platform.pathSeparator}snapshot.bin',
    ).writeAsBytes(const [0x0a, 0x00]);

    final document = await CloudNoteLocalDocument.open(page.path);

    expect(document.pages, hasLength(1));
    expect(document.pages.single.pageId, 'page-id');
    expect(document.pages.single.versionDirectory.path, page.path);
  });

  test('direct page directory uses shared resources from its version', () async {
    final version = Directory('${root.path}${Platform.pathSeparator}100');
    final page = Directory('${version.path}${Platform.pathSeparator}page-id');
    final database = File(
      '${version.path}${Platform.pathSeparator}page_mdb${Platform.pathSeparator}data.mdb',
    );
    final image = File(
      '${version.path}${Platform.pathSeparator}res${Platform.pathSeparator}image${Platform.pathSeparator}picture.png',
    );
    await page.create(recursive: true);
    await database.parent.create(recursive: true);
    await image.parent.create(recursive: true);
    await File(
      '${page.path}${Platform.pathSeparator}snapshot.bin',
    ).writeAsBytes(const [0x0a, 0x00]);
    await database.writeAsBytes(const [1]);
    await image.writeAsBytes(const [2]);

    final document = await CloudNoteLocalDocument.open(page.path);
    final localPage = document.pages.single;

    expect(localPage.versionDirectory.path, version.path);
    expect(localPage.versionId, '100');
    expect(localPage.databaseFile.path, database.path);
    expect(localPage.resolveImage('picture.png')?.path, image.path);
  });

  test('throws for a missing directory', () async {
    final missing = '${root.path}${Platform.pathSeparator}missing';
    expect(
      () => CloudNoteLocalDocument.open(missing),
      throwsA(isA<FileSystemException>()),
    );
  });
}

List<int> _snapshotWithGraphId(String id) =>
    _messageField(2, _message(_bytesField(1, id.codeUnits)));

List<int> _message(List<int> fields) => fields;

List<int> _messageField(int field, List<int> value) => <int>[
  ..._varint(field << 3 | 2),
  ..._varint(value.length),
  ...value,
];

List<int> _bytesField(int field, List<int> value) =>
    _messageField(field, value);

List<int> _varint(int value) {
  final bytes = <int>[];
  var remaining = value;
  do {
    var byte = remaining & 0x7f;
    remaining >>= 7;
    if (remaining != 0) byte |= 0x80;
    bytes.add(byte);
  } while (remaining != 0);
  return bytes;
}
