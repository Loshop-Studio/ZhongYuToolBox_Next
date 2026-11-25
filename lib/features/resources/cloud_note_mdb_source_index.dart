import 'dart:typed_data';

import 'package:zy_board_renderer/cloud_mdb.dart';

import 'cloud_note_snapshot.dart';
import 'cloud_note_source.dart';

/// Resolves the source lists referenced by one page's GraphSnapshot.
///
/// ObjectBox stores source info as related entities rather than as standalone
/// protobuf files. This adapter preserves the protobuf `sourceId` list order
/// while keeping page selection scoped to the requested directory UUID.
class CloudNoteMdbSourceIndex {
  CloudNoteMdbSourceIndex._({
    required this.pageMatched,
    required Map<String, CloudNoteSource> sources,
  }) : _sources = Map.unmodifiable(sources);

  final bool pageMatched;
  final Map<String, CloudNoteSource> _sources;

  bool get isEmpty => _sources.isEmpty;

  /// Returns page UUIDs declared in this database's `PageEntity` rows.
  static Set<String> pageIds(Uint8List bytes) {
    final store = CloudMdbStore.read(bytes);
    final ids = <String>{};
    for (final page in store.rows['PageEntity']!.values) {
      final id = page.string('dirName');
      if (id != null && id.isNotEmpty) ids.add(id);
    }
    return Set.unmodifiable(ids);
  }

  /// Reads sources belonging only to the page whose directory UUID is [pageId].
  /// An unmatched UUID intentionally produces an empty index.
  static CloudNoteMdbSourceIndex read(
    Uint8List bytes, {
    required String pageId,
  }) {
    final store = CloudMdbStore.read(bytes);
    final pages =
        store.rows['PageEntity']!.values
            .where((page) => page.string('dirName') == pageId)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    if (pages.isEmpty) {
      return CloudNoteMdbSourceIndex._(pageMatched: false, sources: const {});
    }

    final recordEntityId = pages.first.long('recordEntityId');
    final sources = <String, CloudNoteSource>{};
    _readTouch(store, recordEntityId, sources);
    _readText(store, recordEntityId, sources);
    _readGeometry(store, recordEntityId, sources);
    _readFiles(store, recordEntityId, sources);
    _readMatrices(store, recordEntityId, sources);
    return CloudNoteMdbSourceIndex._(pageMatched: true, sources: sources);
  }

  /// Returns a one-item source wrapper for the GraphSnapshot `sourceId`.
  ///
  /// For example, a touch lookup returns a [CloudNoteTouchSource] whose
  /// `touchInfo` contains just the requested info entry. Unknown files and
  /// out-of-range source ids return null.
  CloudNoteSource? lookup(String sourceFileName, int sourceId) {
    if (!pageMatched || sourceId < 0) return null;
    return CloudNoteSource.slice(_sources[sourceFileName], sourceId);
  }
}

void _readTouch(
  CloudMdbStore store,
  int recordEntityId,
  Map<String, CloudNoteSource> sources,
) {
  for (final record in _sourceRecords(
    store,
    'TouchRecordEntity',
    recordEntityId,
  )) {
    final entries = <CloudNoteTouchInfo>[];
    for (final event in store.children(record, 'TouchEventEntity')) {
      final points = store.children(event, 'TouchInfoEntity');
      entries.add(
        CloudNoteTouchInfo(
          events: [
            for (final point in points)
              CloudNoteTouchEvent(
                eventTime: point.long('eventTime'),
                x: point.real('x'),
                y: point.real('y'),
              ),
          ],
          paint: _paint(event),
        ),
      );
    }
    // `sourceId` indexes the repeated event list inside this record's source
    // file.  Do not aggregate events from sibling TouchRecordEntity rows:
    // each row has its own fileName and independent source-id namespace.
    _putSource(sources, record, CloudNoteTouchSource(entries));
  }
}

void _readText(
  CloudMdbStore store,
  int recordEntityId,
  Map<String, CloudNoteSource> sources,
) {
  for (final record in _sourceRecords(
    store,
    'TextRecordEntity',
    recordEntityId,
  )) {
    final entries = [
      for (final info in store.children(record, 'TextInfoEntity'))
        CloudNoteTextInfo(
          content: info.string('content') ?? '',
          paint: _paint(info),
        ),
    ];
    _putSource(sources, record, CloudNoteTextSource(entries));
  }
}

void _readGeometry(
  CloudMdbStore store,
  int recordEntityId,
  Map<String, CloudNoteSource> sources,
) {
  for (final record in _sourceRecords(
    store,
    'GeometryRecordEntity',
    recordEntityId,
  )) {
    final entries = [
      for (final info in store.children(record, 'GeometryInfoEntity'))
        CloudNoteGeometryInfo(
          geometryType: info.int32('geometryType'),
          points: [
            for (final point in store.children(info, 'GeometryPointFEntity'))
              CloudNotePoint(x: point.real('x'), y: point.real('y')),
          ],
          paint: _paint(info),
        ),
    ];
    _putSource(sources, record, CloudNoteGeometrySource(entries));
  }
}

void _readFiles(
  CloudMdbStore store,
  int recordEntityId,
  Map<String, CloudNoteSource> sources,
) {
  for (final record in _sourceRecords(
    store,
    'FileRecordEntity',
    recordEntityId,
  )) {
    final entries = [
      for (final info in store.children(record, 'FileInfoEntity'))
        CloudNoteFileInfo(
          name: info.string('fileName') ?? '',
          width: info.int32('width'),
          height: info.int32('height'),
          validate: info.string('validate') ?? '',
        ),
    ];
    _putSource(sources, record, CloudNoteFileSource(entries));
  }
}

void _readMatrices(
  CloudMdbStore store,
  int recordEntityId,
  Map<String, CloudNoteSource> sources,
) {
  for (final record in _sourceRecords(
    store,
    'MatrixRecordEntity',
    recordEntityId,
  )) {
    final entries = [
      for (final event in store.children(record, 'MatrixEventEntity'))
        CloudNoteMatrixInfo([
          for (final info in store.children(event, 'MatrixInfoEntity'))
            CloudNoteMatrix(
              eventTime: info.long('eventTime'),
              scaleX: info.real('scaleX'),
              skewX: info.real('skewX'),
              transX: info.real('transX'),
              skewY: info.real('skewY'),
              scaleY: info.real('scaleY'),
              transY: info.real('transY'),
              perSp0: info.real('perSp0'),
              perSp1: info.real('perSp1'),
              perSp2: info.real('perSp2'),
            ),
        ]),
    ];
    _putSource(sources, record, CloudNoteMatrixSource(entries));
  }
}

List<MdbRow> _sourceRecords(
  CloudMdbStore store,
  String type,
  int recordEntityId,
) {
  final rows =
      (store.rows[type]?.values ?? const <MdbRow>[])
          .where((row) => row.long('recordId') == recordEntityId)
          .toList()
        ..sort((a, b) => a.id.compareTo(b.id));
  return rows;
}

void _putSource(
  Map<String, CloudNoteSource> sources,
  MdbRow record,
  CloudNoteSource source,
) {
  final fileName = record.string('fileName');
  if (fileName != null && fileName.isNotEmpty) sources[fileName] = source;
}

CloudNotePaint _paint(MdbRow row) => CloudNotePaint(
  width: row.real('width'),
  color: row.int32('color'),
  spacing: row.real('spacing'),
  itemLength: row.real('itemLength'),
  style: row.int32('style'),
  textSize: row.real('textSize'),
);
