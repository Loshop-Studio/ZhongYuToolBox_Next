import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_file_source_index.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_local_document.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_renderer.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_source.dart';

/// Fixtures for the record-file page layout: `header.bin`, `router.bin` and one
/// protobuf file per source, next to `snapshot.bin`/`screenshot.png`.
void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cloud_note_router_');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('reads header.bin page settings', () async {
    final page = await _buildPage(
      root,
      header: _header(
        defaultBackgroundColor: 0xfff6f0e9,
        lineColor: 0xffb0aeae,
        lineSpace: 64,
        lineType: 1,
        maxHeightTimes: 2,
      ),
    );

    final metadata = await page.readHeaderMetadata();

    expect(metadata, isNotNull);
    expect(metadata!.pageId, page.pageId);
    expect(metadata.width, 2200);
    expect(metadata.height, 1389);
    expect(metadata.defaultBackgroundColorArgb, 0xfff6f0e9);
    expect(metadata.lastBackgroundColorArgb, 0xffffffff);
    expect(metadata.lastBackgroundLineConfig?.colorArgb, 0xffb0aeae);
    expect(metadata.lastBackgroundLineConfig?.space, 64);
    expect(metadata.lastBackgroundLineConfig?.type, 1);
    expect(metadata.moveConfig?.isEnable, isTrue);
    expect(metadata.moveConfig?.maxHeightTimes, 2);
  });

  test('rejects a header without page dimensions', () async {
    final page = await _buildPage(
      root,
      header: Uint8List.fromList(
        _message(<int>[..._varintField(1, 6), ..._varintField(2, 0)]),
      ),
    );

    expect(await page.readHeaderMetadata(), isNull);
  });

  test('resolves router record files and slices one source entry', () async {
    final page = await _buildPage(
      root,
      touchInfoCount: 3,
      fileInfoCount: 2,
      routerFiles: const ['a_touch.bin', 'a_file.bin'],
    );

    final index = await CloudNoteFileSourceIndex.read(
      page,
      sourceFileNames: const ['a_touch.bin', 'a_file.bin'],
    );

    expect(index.isEmpty, isFalse);
    expect(index.declaredFileNames, {'a_touch.bin', 'a_file.bin'});
    final touch = index.lookup('a_touch.bin', 2) as CloudNoteTouchSource;
    expect(touch.touchInfo, hasLength(1));
    expect(touch.touchInfo.single.paint?.colorArgb, 0xff336699);
    expect(touch.touchInfo.single.events.single.x, 12);
    expect(index.lookup('a_touch.bin', 3), isNull);
    expect(index.lookup('a_file.bin', 1), isA<CloudNoteFileSource>());
    expect(
      (index.lookup('a_file.bin', 1)! as CloudNoteFileSource)
          .fileInfo
          .single
          .name,
      'image-1.png',
    );
  });

  test('ignores unknown files, traversal names and broken payloads', () async {
    final page = await _buildPage(root);
    final index = await CloudNoteFileSourceIndex.read(
      page,
      sourceFileNames: const [
        'a_touch.bin',
        'a_missing.bin',
        r'..\escape.bin',
        'sub/a_touch.bin',
        'C:a_touch.bin',
        'a_broken.bin',
        '..',
      ],
    );

    expect(index.lookup('a_touch.bin', 0), isNotNull);
    expect(index.lookup('a_missing.bin', 0), isNull);
    expect(index.lookup(r'..\escape.bin', 0), isNull);
    expect(index.lookup('sub/a_touch.bin', 0), isNull);
    expect(index.lookup('C:a_touch.bin', 0), isNull);
    expect(index.lookup('a_broken.bin', 0), isNull);
    expect(index.lookup('..', 0), isNull);
  });

  test('loader needs no page database to render record files', () async {
    final page = await _buildPage(root, touchInfoCount: 1);

    final content = await loadCloudNoteLocalPageContent(page);

    expect(page.hasPageDatabase, isFalse);
    expect(page.hasRouter, isTrue);
    expect(content.graph, isNotNull);
    expect(content.sourceResolver, isNotNull);
    expect(content.canRenderVector, isTrue);
    expect(content.screenshot, isNotNull);
  });

  test(
    'a referenced record file that is missing keeps the screenshot',
    () async {
      final page = await _buildPage(
        root,
        snapshotSourceFileName: 'a_missing.bin',
        routerFiles: const ['a_missing.bin'],
      );

      final content = await loadCloudNoteLocalPageContent(page);

      expect(content.sourceResolver, isNotNull);
      expect(content.canRenderVector, isFalse);
      expect(content.screenshot, isNotNull);
    },
  );
}

Future<CloudNoteLocalPage> _buildPage(
  Directory root, {
  Uint8List? header,
  int touchInfoCount = 1,
  int fileInfoCount = 1,
  List<String> routerFiles = const ['a_touch.bin'],
  String? snapshotSourceFileName,
}) async {
  final pageRoot = Directory('${root.path}${Platform.pathSeparator}1794');
  await pageRoot.create(recursive: true);
  final pageDirectory = Directory(
    '${pageRoot.path}${Platform.pathSeparator}page-id',
  );
  await pageDirectory.create(recursive: true);
  await File(
    '${pageDirectory.path}${Platform.pathSeparator}snapshot.bin',
  ).writeAsBytes(
    _snapshot(
      sourceFileName:
          snapshotSourceFileName ??
          (routerFiles.isEmpty ? 'a_touch.bin' : routerFiles.first),
    ),
  );
  await File(
    '${pageDirectory.path}${Platform.pathSeparator}screenshot.png',
  ).writeAsBytes(const [1, 2, 3]);
  await File(
    '${pageDirectory.path}${Platform.pathSeparator}header.bin',
  ).writeAsBytes(header ?? _header());
  await File(
    '${pageDirectory.path}${Platform.pathSeparator}router.bin',
  ).writeAsBytes(_router(routerFiles));
  await File(
    '${pageDirectory.path}${Platform.pathSeparator}a_touch.bin',
  ).writeAsBytes(_touchSource(touchInfoCount));
  await File(
    '${pageDirectory.path}${Platform.pathSeparator}a_file.bin',
  ).writeAsBytes(_fileSource(fileInfoCount));
  await File(
    '${pageDirectory.path}${Platform.pathSeparator}a_broken.bin',
  ).writeAsBytes(const [0x0a, 0xff]);
  final document = await CloudNoteLocalDocument.open(root.path);
  return document.pages.single;
}

Uint8List _snapshot({required String sourceFileName}) => Uint8List.fromList(
  _message([
    ..._messageField(
      2,
      _message([
        ..._bytesField(1, utf8.encode('graph')),
        ..._varintField(2, 1),
        ..._messageField(
          5,
          _message([
            ..._bytesField(1, utf8.encode('child')),
            ..._varintField(2, 3),
            ..._messageField(
              3,
              _message([
                ..._floatField(1, 0),
                ..._floatField(2, 0),
                ..._floatField(3, 100),
                ..._floatField(4, 100),
              ]),
            ),
            ..._bytesField(6, utf8.encode(sourceFileName)),
            ..._varintField(7, 0),
          ]),
        ),
      ]),
    ),
  ]),
);

Uint8List _header({
  int width = 2200,
  int height = 1389,
  int defaultBackgroundColor = 0xffffffff,
  int lastBackgroundColor = 0xffffffff,
  int lineColor = 0,
  double lineSpace = 64,
  int lineType = 1,
  int maxHeightTimes = 1,
}) => Uint8List.fromList(
  _message([
    ..._varintField(1, 6),
    ..._varintField(2, width),
    ..._varintField(3, height),
    ..._varintField(10, defaultBackgroundColor),
    ..._varintField(11, lastBackgroundColor),
    ..._messageField(
      12,
      _message([
        ..._varintField(1, 1),
        ..._varintField(2, 1),
        ..._varintField(3, 1),
        ..._varintField(6, maxHeightTimes),
        ..._varintField(7, 1),
      ]),
    ),
    if (lineColor != 0 || lineSpace > 0)
      ..._messageField(
        14,
        _message([
          if (lineColor != 0) ..._varintField(1, lineColor),
          ..._floatField(2, lineSpace),
          if (lineType != 0) ..._varintField(3, lineType),
        ]),
      ),
  ]),
);

/// `RouterRecord` fields 1..7 are repeated `{fileName, validate}` records.
Uint8List _router(List<String> fileNames) => Uint8List.fromList(
  _message([
    for (var index = 0; index < fileNames.length; index++)
      ..._messageField(
        index + 1,
        _message([
          ..._bytesField(1, utf8.encode(fileNames[index])),
          ..._bytesField(2, utf8.encode('validate')),
        ]),
      ),
  ]),
);

Uint8List _touchSource(int count) => Uint8List.fromList(
  _message([
    for (var index = 0; index < count; index++)
      ..._messageField(
        1,
        _message([
          ..._messageField(
            1,
            _message([
              ..._varintField(1, 1700000000000 + index),
              ..._floatField(3, 10.0 + index),
              ..._floatField(4, 20.0 + index),
            ]),
          ),
          ..._messageField(
            2,
            _message([..._floatField(1, 3), ..._varintField(2, 0xff336699)]),
          ),
        ]),
      ),
  ]),
);

Uint8List _fileSource(int count) => Uint8List.fromList(
  _message([
    for (var index = 0; index < count; index++)
      ..._messageField(
        1,
        _message([
          ..._bytesField(1, utf8.encode('image-$index.png')),
          ..._bytesField(4, utf8.encode('validate')),
        ]),
      ),
  ]),
);

List<int> _message(List<int> fields) => fields;

List<int> _messageField(int field, List<int> value) => <int>[
  ..._varint(field << 3 | 2),
  ..._varint(value.length),
  ...value,
];

List<int> _bytesField(int field, List<int> value) =>
    _messageField(field, value);

List<int> _varintField(int field, int value) => <int>[
  ..._varint(field << 3),
  ..._varint(value),
];

List<int> _floatField(int field, double value) {
  final bytes = ByteData(4)..setFloat32(0, value, Endian.little);
  return <int>[..._varint(field << 3 | 5), ...bytes.buffer.asUint8List()];
}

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
