import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:vector_math/vector_math_64.dart' show Matrix4;

import 'cloud_note_local_document.dart';
import 'cloud_note_page_metadata.dart';
import 'cloud_note_renderer.dart';
import 'cloud_note_snapshot.dart';
import 'cloud_note_source.dart';
import 'cloud_note_text_font.dart';

/// One page of a vector PDF export.
///
/// Vector pages paint the same graph tree as [CloudNoteSnapshotPainter] using
/// PDF operators (paths, strokes, embedded fonts and embedded pictures), while
/// bitmap pages carry a recorded PNG for pages whose local vector sources are
/// unavailable.
class CloudNotePdfPage {
  CloudNotePdfPage.vector({
    required this.snapshot,
    required this.metadata,
    required this.sourceResolver,
    required this.pageSize,
    this.images = const <String, Uint8List>{},
  }) : bitmapBytes = null;

  CloudNotePdfPage.bitmap(Uint8List bytes)
    : snapshot = null,
      metadata = null,
      sourceResolver = null,
      pageSize = null,
      images = const <String, Uint8List>{},
      bitmapBytes = bytes;

  final CloudNoteSnapshot? snapshot;
  final CloudNotePageMetadata? metadata;
  final CloudNoteSourceResolver? sourceResolver;
  final Size? pageSize;

  /// Picture bytes keyed by the graph `filePath`/`FileSource` name.
  final Map<String, Uint8List> images;
  final Uint8List? bitmapBytes;

  bool get isVector => snapshot != null && pageSize != null;
}

/// Builds a真矢量 PDF from cloud-note pages.
///
/// Shapes (background, grid, strokes, geometry) become PDF paths, text is
/// embedded as the note typeface with per-line layout matching the on-screen
/// renderer, and page pictures stay raster images inside the PDF. Pages without
/// local vector sources fall back to their recorded screenshot.
class CloudNotePdfExporter {
  CloudNotePdfExporter._();

  static Future<Uint8List> build({
    required List<CloudNotePdfPage> pages,
    required CloudNoteTextFont textFont,
    required ByteData fontData,
    PdfPageFormat pageFormat = PdfPageFormat.a4,
    double margin = 12,
    bool compress = true,
  }) async {
    final document = PdfDocument(compress: compress);
    final context = pw.Context(document: document);
    final pdfFont = pw.Font.ttf(fontData).getFont(context);
    for (final page in pages) {
      final pdfPage = PdfPage(document, pageFormat: pageFormat);
      final graphics = pdfPage.getGraphics();
      if (page.isVector) {
        _VectorPagePainter(
          graphics: graphics,
          context: context,
          page: page,
          pdfFont: pdfFont,
          textFont: textFont,
          pageFormat: pageFormat,
          margin: margin,
        ).paint();
      } else if (page.bitmapBytes != null) {
        _paintBitmapPage(
          graphics,
          context,
          page.bitmapBytes!,
          pageFormat,
          margin,
        );
      }
    }
    return document.save();
  }

  static void _paintBitmapPage(
    PdfGraphics graphics,
    pw.Context context,
    Uint8List bytes,
    PdfPageFormat pageFormat,
    double margin,
  ) {
    graphics
      ..setFillColor(const PdfColor(1, 1, 1))
      ..drawRect(0, 0, pageFormat.width, pageFormat.height);
    try {
      final provider = pw.MemoryImage(bytes);
      final width = provider.width?.toDouble() ?? 1;
      final height = provider.height?.toDouble() ?? 1;
      final image = provider.resolve(context, PdfPoint(width, height));
      final scale = math.min(
        (pageFormat.width - margin * 2) / width,
        (pageFormat.height - margin * 2) / height,
      );
      final drawWidth = width * scale;
      final drawHeight = height * scale;
      graphics.drawImage(
        image,
        margin + (pageFormat.width - margin * 2 - drawWidth) / 2,
        margin + (pageFormat.height - margin * 2 - drawHeight) / 2,
        drawWidth,
        drawHeight,
      );
    } on Object {
      // A corrupt screenshot must not break the whole document.
    }
  }
}

/// Builds one PDF page from locally cached note data.
///
/// Returns a vector page whenever the page sources resolve (page database or
/// record files), and the recorded screenshot otherwise. Null means the page
/// has no usable local content at all.
Future<CloudNotePdfPage?> cloudNotePdfPageFromLocalPage(
  CloudNoteLocalPage page,
) async {
  final content = await loadCloudNoteLocalPageContent(page);
  final snapshot = content.snapshot;
  if (content.canRenderVector && snapshot != null) {
    final pageSize = cloudNoteIntrinsicSize(
      snapshot: snapshot,
      metadata: content.metadata,
    );
    if (pageSize.width > 0 &&
        pageSize.height > 0 &&
        pageSize.width.isFinite &&
        pageSize.height.isFinite) {
      return CloudNotePdfPage.vector(
        snapshot: snapshot,
        metadata: content.metadata,
        sourceResolver: content.sourceResolver,
        pageSize: pageSize,
        images: await _readPageImages(page, snapshot, content.sourceResolver),
      );
    }
  }
  final screenshot = content.screenshot ?? await page.readScreenshot();
  return screenshot == null ? null : CloudNotePdfPage.bitmap(screenshot);
}

/// Reads the original picture bytes of every image node in [snapshot].
Future<Map<String, Uint8List>> _readPageImages(
  CloudNoteLocalPage page,
  CloudNoteSnapshot snapshot,
  CloudNoteSourceResolver? sourceResolver,
) async {
  final paths = <String>{};
  void collect(CloudNoteGraph? graph) {
    if (graph == null) return;
    if (graph.graphEnum == 2) {
      final path = _imagePath(graph, sourceResolver);
      if (path != null && path.isNotEmpty) paths.add(path);
    }
    for (final child in graph.childGraph) {
      collect(child);
    }
  }

  collect(snapshot.graphSnapshot);
  final images = <String, Uint8List>{};
  for (final path in paths) {
    final file = page.resolveImage(path);
    if (file == null) continue;
    try {
      if (await file.exists()) images[path] = await file.readAsBytes();
    } on FileSystemException {
      // A missing picture is drawn as a placeholder by the exporter.
    }
  }
  return images;
}

String? _imagePath(
  CloudNoteGraph graph,
  CloudNoteSourceResolver? sourceResolver,
) {
  final path = graph.filePath;
  if (path != null && path.isNotEmpty) return path;
  final sourceFileName = graph.sourceFileName;
  if (sourceFileName == null || sourceFileName.isEmpty) return null;
  final source = sourceResolver?.call(sourceFileName, graph.sourceId);
  if (source is CloudNoteFileSource && source.fileInfo.isNotEmpty) {
    return source.fileInfo.first.name;
  }
  return null;
}

class _VectorPagePainter {
  _VectorPagePainter({
    required this.graphics,
    required this.context,
    required this.page,
    required this.pdfFont,
    required this.textFont,
    required this.pageFormat,
    required this.margin,
  });

  final PdfGraphics graphics;
  final pw.Context context;
  final CloudNotePdfPage page;
  final PdfFont pdfFont;
  final CloudNoteTextFont textFont;
  final PdfPageFormat pageFormat;
  final double margin;

  late final Matrix4 _base;
  Offset? _current;

  double get _pageWidth => page.pageSize!.width;
  double get _pageHeight => page.pageSize!.height;

  void paint() {
    final contentWidth = pageFormat.width - margin * 2;
    final contentHeight = pageFormat.height - margin * 2;
    final scale = math.min(
      contentWidth / _pageWidth,
      contentHeight / _pageHeight,
    );
    final originX = margin + (contentWidth - _pageWidth * scale) / 2;
    final originY = margin + (contentHeight - _pageHeight * scale) / 2;
    _base = Matrix4.identity()
      ..translateByDouble(originX, originY + _pageHeight * scale, 0, 1)
      ..scaleByDouble(scale, -scale, 1, 1);

    _paintBackground();
    final root = page.snapshot!.graphSnapshot;
    if (root != null) {
      _paintGraph(root);
    }
  }

  void _paintBackground() {
    final background = page.metadata?.lastBackgroundColorArgb ?? 0xffffffff;
    _withTransform(_base, () {
      _fillRect(0, 0, _pageWidth, _pageHeight, background);
    });
    final line = page.metadata?.lastBackgroundLineConfig;
    if (line == null ||
        line.colorArgb == 0 ||
        line.space <= 0 ||
        !line.space.isFinite) {
      return;
    }
    final width = line.width > 0 ? line.width : 3.0;
    _withTransform(_base, () {
      _beginPath();
      for (var y = 0.0; y <= _pageHeight; y += line.space) {
        _moveTo(Offset(0, y));
        _lineTo(Offset(_pageWidth, y));
      }
      if (line.type == 1) {
        for (var x = 0.0; x <= _pageWidth; x += line.space) {
          _moveTo(Offset(x, 0));
          _lineTo(Offset(x, _pageHeight));
        }
      }
      _stroke(line.colorArgb, width: width, cap: PdfLineCap.round);
    });
  }

  void _paintGraph(CloudNoteGraph graph) {
    try {
      _paintNode(graph);
      for (final child in graph.childGraph) {
        _paintGraph(child);
      }
    } on Object catch (error) {
      // One damaged node must not abort the page.
      debugPrint('[CloudNotePdfExporter] node failed: $error');
    }
  }

  void _paintNode(CloudNoteGraph graph) {
    final rect = _rect(graph.outRect);
    if (graph.backgroundColorArgb != 0 && rect != null) {
      _withTransform(_shapeMatrix(graph.matrix), () {
        _fillRect(
          rect.left,
          rect.top,
          rect.width,
          rect.height,
          graph.backgroundColorArgb,
        );
      });
    }
    switch (graph.graphEnum) {
      case 2:
        _paintImage(graph, rect);
      case 3:
      case 4:
        _paintStroke(graph, straight: graph.graphEnum == 4);
      case 5:
        _paintText(graph, rect);
      case 6:
        _paintGeometry(graph, rect);
      default:
        break;
    }
  }

  void _paintImage(CloudNoteGraph graph, Rect? rect) {
    if (rect == null || rect.width <= 0 || rect.height <= 0) return;
    final path = _imagePath(graph);
    final bytes = path == null ? null : page.images[path];
    final matrix = _shapeMatrix(graph.matrix);
    if (bytes == null) {
      _withTransform(matrix, () {
        _beginPath();
        _rectanglePath(rect);
        _stroke(0x55333333, width: 1);
      });
      return;
    }
    try {
      final provider = pw.MemoryImage(bytes);
      final imageWidth = provider.width?.toDouble() ?? 1;
      final imageHeight = provider.height?.toDouble() ?? 1;
      final drawWidth = rect.width;
      final drawHeight = rect.width * imageHeight / imageWidth;
      final image = provider.resolve(
        context,
        PdfPoint(imageWidth, imageHeight),
      );
      final imageMatrix = Matrix4.copy(matrix)
        ..translateByDouble(0, drawHeight, 0, 1)
        ..scaleByDouble(1, -1, 1, 1);
      graphics
        ..saveContext()
        ..setTransform(imageMatrix)
        ..drawImage(image, 0, 0, drawWidth, drawHeight)
        ..restoreContext();
    } on Object {
      // Skip a picture that the PDF reader cannot embed.
    }
  }

  void _paintStroke(CloudNoteGraph graph, {required bool straight}) {
    final source = _sourceFor(graph);
    final touch = source is CloudNoteTouchSource && source.touchInfo.isNotEmpty
        ? source.touchInfo.first
        : null;
    final sourcePoints = touch?.events
        .map((event) => CloudNotePoint(x: event.x, y: event.y))
        .toList(growable: false);
    final points = sourcePoints?.isNotEmpty == true
        ? sourcePoints!
        : graph.pointList;
    if (points.isEmpty) return;
    final paint = graph.paint ?? touch?.paint;
    final width = (paint?.width ?? 1) > 0 ? paint!.width : 1.0;
    final color = paint?.colorArgb ?? 0xff000000;
    final mapped = [
      for (final point in points) _mapPoint(graph.matrix, point.x, point.y),
    ];
    if (mapped.length == 1) {
      _withTransform(_base, () {
        _beginPath();
        _circlePath(mapped.first, width / 2);
        _fill(color);
      });
      return;
    }
    _withTransform(_base, () {
      _beginPath();
      _polylinePath(mapped, straight: straight || mapped.length == 2);
      _stroke(
        color,
        width: width,
        dashOn: paint?.itemLength ?? 0,
        dashOff: paint?.spacing ?? 0,
      );
    });
  }

  void _paintGeometry(CloudNoteGraph graph, Rect? rect) {
    if (rect == null) return;
    final source = _sourceFor(graph);
    final geometry =
        source is CloudNoteGeometrySource && source.geometryInfo.isNotEmpty
        ? source.geometryInfo.first
        : null;
    final points = graph.pointList.isNotEmpty
        ? graph.pointList
        : geometry?.points ?? const <CloudNotePoint>[];
    final paint = graph.paint ?? geometry?.paint;
    final width = (paint?.width ?? 0) > 0 ? paint!.width : 0.0;
    final color = paint?.colorArgb ?? 0xff000000;
    final style = graph.paint?.style ?? paint?.style ?? 0;
    final isOval = geometry != null
        ? geometry.geometryType == 0
        : points.length < 3;
    final mapped = [
      for (final point in points) _mapPoint(graph.matrix, point.x, point.y),
    ];
    _withTransform(_base, () {
      _beginPath();
      if (isOval) {
        _ellipsePath(rect, graph.matrix);
      } else if (mapped.length >= 3) {
        _moveTo(mapped.first);
        for (final point in mapped.skip(1)) {
          _lineTo(point);
        }
        graphics.closePath();
      } else {
        return;
      }
      if (style != 1) _fill(color);
      if (style == 0) return;
      _stroke(color, width: width > 0 ? width : 1);
    });
  }

  void _paintText(CloudNoteGraph graph, Rect? rect) {
    final source = _sourceFor(graph);
    final text = source is CloudNoteTextSource && source.textInfo.isNotEmpty
        ? source.textInfo.first
        : null;
    final content = graph.content?.isNotEmpty == true
        ? graph.content
        : text?.content;
    if (content == null || content.isEmpty || rect == null || rect.width <= 0) {
      return;
    }
    final paint = graph.paint ?? text?.paint;
    final textSize = paint?.textSize ?? 16;
    final fontSize = textSize > 0 ? textSize : 16.0;
    final color = paint?.colorArgb ?? 0xff000000;
    final lines = _layoutLines(content, rect.width, fontSize);
    final graphMatrix = _affine(graph.matrix);
    for (final line in lines) {
      if (line.text.isEmpty) continue;
      final matrix = Matrix4.copy(_base)
        ..multiply(graphMatrix)
        ..translateByDouble(textFont.offsetX, line.baseline, 0, 1)
        ..scaleByDouble(textFont.drawScale, -1, 1, 1);
      graphics
        ..saveContext()
        ..setTransform(matrix);
      try {
        _applyColor(color, fill: true);
        _applyAlpha(color);
        graphics.drawString(pdfFont, fontSize, line.text, 0, 0);
      } on Object {
        // Missing glyphs in the embedded font: skip just this line.
      } finally {
        graphics.restoreContext();
      }
    }
  }

  /// Line layout copied from `CloudNoteSnapshotPainter._drawText`, including
  /// the native character wrapping heuristic and baseline spacing.
  List<({String text, double baseline})> _layoutLines(
    String content,
    double width,
    double fontSize,
  ) {
    final style = TextStyle(
      inherit: false,
      fontFamily: textFont.family,
      package: textFont.package,
      fontFamilyFallback: const ['Board Document'],
      fontSize: fontSize,
      letterSpacing: 0,
    );
    final painter = TextPainter(textDirection: TextDirection.ltr, maxLines: 1);
    final lines = <({String text, double baseline})>[];
    var baseline = fontSize * 2163 / 2048;
    var lineLength = 0;
    try {
      for (final paragraph in content.split('\n')) {
        double measure(int start, int length) {
          painter.text = TextSpan(
            text: paragraph.substring(start, start + length),
            style: style,
          );
          painter.layout();
          return painter.width * textFont.measureScale;
        }

        if (paragraph.isNotEmpty && lineLength == 0) {
          final paragraphWidth = measure(0, paragraph.length);
          if (paragraphWidth > 0 && paragraphWidth.isFinite) {
            lineLength = (paragraph.length * width / paragraphWidth).ceil();
          }
        }
        for (var start = 0; start < paragraph.length;) {
          final remaining = paragraph.length - start;
          if (lineLength > remaining) lineLength = remaining;
          while (lineLength < remaining &&
              measure(start, lineLength) <= width) {
            lineLength++;
          }
          while (measure(start, lineLength) >= width && lineLength > 1) {
            lineLength--;
          }
          final end = start + lineLength;
          lines.add((
            text: paragraph.substring(start, end),
            baseline: baseline,
          ));
          baseline += fontSize * 2718 / 2048;
          start = end;
        }
      }
    } finally {
      painter.dispose();
    }
    return lines;
  }

  // ---------------------------------------------------------------- helpers

  CloudNoteSource? _sourceFor(CloudNoteGraph graph) {
    final sourceFileName = graph.sourceFileName;
    if (sourceFileName == null || sourceFileName.isEmpty) return null;
    return page.sourceResolver?.call(sourceFileName, graph.sourceId);
  }

  String? _imagePath(CloudNoteGraph graph) {
    final path = graph.filePath;
    if (path != null && path.isNotEmpty) return path;
    final source = _sourceFor(graph);
    if (source is CloudNoteFileSource && source.fileInfo.isNotEmpty) {
      return source.fileInfo.first.name;
    }
    return null;
  }

  Rect? _rect(CloudNoteRect? rect) {
    if (rect == null) return null;
    final value = Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom);
    return [
          value.left,
          value.top,
          value.right,
          value.bottom,
        ].every((v) => v.isFinite && v.abs() < 1e12)
        ? value
        : null;
  }

  Matrix4 _affine(CloudNoteMatrix? matrix) {
    if (matrix == null) return Matrix4.identity();
    return Matrix4.fromFloat64List(Float64List.fromList(matrix.values));
  }

  Matrix4 _shapeMatrix(CloudNoteMatrix? matrix) =>
      Matrix4.copy(_base)..multiply(_affine(matrix));

  Offset _mapPoint(CloudNoteMatrix? matrix, double x, double y) {
    if (matrix == null) return Offset(x, y);
    final values = matrix.values;
    final wx = values[0] * x + values[4] * y + values[12];
    final wy = values[1] * x + values[5] * y + values[13];
    // Snapshot matrices usually omit the projective row, leaving w = 0;
    // treat them as plain affine matrices like Flutter's Path.transform does.
    final ww = values[3] * x + values[7] * y + values[15];
    final w = ww == 0 || !ww.isFinite ? 1.0 : ww;
    return Offset(wx / w, wy / w);
  }

  void _withTransform(Matrix4 matrix, void Function() body) {
    graphics
      ..saveContext()
      ..setTransform(matrix);
    try {
      body();
    } finally {
      graphics.restoreContext();
    }
  }

  void _beginPath() {
    _current = null;
  }

  void _moveTo(Offset point) {
    graphics.moveTo(point.dx, point.dy);
    _current = point;
  }

  void _lineTo(Offset point) {
    graphics.lineTo(point.dx, point.dy);
    _current = point;
  }

  void _quadTo(Offset control, Offset end) {
    final start = _current ?? control;
    final c1 = start + (control - start) * (2 / 3);
    final c2 = end + (control - end) * (2 / 3);
    graphics.curveTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
    _current = end;
  }

  void _rectanglePath(Rect rect) {
    _moveTo(rect.topLeft);
    _lineTo(rect.topRight);
    _lineTo(rect.bottomRight);
    _lineTo(rect.bottomLeft);
    graphics.closePath();
  }

  void _circlePath(Offset center, double radius) {
    if (!radius.isFinite || radius <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    _ellipsePath(rect, null);
  }

  /// Adds an ellipse as four cubic Béziers, transformed by [matrix] when given.
  void _ellipsePath(Rect rect, CloudNoteMatrix? matrix) {
    Offset map(Offset point) =>
        matrix == null ? point : _mapPoint(matrix, point.dx, point.dy);
    final cx = rect.center.dx;
    final cy = rect.center.dy;
    final rx = rect.width / 2;
    final ry = rect.height / 2;
    const kappa = 0.5522847498307936;
    final points = <Offset>[
      map(Offset(cx, cy - ry)),
      map(Offset(cx + rx * kappa, cy - ry)),
      map(Offset(cx + rx, cy - ry * kappa)),
      map(Offset(cx + rx, cy)),
      map(Offset(cx + rx, cy + ry * kappa)),
      map(Offset(cx + rx * kappa, cy + ry)),
      map(Offset(cx, cy + ry)),
      map(Offset(cx - rx * kappa, cy + ry)),
      map(Offset(cx - rx, cy + ry * kappa)),
      map(Offset(cx - rx, cy)),
      map(Offset(cx - rx, cy - ry * kappa)),
      map(Offset(cx - rx * kappa, cy - ry)),
      map(Offset(cx, cy - ry)),
    ];
    _moveTo(points[0]);
    for (var index = 1; index < points.length; index += 3) {
      graphics.curveTo(
        points[index].dx,
        points[index].dy,
        points[index + 1].dx,
        points[index + 1].dy,
        points[index + 2].dx,
        points[index + 2].dy,
      );
      _current = points[index + 2];
    }
    graphics.closePath();
    _current = points[0];
  }

  void _polylinePath(List<Offset> points, {required bool straight}) {
    _moveTo(points.first);
    _lineTo(points.first);
    if (straight || points.length == 2) {
      for (final point in points.skip(1)) {
        _lineTo(point);
      }
      return;
    }
    var previous = points.first;
    for (var index = 1; index < points.length; index++) {
      final point = points[index];
      final midpoint = Offset(
        (previous.dx + point.dx) / 2,
        (previous.dy + point.dy) / 2,
      );
      _quadTo(previous, midpoint);
      previous = point;
    }
    _lineTo(previous);
  }

  void _fill(int argb) {
    _applyColor(argb, fill: true);
    _applyAlpha(argb);
    graphics.fillPath();
  }

  void _stroke(
    int argb, {
    required double width,
    double dashOn = 0,
    double dashOff = 0,
    PdfLineCap cap = PdfLineCap.round,
  }) {
    _applyColor(argb, fill: false);
    _applyAlpha(argb);
    graphics
      ..setLineCap(cap)
      ..setLineJoin(PdfLineJoin.round)
      ..setLineWidth(width);
    if (dashOn > 0 && dashOff > 0 && (dashOn + dashOff).isFinite) {
      graphics.setLineDashPattern([dashOn, dashOff]);
    }
    graphics.strokePath();
    if (dashOn > 0 && dashOff > 0) {
      graphics.setLineDashPattern();
    }
  }

  void _fillRect(
    double left,
    double top,
    double width,
    double height,
    int argb,
  ) {
    _applyColor(argb, fill: true);
    _applyAlpha(argb);
    graphics
      ..drawRect(left, top, width, height)
      ..fillPath();
  }

  void _applyColor(int argb, {required bool fill}) {
    final color = PdfColor.fromInt(_quantized(argb));
    if (fill) {
      graphics.setFillColor(color);
    } else {
      graphics.setStrokeColor(color);
    }
  }

  /// Native drawing happens on an RGB565 surface, so the PDF uses the same
  /// quantized colors as the on-screen renderer and the recorded screenshots.
  int _quantized(int argb) {
    final alpha = (argb >> 24) & 0xff;
    final red = rgb565Channel((argb >> 16) & 0xff, 31);
    final green = rgb565Channel((argb >> 8) & 0xff, 63);
    final blue = rgb565Channel(argb & 0xff, 31);
    return (alpha << 24) | (red << 16) | (green << 8) | blue;
  }

  void _applyAlpha(int argb) {
    final alpha = ((argb >> 24) & 0xff) / 255;
    if (alpha < 1) {
      graphics.setGraphicState(
        PdfGraphicState(fillOpacity: alpha, strokeOpacity: alpha),
      );
    }
  }
}
