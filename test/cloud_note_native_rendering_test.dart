import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_page_metadata.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_renderer.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_snapshot.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_source.dart';

const _infiniteRect = CloudNoteRect(
  left: -3.4028234663852886e38,
  top: -3.4028234663852886e38,
  right: 3.4028234663852886e38,
  bottom: 3.4028234663852886e38,
);

void main() {
  test(
    'cacheable group keeps the fractional trailing edge after truncate plus one',
    () async {
      final graph = _root([
        CloudNoteGraph(
          graphEnum: 1,
          outRect: const CloudNoteRect(
            left: 10.25,
            top: 10.25,
            right: 20.45,
            bottom: 20.45,
          ),
          backgroundColor: 0xffff0000,
        ),
      ]);

      final direct = await _render(graph);
      final cached = await _rasterize(graph);
      final wrappedCached = await _rasterize(
        _root([
          CloudNoteGraph(graphEnum: 1, childGraph: [graph.childGraph.single]),
        ]),
      );

      expect(cached, isNot(equals(direct)));
      expect(wrappedCached, cached);
      expect(_rgb(cached, 20, 15)[1], lessThan(255));
      expect(_rgb(cached, 21, 15), [255, 255, 255]);
    },
  );

  test('nested cacheable children retain their graph order', () async {
    final pixels = await _rasterize(
      _root([
        CloudNoteGraph(
          graphEnum: 1,
          outRect: const CloudNoteRect(
            left: 10,
            top: 10,
            right: 90,
            bottom: 90,
          ),
          childGraph: [
            CloudNoteGraph(
              graphEnum: 1,
              outRect: const CloudNoteRect(
                left: 20,
                top: 20,
                right: 70,
                bottom: 70,
              ),
              backgroundColor: 0xff0000ff,
            ),
            CloudNoteGraph(
              graphEnum: 1,
              outRect: const CloudNoteRect(
                left: 40,
                top: 40,
                right: 80,
                bottom: 80,
              ),
              backgroundColor: 0xffff0000,
            ),
          ],
        ),
      ]),
    );

    expect(_rgb(pixels, 30, 30), [0, 0, 255]);
    expect(_rgb(pixels, 50, 50), [255, 0, 0]);
  });

  test('an infinite container does not shrink visible ink', () async {
    final pixels = await _render(
      _root([
        CloudNoteGraph(
          graphEnum: 4,
          outRect: const CloudNoteRect(right: 100, bottom: 100),
          pointList: const [
            CloudNotePoint(x: 10, y: 50),
            CloudNotePoint(x: 90, y: 50),
          ],
          paint: const CloudNotePaint(color: 0xffff0000, width: 4),
        ),
      ]),
      automaticPageSize: true,
    );

    expect(_rgb(pixels, 50, 50), [255, 0, 0]);
    expect(_coloredPixelCount(pixels), greaterThan(100));
  });

  test(
    'child transforms are absolute and screenshot ignores the camera',
    () async {
      final child = CloudNoteGraph(
        graphEnum: 4,
        outRect: const CloudNoteRect(left: 10, top: 20, right: 30, bottom: 20),
        matrix: _matrix(tx: 10),
        pointList: const [
          CloudNotePoint(x: 10, y: 20),
          CloudNotePoint(x: 30, y: 20),
        ],
        paint: const CloudNotePaint(color: 0xff000000, width: 4),
      );
      final pixels = await _render(
        _root([
          CloudNoteGraph(
            graphEnum: 1,
            matrix: _matrix(tx: 40),
            childGraph: [child],
          ),
        ]),
        camera: _matrix(sx: 3, sy: 3, tx: -70, ty: -70),
      );

      expect(_rgb(pixels, 25, 20), [0, 0, 0]);
      expect(_rgb(pixels, 65, 20), [255, 255, 255]);
      expect(_rgb(pixels, 5, 5), [255, 255, 255]);
    },
  );

  test('edited snapshot paint overrides original source paint', () async {
    final graph = CloudNoteGraph(
      graphEnum: 4,
      outRect: const CloudNoteRect(left: 10, top: 50, right: 90, bottom: 50),
      sourceFileNameBytes: Uint8List.fromList(utf8.encode('touch.bin')),
      sourceId: 2,
      paint: const CloudNotePaint(color: 0xffff0000, width: 4),
    );
    final pixels = await _render(
      _root([graph]),
      sourceResolver: (file, id) {
        expect((file, id), ('touch.bin', 2));
        return const CloudNoteTouchSource([
          CloudNoteTouchInfo(
            events: [
              CloudNoteTouchEvent(x: 10, y: 50),
              CloudNoteTouchEvent(x: 90, y: 50),
            ],
            paint: CloudNotePaint(color: 0xff0000ff, width: 14),
          ),
        ]);
      },
    );

    expect(_rgb(pixels, 40, 50), [255, 0, 0]);
    expect(_rgb(pixels, 40, 55), [255, 255, 255]);
  });

  test('scaling a stroke preserves its pen width and dash lengths', () async {
    final pixels = await _render(
      _root([
        CloudNoteGraph(
          graphEnum: 4,
          outRect: const CloudNoteRect(left: 5, top: 15, right: 45, bottom: 15),
          matrix: _matrix(sx: 2, sy: 3),
          pointList: const [
            CloudNotePoint(x: 5, y: 15),
            CloudNotePoint(x: 45, y: 15),
          ],
          paint: const CloudNotePaint(
            color: 0xffff0000,
            width: 2,
            itemLength: 8,
            spacing: 12,
          ),
        ),
      ]),
    );

    expect(_rgb(pixels, 14, 45), [255, 0, 0]);
    expect(_rgb(pixels, 24, 45), [255, 255, 255]);
    expect(_rgb(pixels, 34, 45), [255, 0, 0]);
    expect(_rgb(pixels, 44, 45), [255, 255, 255]);
    expect(_rgb(pixels, 14, 47), [255, 255, 255]);
  });

  test(
    'scaled polygon outlines keep native pen width and dash pattern',
    () async {
      final pixels = await _render(
        _root([
          CloudNoteGraph(
            graphEnum: 6,
            outRect: const CloudNoteRect(
              left: 10,
              top: 10,
              right: 30,
              bottom: 30,
            ),
            matrix: _matrix(sx: 2, sy: 2),
            pointList: const [
              CloudNotePoint(x: 10, y: 10),
              CloudNotePoint(x: 30, y: 10),
              CloudNotePoint(x: 30, y: 30),
              CloudNotePoint(x: 10, y: 30),
            ],
            paint: const CloudNotePaint(
              color: 0xff0000ff,
              width: 2,
              style: 1,
              itemLength: 8,
              spacing: 12,
            ),
          ),
        ]),
      );

      expect(_rgb(pixels, 24, 20), [0, 0, 255]);
      expect(_rgb(pixels, 34, 20), [255, 255, 255]);
      expect(_rgb(pixels, 44, 20), [0, 0, 255]);
      expect(_rgb(pixels, 24, 23), [255, 255, 255]);
    },
  );

  test(
    'header background and grid settings render without graph content',
    () async {
      final grid = await _render(_root([]), metadata: _metadata(lineType: 1));
      final horizontal = await _render(
        _root([]),
        metadata: _metadata(lineType: 0),
      );

      expect(_rgb(grid, 10, 10), [238, 238, 221]);
      expect(_rgb(grid, 20, 10), [0, 0, 0]);
      expect(_rgb(grid, 10, 20), [0, 0, 0]);
      expect(_rgb(horizontal, 20, 10), [238, 238, 221]);
      expect(_rgb(horizontal, 10, 20), [0, 0, 0]);
    },
  );

  test('thumbnail height follows content within the configured page range', () {
    ui.Size sizeAt(double? bottom) => CloudNoteSnapshotPainter(
      snapshot: CloudNoteSnapshot(
        graphSnapshot: _root([
          if (bottom != null)
            CloudNoteGraph(
              graphEnum: 4,
              outRect: CloudNoteRect(
                left: 10,
                top: 10,
                right: 50,
                bottom: bottom,
              ),
              paint: const CloudNotePaint(color: 0xff000000, width: 4),
            ),
        ]),
      ),
      metadata: _metadata(),
    ).intrinsicSize;

    expect(sizeAt(null), const ui.Size(100, 100));
    expect(sizeAt(50), const ui.Size(100, 100));
    expect(sizeAt(150.75), const ui.Size(100, 154));
    expect(sizeAt(350), const ui.Size(100, 200));
  });
}

CloudNoteGraph _root(List<CloudNoteGraph> children) =>
    CloudNoteGraph(graphEnum: 0, outRect: _infiniteRect, childGraph: children);

CloudNoteMatrix _matrix({
  double sx = 1,
  double sy = 1,
  double tx = 0,
  double ty = 0,
}) =>
    CloudNoteMatrix(scaleX: sx, scaleY: sy, transX: tx, transY: ty, perSp2: 1);

CloudNotePageMetadata _metadata({int? lineType}) => CloudNotePageMetadata(
  pageId: 'page',
  width: 100,
  height: 100,
  version: 6,
  defaultBackgroundColor: 0xffffffff,
  lastBackgroundColor: 0xffeeeedd,
  lastBackgroundLineConfig: lineType == null
      ? null
      : CloudNoteBackgroundLineConfig(
          color: 0xff000000,
          space: 20,
          type: lineType,
          width: 2,
        ),
  moveConfig: const CloudNoteMoveConfig(
    isEnable: true,
    verticalTranslate: true,
    horizontalTranslate: false,
    scale: true,
    rotate: false,
    maxHeightTimes: 2,
    maxWidthTimes: 1,
  ),
);

Future<Uint8List> _render(
  CloudNoteGraph graph, {
  bool automaticPageSize = false,
  CloudNoteMatrix? camera,
  CloudNoteSourceResolver? sourceResolver,
  CloudNotePageMetadata? metadata,
}) async {
  final recorder = ui.PictureRecorder();
  final picture = CloudNoteSnapshotPainter(
    snapshot: CloudNoteSnapshot(graphSnapshot: graph, cameraMatrix: camera),
    pageSize: automaticPageSize || metadata != null
        ? null
        : const ui.Size(100, 100),
    sourceResolver: sourceResolver,
    metadata: metadata,
  );
  picture.paint(ui.Canvas(recorder), const ui.Size(100, 100));
  final recording = recorder.endRecording();
  final image = await recording.toImage(100, 100);
  try {
    return (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!.buffer.asUint8List();
  } finally {
    image.dispose();
    recording.dispose();
  }
}

Future<Uint8List> _rasterize(CloudNoteGraph graph) async {
  final image = await CloudNoteSnapshotRasterizer(
    snapshot: CloudNoteSnapshot(graphSnapshot: graph),
  ).render(size: const ui.Size(100, 100));
  try {
    return (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

List<int> _rgb(Uint8List pixels, int x, int y) {
  final offset = (y * 100 + x) * 4;
  return [pixels[offset], pixels[offset + 1], pixels[offset + 2]];
}

int _coloredPixelCount(Uint8List pixels) {
  var count = 0;
  for (var offset = 0; offset < pixels.length; offset += 4) {
    if (pixels[offset + 3] > 200 &&
        pixels[offset] > 200 &&
        pixels[offset + 1] < 40) {
      count++;
    }
  }
  return count;
}
