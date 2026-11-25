import 'dart:typed_data';

import 'package:zy_board_renderer/cloud_mdb.dart';

import 'cloud_note_snapshot.dart';

/// Page settings stored outside GraphSnapshot.
///
/// Newer pages keep them in the ObjectBox page database (`page_mdb/data.mdb`);
/// pages written by the record-file layout keep the same values in a
/// standalone `header.bin` protobuf. Both container layouts describe the same
/// `Header` message, so one metadata type renders either page.
///
/// The header dimensions describe the original viewport. A saved screenshot
/// may be taller when [moveConfig] allows content below that viewport.
class CloudNotePageMetadata {
  const CloudNotePageMetadata({
    required this.pageId,
    required this.width,
    required this.height,
    required this.version,
    required this.defaultBackgroundColor,
    required this.lastBackgroundColor,
    this.defaultBackgroundLineConfig,
    this.lastBackgroundLineConfig,
    this.moveConfig,
  });

  final String pageId;
  final int width;
  final int height;
  final int version;

  /// Native signed Android ARGB colors. Use the ARGB getters when painting.
  final int defaultBackgroundColor;
  final int lastBackgroundColor;
  final CloudNoteBackgroundLineConfig? defaultBackgroundLineConfig;
  final CloudNoteBackgroundLineConfig? lastBackgroundLineConfig;
  final CloudNoteMoveConfig? moveConfig;

  int get defaultBackgroundColorArgb => defaultBackgroundColor & 0xffffffff;
  int get lastBackgroundColorArgb => lastBackgroundColor & 0xffffffff;

  /// Reads the header belonging to this directory UUID, not the first header
  /// in a database that may contain several pages.
  static CloudNotePageMetadata? read(
    Uint8List bytes, {
    required String pageId,
  }) => fromStore(CloudMdbStore.read(bytes), pageId: pageId);

  /// Reuses a decoded database when callers also need its source records.
  static CloudNotePageMetadata? fromStore(
    CloudMdbStore store, {
    required String pageId,
  }) {
    final pages =
        (store.rows['PageEntity']?.values ?? const <MdbRow>[])
            .where((row) => row.string('dirName') == pageId)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    if (pages.isEmpty) return null;
    final headerId = pages.first.long('headerEntityId');
    final header = store.rows['HeaderEntity']?[headerId];
    if (header == null) return null;
    return CloudNotePageMetadata(
      pageId: pageId,
      width: header.int32('width'),
      height: header.int32('height'),
      version: header.int32('version'),
      defaultBackgroundColor: header.int32('defaultBackgroundColor'),
      lastBackgroundColor: header.int32('lastBackgroundColor'),
      defaultBackgroundLineConfig: _lineConfig(
        store,
        header.long('defaultBackgroundLineConfigId'),
      ),
      lastBackgroundLineConfig: _lineConfig(
        store,
        header.long('lastBackgroundLineConfigId'),
      ),
      moveConfig: _moveConfig(store, header.long('moveConfigId')),
    );
  }

  /// Reads the standalone `header.bin` of the record-file page layout.
  ///
  /// A header without usable dimensions returns null so the painter keeps its
  /// bounds-derived layout instead of painting a zero-sized or black page.
  static CloudNotePageMetadata? fromHeader(
    Uint8List bytes, {
    required String pageId,
  }) {
    final reader = CloudNoteProtoReader(bytes);
    var version = 0;
    var width = 0;
    var height = 0;
    var defaultBackgroundColor = 0;
    var lastBackgroundColor = 0;
    CloudNoteBackgroundLineConfig? defaultBackgroundLineConfig;
    CloudNoteBackgroundLineConfig? lastBackgroundLineConfig;
    CloudNoteMoveConfig? moveConfig;
    while (!reader.done) {
      final field = reader.readTag();
      switch (field.number) {
        case 1:
          expectCloudNoteWire(field, 0);
          version = reader.readInt32();
        case 2:
          expectCloudNoteWire(field, 0);
          width = reader.readInt32();
        case 3:
          expectCloudNoteWire(field, 0);
          height = reader.readInt32();
        case 10:
          expectCloudNoteWire(field, 0);
          defaultBackgroundColor = reader.readInt32();
        case 11:
          expectCloudNoteWire(field, 0);
          lastBackgroundColor = reader.readInt32();
        case 12:
          expectCloudNoteWire(field, 2);
          moveConfig = _headerMoveConfig(reader.readBytes());
        case 13:
          expectCloudNoteWire(field, 2);
          defaultBackgroundLineConfig = _headerLineConfig(reader.readBytes());
        case 14:
          expectCloudNoteWire(field, 2);
          lastBackgroundLineConfig = _headerLineConfig(reader.readBytes());
        default:
          reader.skip(field.wireType);
      }
    }
    if (width <= 0 || height <= 0) return null;
    return CloudNotePageMetadata(
      pageId: pageId,
      width: width,
      height: height,
      version: version,
      defaultBackgroundColor: defaultBackgroundColor,
      lastBackgroundColor: lastBackgroundColor,
      defaultBackgroundLineConfig: defaultBackgroundLineConfig,
      lastBackgroundLineConfig: lastBackgroundLineConfig,
      moveConfig: moveConfig,
    );
  }
}

class CloudNoteBackgroundLineConfig {
  const CloudNoteBackgroundLineConfig({
    required this.color,
    required this.space,
    required this.type,
    required this.width,
  });

  final int color;
  final double space;

  /// Native enum: 0 draws horizontal rules; 1 also draws vertical rules.
  final int type;
  final double width;

  int get colorArgb => color & 0xffffffff;
}

class CloudNoteMoveConfig {
  const CloudNoteMoveConfig({
    required this.isEnable,
    required this.verticalTranslate,
    required this.horizontalTranslate,
    required this.scale,
    required this.rotate,
    required this.maxHeightTimes,
    required this.maxWidthTimes,
  });

  final bool isEnable;
  final bool verticalTranslate;
  final bool horizontalTranslate;
  final bool scale;
  final bool rotate;
  final int maxHeightTimes;
  final int maxWidthTimes;
}

CloudNoteBackgroundLineConfig? _lineConfig(CloudMdbStore store, int id) {
  final row = store.rows['BackgroundLineConfigEntity']?[id];
  if (row == null) return null;
  return CloudNoteBackgroundLineConfig(
    color: row.int32('lineColor'),
    space: row.real('lineSpace'),
    type: row.int32('lineType'),
    width: row.real('lineWidth'),
  );
}

CloudNoteMoveConfig? _moveConfig(CloudMdbStore store, int id) {
  final row = store.rows['MoveConfigEntity']?[id];
  if (row == null) return null;
  return CloudNoteMoveConfig(
    isEnable: row.flag('isEnable'),
    verticalTranslate: row.flag('verticalTranslate'),
    horizontalTranslate: row.flag('horizontalTranslate'),
    scale: row.flag('scale'),
    rotate: row.flag('rotate'),
    maxHeightTimes: row.int32('maxHeightTimes'),
    maxWidthTimes: row.int32('maxWidthTimes'),
  );
}

/// Decodes the `BackgroundLineConfig` message embedded in `header.bin`.
CloudNoteBackgroundLineConfig? _headerLineConfig(Uint8List bytes) {
  final reader = CloudNoteProtoReader(bytes);
  var color = 0;
  var space = 0.0;
  var type = 0;
  var width = 0.0;
  while (!reader.done) {
    final field = reader.readTag();
    switch (field.number) {
      case 1:
        expectCloudNoteWire(field, 0);
        color = reader.readInt32();
      case 2:
        expectCloudNoteWire(field, 5);
        space = reader.readFloat();
      case 3:
        expectCloudNoteWire(field, 0);
        type = reader.readInt32();
      case 4:
        expectCloudNoteWire(field, 5);
        width = reader.readFloat();
      default:
        reader.skip(field.wireType);
    }
  }
  return CloudNoteBackgroundLineConfig(
    color: color,
    space: space,
    type: type,
    width: width,
  );
}

/// Decodes the `MoveConfig` message embedded in `header.bin`.
CloudNoteMoveConfig? _headerMoveConfig(Uint8List bytes) {
  final reader = CloudNoteProtoReader(bytes);
  var isEnable = false;
  var verticalTranslate = false;
  var horizontalTranslate = false;
  var scale = false;
  var rotate = false;
  var maxHeightTimes = 0;
  var maxWidthTimes = 0;
  while (!reader.done) {
    final field = reader.readTag();
    switch (field.number) {
      case 1:
        expectCloudNoteWire(field, 0);
        isEnable = reader.readInt32() != 0;
      case 2:
        expectCloudNoteWire(field, 0);
        verticalTranslate = reader.readInt32() != 0;
      case 3:
        expectCloudNoteWire(field, 0);
        horizontalTranslate = reader.readInt32() != 0;
      case 4:
        expectCloudNoteWire(field, 0);
        scale = reader.readInt32() != 0;
      case 5:
        expectCloudNoteWire(field, 0);
        rotate = reader.readInt32() != 0;
      case 6:
        expectCloudNoteWire(field, 0);
        maxHeightTimes = reader.readInt32();
      case 7:
        expectCloudNoteWire(field, 0);
        maxWidthTimes = reader.readInt32();
      default:
        reader.skip(field.wireType);
    }
  }
  return CloudNoteMoveConfig(
    isEnable: isEnable,
    verticalTranslate: verticalTranslate,
    horizontalTranslate: horizontalTranslate,
    scale: scale,
    rotate: rotate,
    maxHeightTimes: maxHeightTimes,
    maxWidthTimes: maxWidthTimes,
  );
}
