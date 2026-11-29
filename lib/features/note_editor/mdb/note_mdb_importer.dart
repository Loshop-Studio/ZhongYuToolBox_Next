import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../resources/cloud_note_local_document.dart';
import '../../resources/cloud_note_page_metadata.dart';
import '../../resources/cloud_note_renderer.dart';
import '../../resources/cloud_note_snapshot.dart';
import '../../resources/cloud_note_source.dart';
import '../note_editor_models.dart';

/// Loads an existing native cloud-note directory into editable pages.
///
/// The mdb layout stores vector graphics in `page_mdb/data.mdb` and the graph
/// tree in `snapshot.bin`; this class resolves both through the same reader
/// used by the local preview, then maps leaf graphs back to [NoteElement]s.
class NoteMdbImporter {
  NoteMdbImporter._();

  static Future<List<EditorPage>> load(String notePath) async {
    final document = await CloudNoteLocalDocument.open(notePath);
    final pages = <EditorPage>[];
    for (final page in document.pages) {
      final content = await loadCloudNoteLocalPageContent(page);
      final root = content.snapshot?.graphSnapshot;
      if (root == null) continue;
      final elements = <NoteElement>[];
      for (final child in root.childGraph) {
        await _appendGraph(
          child,
          content: content,
          page: page,
          elements: elements,
        );
      }
      final metadata = content.metadata;
      pages.add(
        EditorPage(
          id: page.pageId,
          width: metadata?.width ?? 2200,
          height: metadata?.height ?? 1389,
          background: _background(metadata),
          elements: elements,
        ),
      );
    }
    if (pages.isEmpty) {
      throw const FormatException('笔记中没有可编辑的矢量页面');
    }
    return pages;
  }

  static Future<void> _appendGraph(
    CloudNoteGraph graph, {
    required CloudNoteLocalPageContent content,
    required CloudNoteLocalPage page,
    required List<NoteElement> elements,
  }) async {
    if (graph.childGraph.isNotEmpty) {
      for (final child in graph.childGraph) {
        await _appendGraph(
          child,
          content: content,
          page: page,
          elements: elements,
        );
      }
      return;
    }
    final source = _sourceOf(content, graph);
    switch (graph.graphEnum) {
      case 2:
        final image = await _imageElement(graph, source, page);
        if (image != null) elements.add(image);
      case 3:
      case 4:
        final stroke = _strokeElement(graph, source);
        if (stroke != null) elements.add(stroke);
      case 5:
        final text = _textElement(graph, source);
        if (text != null) elements.add(text);
      case 6:
        final shape = _geometryElement(graph, source);
        if (shape != null) elements.add(shape);
    }
  }

  static CloudNoteSource? _sourceOf(
    CloudNoteLocalPageContent content,
    CloudNoteGraph graph,
  ) {
    final name = graph.sourceFileName;
    if (name == null || name.isEmpty) return null;
    return content.sourceResolver?.call(name, graph.sourceId);
  }

  static NoteElement? _strokeElement(
    CloudNoteGraph graph,
    CloudNoteSource? source,
  ) {
    final paint = graph.paint;
    final points = <Offset>[];
    CloudNotePaint? sourcePaint;
    if (source is CloudNoteTouchSource &&
        graph.sourceId >= 0 &&
        graph.sourceId < source.touchInfo.length) {
      final info = source.touchInfo[graph.sourceId];
      sourcePaint = info.paint;
      for (final event in info.events) {
        points.add(_mapPoint(graph, Offset(event.x, event.y)));
      }
    }
    if (points.isEmpty) {
      for (final point in graph.pointList) {
        points.add(_mapPoint(graph, Offset(point.x, point.y)));
      }
    }
    if (points.isEmpty) return null;
    final effectivePaint = sourcePaint ?? paint;
    final color = effectivePaint == null
        ? const Color(0xFF000000)
        : Color(effectivePaint.colorArgb);
    final width = effectivePaint?.width ?? 8;
    return NoteElement.stroke(
      points: points,
      width: width > 0 ? width : 8,
      color: color,
      straight: graph.graphEnum == 4,
      dashed:
          (effectivePaint?.spacing ?? 0) > 0 ||
          (effectivePaint?.itemLength ?? 0) > 0,
      highlighter: color.a < 0.99,
    );
  }

  static NoteElement? _textElement(
    CloudNoteGraph graph,
    CloudNoteSource? source,
  ) {
    var text = graph.content ?? '';
    CloudNotePaint? paint = graph.paint;
    if (source is CloudNoteTextSource &&
        graph.sourceId >= 0 &&
        graph.sourceId < source.textInfo.length) {
      final info = source.textInfo[graph.sourceId];
      if (info.content.isNotEmpty) text = info.content;
      paint = info.paint ?? paint;
    }
    if (text.isEmpty) return null;
    final fontSize = (paint?.textSize ?? 0) > 0 ? paint!.textSize : 40.0;
    final color = Color(paint?.colorArgb ?? 0xFF000000);
    final rect = _rawRect(graph, fallbackHeight: fontSize * 1.5);
    return NoteElement.text(
      rect: rect,
      text: text,
      fontSize: fontSize,
      color: color,
    )..rotation = _rotationOf(graph);
  }

  static NoteElement? _geometryElement(
    CloudNoteGraph graph,
    CloudNoteSource? source,
  ) {
    var points = <Offset>[];
    var geometryType = 0;
    CloudNotePaint? paint = graph.paint;
    if (source is CloudNoteGeometrySource &&
        graph.sourceId >= 0 &&
        graph.sourceId < source.geometryInfo.length) {
      final info = source.geometryInfo[graph.sourceId];
      geometryType = info.geometryType;
      paint = info.paint ?? paint;
      for (final point in info.points) {
        points.add(Offset(point.x, point.y));
      }
    }
    final rect = graph.outRect == null
        ? _boundsOf(points)
        : _rawRect(graph, fallbackHeight: 1);
    if (rect == null || rect.width <= 0 || rect.height <= 0) return null;
    final shape = geometryType == 0
        ? ShapeKind.oval
        : points.length == 3
        ? ShapeKind.triangle
        : ShapeKind.rectangle;
    return NoteElement.shape(
      shape: shape,
      rect: rect,
      width: (paint?.width ?? 3) > 0 ? paint!.width : 3,
      color: Color(paint?.colorArgb ?? 0xFF000000),
    )..rotation = _rotationOf(graph);
  }

  static Future<NoteElement?> _imageElement(
    CloudNoteGraph graph,
    CloudNoteSource? source,
    CloudNoteLocalPage page,
  ) async {
    var name = graph.filePath ?? '';
    var width = graph.outRect == null
        ? 0.0
        : _rawRect(graph, fallbackHeight: 1).width;
    var height = graph.outRect == null
        ? 0.0
        : _rawRect(graph, fallbackHeight: 1).height;
    if (source is CloudNoteFileSource &&
        graph.sourceId >= 0 &&
        graph.sourceId < source.fileInfo.length) {
      final info = source.fileInfo[graph.sourceId];
      if (name.isEmpty) name = info.name;
      if (width <= 0) width = info.width.toDouble();
      if (height <= 0) height = info.height.toDouble();
    }
    if (name.isEmpty) return null;
    final file = File(
      '${page.versionDirectory.path}${Platform.pathSeparator}res'
      '${Platform.pathSeparator}image${Platform.pathSeparator}$name',
    );
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      final image = frame.image;
      if (width <= 0) width = image.width.toDouble();
      if (height <= 0) height = image.height.toDouble();
      final rect = graph.outRect == null
          ? Rect.fromLTWH(0, 0, width, height)
          : _rawRect(graph, fallbackHeight: 1);
      return NoteElement.image(rect: rect, bytes: bytes, image: image)
        ..rotation = _rotationOf(graph);
    } catch (_) {
      return null;
    }
  }

  static BackgroundStyle _background(CloudNotePageMetadata? metadata) {
    if (metadata == null) return BackgroundStyle.interweave;
    final color = Color(metadata.lastBackgroundColorArgb);
    final line = metadata.lastBackgroundLineConfig;
    final hasGrid = line != null && line.space > 0;
    return BackgroundStyle(
      name: '本地笔记',
      color: color,
      gridColor: hasGrid
          ? Color(line.colorArgb == 0 ? 0xFFB0AEAE : line.colorArgb)
          : null,
      gridSpace: hasGrid ? line.space : 0,
      gridBothDirections: hasGrid && line.type == 1,
    );
  }

  static Offset _mapPoint(CloudNoteGraph graph, Offset point) {
    final matrix = graph.matrix;
    if (matrix == null || (matrix.scaleX == 0 && matrix.scaleY == 0)) {
      return point;
    }
    return Offset(
      matrix.scaleX * point.dx + matrix.skewX * point.dy + matrix.transX,
      matrix.skewY * point.dx + matrix.scaleY * point.dy + matrix.transY,
    );
  }

  static Rect _rawRect(CloudNoteGraph graph, {required double fallbackHeight}) {
    final outRect = graph.outRect;
    if (outRect != null) {
      return Rect.fromLTRB(
        outRect.left,
        outRect.top,
        outRect.right,
        outRect.bottom,
      );
    }
    final width = (graph.content?.length ?? 4) * fallbackHeight * 0.55;
    return Rect.fromLTWH(0, 0, width.clamp(120, 1200), fallbackHeight);
  }

  static double _rotationOf(CloudNoteGraph graph) {
    final matrix = graph.matrix;
    if (matrix == null ||
        (matrix.scaleX == 0 && matrix.scaleY == 0) ||
        (matrix.scaleX == 1 &&
            matrix.skewY == 0 &&
            matrix.scaleY == 1 &&
            matrix.skewX == 0)) {
      return 0;
    }
    return math.atan2(matrix.skewY, matrix.scaleX);
  }

  static Rect? _boundsOf(List<Offset> points) {
    if (points.isEmpty) return null;
    var left = points.first.dx;
    var top = points.first.dy;
    var right = left;
    var bottom = top;
    for (final point in points.skip(1)) {
      left = point.dx < left ? point.dx : left;
      top = point.dy < top ? point.dy : top;
      right = point.dx > right ? point.dx : right;
      bottom = point.dy > bottom ? point.dy : bottom;
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }
}
