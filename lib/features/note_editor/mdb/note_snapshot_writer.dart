import 'dart:typed_data';

import 'package:zy_board_renderer/note_codec.dart';

/// Serializes the native cloud-note protobuf messages used by a `page_mdb`
/// directory: `snapshot.bin`, `header.bin`, `router.bin` and `page_router.bin`.
///
/// The message classes are generated from the client's `.proto` files, so the
/// writer only fills in fields; no protobuf wire encoding is done by hand.
class NoteMdbSnapshotWriter {
  NoteMdbSnapshotWriter._();

  /// Builds `snapshot.bin`: a [PageSnapshot] whose `graphSnapshot` is the root
  /// bounded container of [root].
  static Uint8List build(MdbSnapshotGraph root) {
    final snapshot = PageSnapshot(
      cameraMatrix: Matrix(scaleX: 1, scaleY: 1),
      graphSnapshot: _graph(root),
    );
    return snapshot.writeToBuffer();
  }

  /// Builds `header.bin` for the record-file layout.
  static Uint8List buildHeader(MdbSnapshotHeader header) {
    final message = Header(
      version: header.version,
      width: header.width,
      height: header.height,
      createDate: Int64(header.createDate),
      updateDate: Int64(header.updateDate),
      duration: Int64(header.duration),
      convertUrl: header.convertUrl,
      defaultBackgroundColor: header.defaultBackgroundColor,
      lastBackgroundColor: header.lastBackgroundColor,
      defaultBackgroundLineConfig: header.lineConfig == null
          ? null
          : BackgroundLineConfig(
              lineColor: header.lineConfig!.color,
              lineSpace: header.lineConfig!.space,
              lineType: BackgroundLineTypeEnum
                  .values[header.lineConfig!.type.clamp(0, 1)],
              lineWidth: header.lineConfig!.width,
            ),
      lastBackgroundLineConfig: header.lineConfig == null
          ? null
          : BackgroundLineConfig(
              lineColor: header.lineConfig!.color,
              lineSpace: header.lineConfig!.space,
              lineType: BackgroundLineTypeEnum
                  .values[header.lineConfig!.type.clamp(0, 1)],
              lineWidth: header.lineConfig!.width,
            ),
    );
    return message.writeToBuffer();
  }

  /// Builds `router.bin`, which lists every source file plus its SHA-256.
  static Uint8List buildRouterRecord(MdbRouterRecord record) {
    RouterRecord_SourceCommandRecord entry(String fileName, String validate) =>
        RouterRecord_SourceCommandRecord(
          fileName: fileName,
          validate: validate,
        );
    final message = RouterRecord(
      touchSourceRecord: <RouterRecord_SourceCommandRecord>[
        for (final item in record.touch) entry(item.fileName, item.validate),
      ],
      textSourceRecord: <RouterRecord_SourceCommandRecord>[
        for (final item in record.text) entry(item.fileName, item.validate),
      ],
      geometrySourceRecord: <RouterRecord_SourceCommandRecord>[
        for (final item in record.geometry) entry(item.fileName, item.validate),
      ],
      fileSourceRecord: <RouterRecord_SourceCommandRecord>[
        for (final item in record.file) entry(item.fileName, item.validate),
      ],
      matrixSourceRecord: <RouterRecord_SourceCommandRecord>[
        for (final item in record.matrix) entry(item.fileName, item.validate),
      ],
      audioRecord: <RouterRecord_SourceCommandRecord>[
        for (final item in record.audio) entry(item.fileName, item.validate),
      ],
      commandRecord: <RouterRecord_SourceCommandRecord>[
        for (final item in record.command) entry(item.fileName, item.validate),
      ],
    );
    return message.writeToBuffer();
  }

  /// Builds `page_router.bin`, the version-level page order index.
  static Uint8List buildPageRouter(List<MdbPageInfo> pages) {
    final message = PageRouter(
      pageInfo: <PageRouter_PageInfo>[
        for (final page in pages)
          PageRouter_PageInfo(name: page.name, pageIndex: page.pageIndex),
      ],
    );
    return message.writeToBuffer();
  }

  static PageSnapshot_GraphSnapshot _graph(MdbSnapshotGraph graph) {
    final builder = PageSnapshot_GraphSnapshot(
      id: graph.id ?? 'snapshot-${DateTime.now().microsecondsSinceEpoch}',
      graphEnum: GraphEnum.values[graph.graphEnum.clamp(0, 6)],
      outRect: RectF(
        left: graph.rect.left,
        top: graph.rect.top,
        right: graph.rect.right,
        bottom: graph.rect.bottom,
      ),
      matrix: Matrix(
        // Android's Matrix keeps the homogeneous w term at 1; leaving it at 0
        // makes the rebuilt affine transform degenerate.
        perSp2: 1,
        scaleX: graph.matrix.scaleX,
        skewX: graph.matrix.skewX,
        transX: graph.matrix.transX,
        skewY: graph.matrix.skewY,
        scaleY: graph.matrix.scaleY,
        transY: graph.matrix.transY,
      ),
    );
    if (graph.paint != null) {
      builder.paint = Paint(
        width: graph.paint!.width,
        // Protobuf int32 is signed while ARGB colors are unsigned.
        color: graph.paint!.color.toSigned(32),
        spacing: graph.paint!.spacing,
        itemLength: graph.paint!.itemLength,
        style: graph.paint!.style,
        textSize: graph.paint!.textSize,
      );
    }
    if (graph.content != null && graph.content!.isNotEmpty) {
      builder.content = graph.content!;
    }
    if (graph.filePath != null && graph.filePath!.isNotEmpty) {
      builder.filePath = graph.filePath!;
    }
    if (graph.sourceFileName != null && graph.sourceFileName!.isNotEmpty) {
      builder.sourceFileName = graph.sourceFileName!;
      builder.sourceId = graph.sourceId;
    }
    for (final point in graph.points) {
      builder.pointList.add(PointF(x: point.x, y: point.y));
    }
    for (final child in graph.children) {
      builder.childGraph.add(_graph(child));
    }
    return builder;
  }
}

class MdbSnapshotPaint {
  const MdbSnapshotPaint({
    required this.width,
    required this.color,
    this.style = 1,
    this.textSize = 0,
    this.spacing = 0,
    this.itemLength = 0,
  });

  final double width;
  final int color;
  final int style;
  final double textSize;
  final double spacing;
  final double itemLength;
}

class MdbSnapshotMatrix {
  const MdbSnapshotMatrix({
    this.scaleX = 1,
    this.skewX = 0,
    this.transX = 0,
    this.skewY = 0,
    this.scaleY = 1,
    this.transY = 0,
  });

  final double scaleX;
  final double skewX;
  final double transX;
  final double skewY;
  final double scaleY;
  final double transY;
}

class MdbSnapshotGraph {
  MdbSnapshotGraph({
    required this.graphEnum,
    required this.rect,
    this.paint,
    this.content,
    this.filePath,
    this.sourceFileName,
    this.sourceId = 0,
    this.children = const <MdbSnapshotGraph>[],
    this.points = const <({double x, double y})>[],
    this.id,
    this.matrix = const MdbSnapshotMatrix(),
  });

  final int graphEnum;
  final ({double left, double top, double right, double bottom}) rect;
  final MdbSnapshotPaint? paint;
  final String? content;
  final String? filePath;
  final String? sourceFileName;
  final int sourceId;
  final List<MdbSnapshotGraph> children;
  final List<({double x, double y})> points;
  final String? id;
  final MdbSnapshotMatrix matrix;
}

class MdbSnapshotHeader {
  const MdbSnapshotHeader({
    this.version = 6,
    required this.width,
    required this.height,
    this.createDate = 0,
    this.updateDate = 0,
    this.duration = 0,
    this.convertUrl = '',
    this.defaultBackgroundColor = 0,
    this.lastBackgroundColor = 0,
    this.lineConfig,
  });

  final int version;
  final int width;
  final int height;
  final int createDate;
  final int updateDate;
  final int duration;
  final String convertUrl;
  final int defaultBackgroundColor;
  final int lastBackgroundColor;
  final MdbLineConfig? lineConfig;
}

class MdbLineConfig {
  const MdbLineConfig({
    required this.color,
    required this.space,
    required this.type,
    required this.width,
  });

  final int color;
  final double space;
  final int type;
  final double width;
}

class MdbSourceRecord {
  const MdbSourceRecord({required this.fileName, required this.validate});

  final String fileName;
  final String validate;
}

class MdbRouterRecord {
  const MdbRouterRecord({
    this.touch = const <MdbSourceRecord>[],
    this.text = const <MdbSourceRecord>[],
    this.geometry = const <MdbSourceRecord>[],
    this.file = const <MdbSourceRecord>[],
    this.matrix = const <MdbSourceRecord>[],
    this.audio = const <MdbSourceRecord>[],
    this.command = const <MdbSourceRecord>[],
  });

  final List<MdbSourceRecord> touch;
  final List<MdbSourceRecord> text;
  final List<MdbSourceRecord> geometry;
  final List<MdbSourceRecord> file;
  final List<MdbSourceRecord> matrix;
  final List<MdbSourceRecord> audio;
  final List<MdbSourceRecord> command;
}

class MdbPageInfo {
  const MdbPageInfo({required this.name, required this.pageIndex});

  final String name;
  final int pageIndex;
}
