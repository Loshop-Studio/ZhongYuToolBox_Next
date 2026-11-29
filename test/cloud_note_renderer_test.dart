import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_renderer.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_page_metadata.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_snapshot.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_source.dart';

void main() {
  test(
    'renders static stroke vectors from primary event coordinates',
    () async {
      final graph = _graph(
        graphEnum: 3,
        sourceFileName: 'touch.bin',
        sourceId: 4,
      );
      var requested = false;
      final pixels = await _render(
        graph,
        sourceResolver: (fileName, sourceId) {
          requested = fileName == 'touch.bin' && sourceId == 4;
          return const CloudNoteTouchSource([
            CloudNoteTouchInfo(
              events: [
                CloudNoteTouchEvent(
                  x: 12,
                  y: 50,
                  pointerCoords: [CloudNotePointerCoords(x: 12, y: 12)],
                ),
                CloudNoteTouchEvent(
                  x: 88,
                  y: 50,
                  pointerCoords: [CloudNotePointerCoords(x: 88, y: 12)],
                ),
              ],
              paint: CloudNotePaint(color: 0xffff0000, width: 8),
            ),
          ]);
        },
      );

      expect(requested, isTrue);
      expect(
        _countPixels(pixels, (r, g, b, a) => r > 200 && g < 40 && a > 200),
        greaterThan(20),
      );
      expect(
        _countPixelsInRows(
          pixels,
          firstRow: 0,
          lastRow: 20,
          matches: (r, g, b, a) => r > 200 && g < 40 && a > 200,
        ),
        0,
      );
    },
  );

  test(
    'renders MDB-backed text and polygon geometry as vector content',
    () async {
      final text = _graph(
        graphEnum: 5,
        sourceFileName: 'text.bin',
        sourceId: 2,
        rect: const CloudNoteRect(left: 8, top: 8, right: 92, bottom: 42),
      );
      final geometry = _graph(
        graphEnum: 6,
        sourceFileName: 'geometry.bin',
        sourceId: 3,
        rect: const CloudNoteRect(left: 10, top: 48, right: 90, bottom: 92),
      );
      final root = CloudNoteGraph(
        graphEnum: 1,
        outRect: const CloudNoteRect(left: 0, top: 0, right: 100, bottom: 100),
        childGraph: [text, geometry],
      );

      final pixels = await _render(
        root,
        sourceResolver: (fileName, sourceId) {
          if (fileName == 'text.bin' && sourceId == 2) {
            return const CloudNoteTextSource([
              CloudNoteTextInfo(
                content: 'Vector',
                paint: CloudNotePaint(color: 0xff0000ff, textSize: 20),
              ),
            ]);
          }
          if (fileName == 'geometry.bin' && sourceId == 3) {
            return const CloudNoteGeometrySource([
              CloudNoteGeometryInfo(
                geometryType: 1,
                points: [
                  CloudNotePoint(x: 12, y: 52),
                  CloudNotePoint(x: 88, y: 52),
                  CloudNotePoint(x: 50, y: 90),
                ],
                paint: CloudNotePaint(color: 0xff00aa00),
              ),
            ]);
          }
          return null;
        },
      );

      expect(
        _countPixels(pixels, (r, g, b, a) => b > 150 && a > 150),
        greaterThan(10),
      );
      expect(
        _countPixels(pixels, (r, g, b, a) => g > 100 && r < 20 && a > 200),
        greaterThan(500),
      );
    },
  );

  test(
    'missing source skips only its vector node without replacing page',
    () async {
      final root = CloudNoteGraph(
        graphEnum: 1,
        outRect: const CloudNoteRect(left: 0, top: 0, right: 100, bottom: 100),
        childGraph: [
          _graph(
            graphEnum: 3,
            sourceFileName: 'missing_touch.bin',
            sourceId: 0,
          ),
          _graph(
            graphEnum: 3,
            sourceFileName: 'available_touch.bin',
            sourceId: 1,
          ),
        ],
      );
      final pixels = await _render(
        root,
        sourceResolver: (fileName, sourceId) =>
            fileName == 'available_touch.bin' && sourceId == 1
            ? const CloudNoteTouchSource([
                CloudNoteTouchInfo(
                  events: [
                    CloudNoteTouchEvent(x: 10, y: 50),
                    CloudNoteTouchEvent(x: 90, y: 50),
                  ],
                  paint: CloudNotePaint(color: 0xff111111, width: 8),
                ),
              ])
            : null,
      );

      expect(
        _countPixels(
          pixels,
          (r, g, b, a) => r < 40 && g < 40 && b < 40 && a > 200,
        ),
        greaterThan(20),
      );
    },
  );

  test('renders a single-point touch as a vector dot', () async {
    final pixels = await _render(
      _graph(graphEnum: 3, sourceFileName: 'tap_touch.bin', sourceId: 0),
      sourceResolver: (fileName, sourceId) =>
          fileName == 'tap_touch.bin' && sourceId == 0
          ? const CloudNoteTouchSource([
              CloudNoteTouchInfo(
                events: [CloudNoteTouchEvent(x: 50, y: 50)],
                paint: CloudNotePaint(color: 0xff000000, width: 10),
              ),
            ])
          : null,
    );

    expect(
      _countPixels(
        pixels,
        (r, g, b, a) => r < 20 && g < 20 && b < 20 && a > 200,
      ),
      greaterThan(20),
    );
  });

  test('vector preview requires every external source', () {
    final graph = CloudNoteGraph(
      graphEnum: 1,
      childGraph: [
        _graph(graphEnum: 3, sourceFileName: 'touch.bin', sourceId: 4),
      ],
    );

    expect(canRenderCloudNoteVector(graph, null), isFalse);
    expect(
      canRenderCloudNoteVector(
        graph,
        (fileName, sourceId) => fileName == 'touch.bin' && sourceId == 4
            ? const CloudNoteTouchSource([CloudNoteTouchInfo()])
            : null,
      ),
      isTrue,
    );
  });

  test('self-contained snapshots stay vector without an MDB', () {
    final graph = CloudNoteGraph(
      graphEnum: 1,
      childGraph: [
        CloudNoteGraph(
          graphEnum: 3,
          pointList: const [
            CloudNotePoint(x: 1, y: 1),
            CloudNotePoint(x: 2, y: 2),
          ],
        ),
      ],
    );

    expect(canRenderCloudNoteVector(graph, null), isTrue);
  });

  test('quantizes channels like the native RGB565 surface', () {
    expect(rgb565Channel(246, 31), 247);
    expect(rgb565Channel(240, 63), 239);
    expect(rgb565Channel(233, 31), 230);
    expect(rgb565Channel(176, 31), 173);
    expect(rgb565Channel(174, 63), 174);
    expect(rgb565Channel(255, 31), 255);
    expect(rgb565Channel(0, 63), 0);
  });

  test('exported page reproduces RGB565 background colors', () async {
    final image = await _rasterize(
      metadata: _metadata(
        backgroundColor: 0xfff6f0e9,
        lineConfig: const CloudNoteBackgroundLineConfig(
          color: 0,
          space: 0,
          type: 0,
          width: 0,
        ),
      ),
      size: 8,
    );
    final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();

    expect(pixels!.getUint8(0), 247);
    expect(pixels.getUint8(1), 239);
    expect(pixels.getUint8(2), 230);
  });

  test('background grid keeps the native three pixel stroke width', () async {
    final image = await _rasterize(
      metadata: _metadata(
        backgroundColor: 0xffffffff,
        lineConfig: const CloudNoteBackgroundLineConfig(
          color: 0xff000000,
          space: 16,
          type: 1,
          width: 0,
        ),
      ),
      size: 32,
      emulateRgb565: false,
    );
    final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();

    int redAt(int x, int y) => pixels!.getUint8((y * 32 + x) * 4);

    // A hairline between two pixels would leave both at half coverage. The
    // native paint defaults to a 3px stroke, so the grid line fully covers the
    // pixel column at the spacing position.
    expect(redAt(15, 8), lessThan(40));
    expect(redAt(16, 8), lessThan(40));
    expect(redAt(20, 8), 255);
  });
}

CloudNotePageMetadata _metadata({
  required int backgroundColor,
  required CloudNoteBackgroundLineConfig lineConfig,
}) => CloudNotePageMetadata(
  pageId: 'page',
  width: 32,
  height: 32,
  version: 1,
  defaultBackgroundColor: backgroundColor,
  lastBackgroundColor: backgroundColor,
  lastBackgroundLineConfig: lineConfig,
);

Future<ui.Image> _rasterize({
  required CloudNotePageMetadata metadata,
  required int size,
  bool emulateRgb565 = true,
}) {
  final graph = CloudNoteGraph(
    graphEnum: 0,
    outRect: CloudNoteRect(
      left: 0,
      top: 0,
      right: size.toDouble(),
      bottom: size.toDouble(),
    ),
  );
  return CloudNoteSnapshotRasterizer(
    snapshot: CloudNoteSnapshot(graphSnapshot: graph),
    metadata: metadata,
    emulateRgb565: emulateRgb565,
  ).render(size: ui.Size(size.toDouble(), size.toDouble()));
}

CloudNoteGraph _graph({
  required int graphEnum,
  required String sourceFileName,
  required int sourceId,
  CloudNoteRect rect = const CloudNoteRect(
    left: 0,
    top: 0,
    right: 100,
    bottom: 100,
  ),
}) => CloudNoteGraph(
  graphEnum: graphEnum,
  outRect: rect,
  sourceFileNameBytes: Uint8List.fromList(utf8.encode(sourceFileName)),
  sourceId: sourceId,
);

Future<Uint8List> _render(
  CloudNoteGraph graph, {
  required CloudNoteSourceResolver sourceResolver,
}) async {
  final recorder = ui.PictureRecorder();
  final painter = CloudNoteSnapshotPainter(
    snapshot: CloudNoteSnapshot(graphSnapshot: graph),
    sourceResolver: sourceResolver,
  );
  painter.paint(ui.Canvas(recorder), const ui.Size(100, 100));
  final image = await recorder.endRecording().toImage(100, 100);
  try {
    return (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

int _countPixels(
  Uint8List pixels,
  bool Function(int r, int g, int b, int a) matches,
) {
  var count = 0;
  for (var offset = 0; offset < pixels.length; offset += 4) {
    if (matches(
      pixels[offset],
      pixels[offset + 1],
      pixels[offset + 2],
      pixels[offset + 3],
    )) {
      count++;
    }
  }
  return count;
}

int _countPixelsInRows(
  Uint8List pixels, {
  required int firstRow,
  required int lastRow,
  required bool Function(int r, int g, int b, int a) matches,
}) {
  var count = 0;
  for (var y = firstRow; y < lastRow; y++) {
    for (var x = 0; x < 100; x++) {
      final offset = (y * 100 + x) * 4;
      if (matches(
        pixels[offset],
        pixels[offset + 1],
        pixels[offset + 2],
        pixels[offset + 3],
      )) {
        count++;
      }
    }
  }
  return count;
}
