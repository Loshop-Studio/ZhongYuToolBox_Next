import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'cloud_note_file_source_index.dart';
import 'cloud_note_local_document.dart';
import 'cloud_note_mdb_source_index.dart';
import 'cloud_note_page_metadata.dart';
import 'cloud_note_snapshot.dart';
import 'cloud_note_source.dart';
import 'cloud_note_text_font.dart';

typedef CloudNoteSourceResolver =
    CloudNoteSource? Function(String sourceFileName, int sourceId);

const cloudNoteDefaultFontFamily = 'Board Cloud Note';

/// Loads embedded pictures using the same decode sampling as ImageGraph.
/// The returned images belong to the caller and must be disposed after use.
Future<Map<String, ui.Image>> loadCloudNotePageImages({
  required CloudNoteSnapshot snapshot,
  required CloudNoteLocalPage page,
  CloudNoteSourceResolver? sourceResolver,
}) async {
  final requests = <String, ({String path, double width})>{};
  void collect(CloudNoteGraph? graph) {
    if (graph == null) return;
    if (graph.graphEnum == 2) {
      var path = graph.filePath;
      final sourceName = graph.sourceFileName;
      if ((path == null || path.isEmpty) && sourceName != null) {
        final source = sourceResolver?.call(sourceName, graph.sourceId);
        if (source is CloudNoteFileSource && source.fileInfo.isNotEmpty) {
          path = source.fileInfo.first.name;
        }
      }
      final rect = graph.outRect;
      final width = rect == null ? 0.0 : rect.right - rect.left;
      if (path != null && path.isNotEmpty) {
        requests[_cloudNoteImageKey(path, width)] = (path: path, width: width);
      }
    }
    for (final child in graph.childGraph) {
      collect(child);
    }
  }

  collect(snapshot.graphSnapshot);
  final images = <String, ui.Image>{};
  for (final entry in requests.entries) {
    final file = page.resolveImage(entry.value.path);
    if (file == null || !await file.exists()) continue;
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(
        await file.readAsBytes(),
      );
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        // ImageGraph decodes with `inSampleSize = outWidth / outRect.width()`,
        // which is any integer, not only powers of two. Reproducing that
        // sampled bitmap keeps the resampled pixels identical to the native
        // page instead of only matching its drawn size.
        final ratio = entry.value.width > 0
            ? (descriptor.width / entry.value.width).floor()
            : 1;
        final sample = ratio < 1 ? 1 : ratio;
        final codec = await descriptor.instantiateCodec(
          targetWidth: mathIntMax(1, (descriptor.width / sample).ceil()),
          targetHeight: mathIntMax(1, (descriptor.height / sample).ceil()),
        );
        try {
          images[entry.key] = (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
        buffer.dispose();
      }
    } catch (_) {
      // An optional corrupt picture must not hide the rest of the page.
    }
  }
  return images;
}

String _cloudNoteImageKey(String path, double width) => '$path@$width';

/// Page size of a note page, including the extra sheet allowed by MoveConfig.
Size cloudNoteIntrinsicSize({
  required CloudNoteSnapshot snapshot,
  CloudNotePageMetadata? metadata,
}) => CloudNoteSnapshotPainter(
  snapshot: snapshot,
  metadata: metadata,
).intrinsicSize;

/// Renders the native 中育云笔记 snapshot format without using the older
/// ZIP/blackboard renderer.
class CloudNoteSnapshotView extends StatefulWidget {
  const CloudNoteSnapshotView({
    super.key,
    required this.snapshot,
    this.page,
    this.sourceResolver,
    this.metadata,
    this.background = Colors.white,
    this.textFont,
    this.minScale = 0.2,
    this.maxScale = 8,
  });

  final CloudNoteSnapshot snapshot;
  final CloudNoteLocalPage? page;
  final CloudNoteSourceResolver? sourceResolver;
  final CloudNotePageMetadata? metadata;
  final Color background;

  /// Overrides the resolved note text font (used by render tests).
  final CloudNoteTextFont? textFont;
  final double minScale;
  final double maxScale;

  @override
  State<CloudNoteSnapshotView> createState() => _CloudNoteSnapshotViewState();
}

class _CloudNoteSnapshotViewState extends State<CloudNoteSnapshotView> {
  late Future<Map<String, ui.Image>> _images;

  @override
  void initState() {
    super.initState();
    _images = _loadImages();
  }

  @override
  void didUpdateWidget(covariant CloudNoteSnapshotView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.snapshot, widget.snapshot) ||
        oldWidget.page?.directory.path != widget.page?.directory.path ||
        oldWidget.sourceResolver != widget.sourceResolver) {
      final oldImages = _images;
      _images = _loadImages();
      _releaseImages(oldImages);
    }
  }

  void _releaseImages(
    Future<Map<String, ui.Image>> future, {
    bool afterFrame = true,
  }) {
    future.then((images) {
      void release() {
        for (final image in images.values) {
          image.dispose();
        }
      }

      if (afterFrame) {
        WidgetsBinding.instance.addPostFrameCallback((_) => release());
      } else {
        release();
      }
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _releaseImages(_images, afterFrame: false);
    super.dispose();
  }

  Future<Map<String, ui.Image>> _loadImages() async {
    final page = widget.page;
    if (page == null) return <String, ui.Image>{};
    return loadCloudNotePageImages(
      snapshot: widget.snapshot,
      page: page,
      sourceResolver: widget.sourceResolver,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, ui.Image>>(
      future: _images,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        return InteractiveViewer(
          minScale: widget.minScale,
          maxScale: widget.maxScale,
          boundaryMargin: const EdgeInsets.all(80),
          child: ColoredBox(
            color: widget.background,
            child: CustomPaint(
              painter: CloudNoteSnapshotPainter.forFont(
                widget.textFont ?? CloudNoteTextFonts.current,
                snapshot: widget.snapshot,
                images: snapshot.data ?? const <String, ui.Image>{},
                sourceResolver: widget.sourceResolver,
                metadata: widget.metadata,
                background: widget.background,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    );
  }
}

/// Everything needed to display one locally stored page.
///
/// Both container layouts are normalized here so the preview widget and the
/// render tests share exactly one resolution path.
class CloudNoteLocalPageContent {
  const CloudNoteLocalPageContent({
    this.snapshot,
    this.sourceResolver,
    this.metadata,
    this.screenshot,
  });

  final CloudNoteSnapshot? snapshot;
  final CloudNoteSourceResolver? sourceResolver;
  final CloudNotePageMetadata? metadata;
  final Uint8List? screenshot;

  CloudNoteGraph? get graph => snapshot?.graphSnapshot;

  /// Whether every source reference of the snapshot can be resolved.
  bool get canRenderVector {
    final root = graph;
    return root != null && canRenderCloudNoteVector(root, sourceResolver);
  }
}

/// Reads the snapshot, sources, page settings and screenshot of [page].
///
/// Pages written by the ObjectBox layout resolve their sources from
/// `page_mdb/data.mdb`; pages written by the record-file layout resolve the
/// referenced `*_touch.bin`/`*_file.bin`/`*_geometry.bin` files beside
/// `snapshot.bin`. Missing or damaged sources leave [sourceResolver] null so
/// the caller can fall back to the native screenshot instead of painting
/// partial vector content.
Future<CloudNoteLocalPageContent> loadCloudNoteLocalPageContent(
  CloudNoteLocalPage page,
) async {
  CloudNoteSnapshot? snapshot;
  try {
    snapshot = await page.readParsedSnapshot();
  } on FormatException {
    snapshot = null;
  } on FileSystemException {
    snapshot = null;
  }
  final sources = await _loadCloudNoteSources(page, snapshot);
  Uint8List? screenshot;
  try {
    screenshot = await page.readScreenshot();
  } on FileSystemException {
    screenshot = null;
  }
  return CloudNoteLocalPageContent(
    snapshot: snapshot,
    sourceResolver: sources.resolver,
    metadata: sources.metadata,
    screenshot: screenshot,
  );
}

Future<({CloudNoteSourceResolver? resolver, CloudNotePageMetadata? metadata})>
_loadCloudNoteSources(
  CloudNoteLocalPage page,
  CloudNoteSnapshot? snapshot,
) async {
  try {
    if (await page.databaseFile.exists()) {
      final bytes = await page.databaseFile.readAsBytes();
      return (
        resolver: CloudNoteMdbSourceIndex.read(
          bytes,
          pageId: page.pageId,
        ).lookup,
        metadata: CloudNotePageMetadata.read(bytes, pageId: page.pageId),
      );
    }
    if (await page.routerFile.exists()) {
      final index = await CloudNoteFileSourceIndex.read(
        page,
        sourceFileNames: _cloudNoteSourceFileNames(snapshot?.graphSnapshot),
      );
      return (
        resolver: index.lookup,
        metadata: await page.readHeaderMetadata(),
      );
    }
  } on FormatException {
    // A damaged database or record file must not hide the screenshot.
  } on FileSystemException {
    // A syncing page can disappear between discovery and reading.
  }
  return (resolver: null, metadata: null);
}

/// Renders one local page, preferring the vector snapshot.
///
/// The native screenshot is used only when a source reference cannot be
/// resolved, because painting a page with missing ink is worse than showing
/// the recorded screenshot.
class CloudNoteLocalPagePreview extends StatefulWidget {
  const CloudNoteLocalPagePreview({super.key, required this.page});

  final CloudNoteLocalPage page;

  @override
  State<CloudNoteLocalPagePreview> createState() =>
      _CloudNoteLocalPagePreviewState();
}

class _CloudNoteLocalPagePreviewState extends State<CloudNoteLocalPagePreview> {
  late Future<CloudNoteLocalPageContent> _content;

  @override
  void initState() {
    super.initState();
    _content = loadCloudNoteLocalPageContent(widget.page);
  }

  @override
  void didUpdateWidget(covariant CloudNoteLocalPagePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.directory.path != widget.page.directory.path) {
      _content = loadCloudNoteLocalPageContent(widget.page);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<CloudNoteLocalPageContent>(
      future: _content,
      builder: (context, contentState) {
        if (contentState.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final content = contentState.data;
        final graph = content?.graph;
        if (content != null && graph != null) {
          final vectorPreview = CloudNoteSnapshotView(
            snapshot: content.snapshot!,
            page: widget.page,
            sourceResolver: content.sourceResolver,
            metadata: content.metadata,
          );
          if (content.canRenderVector) return vectorPreview;
          return _buildScreenshotPreview(
            bytes: content.screenshot,
            fallback: vectorPreview,
          );
        }
        return _buildScreenshotPreview(bytes: content?.screenshot);
      },
    );
  }

  Widget _buildScreenshotPreview({Uint8List? bytes, Widget? fallback}) {
    if (bytes == null) {
      return fallback ?? const Center(child: Text('该页没有可用的本地预览'));
    }
    // 主页面图只用于查看/缩放，点击不再触发全屏图片预览。
    return InteractiveViewer(
      minScale: 0.2,
      maxScale: 8,
      child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
    );
  }
}

/// Collects every `sourceFileName` a graph tree references.
Set<String> _cloudNoteSourceFileNames(CloudNoteGraph? graph) {
  final names = <String>{};
  void visit(CloudNoteGraph? node) {
    if (node == null) return;
    final name = node.sourceFileName;
    if (name != null && name.isNotEmpty) names.add(name);
    for (final child in node.childGraph) {
      visit(child);
    }
  }

  visit(graph);
  return names;
}

@visibleForTesting
bool canRenderCloudNoteVector(
  CloudNoteGraph graph,
  CloudNoteSourceResolver? sourceResolver,
) {
  final sourceFileName = graph.sourceFileName;
  if (sourceFileName != null && sourceFileName.isNotEmpty) {
    if (sourceResolver?.call(sourceFileName, graph.sourceId) == null) {
      return false;
    }
  }
  return graph.childGraph.every(
    (child) => canRenderCloudNoteVector(child, sourceResolver),
  );
}

class CloudNoteSnapshotPainter extends CustomPainter {
  CloudNoteSnapshotPainter({
    required this.snapshot,
    this.images = const <String, ui.Image>{},
    this.sourceResolver,
    this.pageSize,
    this.metadata,
    this.background = Colors.white,
    // The bundled Roboto Flex fallback is about 4% narrower than the device
    // typeface the notes were created with. These empirical corrections keep
    // the wrapped line widths and glyph advances aligned for that fallback.
    this.textMeasureScaleX = 1.04,
    this.textDrawScaleX = 1.04,
    this.textOffsetX = -0.35,
    this.disableTextKerning = false,
    this.textFontFamily = cloudNoteDefaultFontFamily,
    this.textFontPackage = 'zy_board_renderer',
  });

  /// Builds a painter whose text metrics follow [font].
  ///
  /// Prefer this when the resolved note typeface is known, because the
  /// empirical scaling factors exist only for the bundled fallback font.
  CloudNoteSnapshotPainter.forFont(
    CloudNoteTextFont font, {
    required CloudNoteSnapshot snapshot,
    Map<String, ui.Image> images = const <String, ui.Image>{},
    CloudNoteSourceResolver? sourceResolver,
    Size? pageSize,
    CloudNotePageMetadata? metadata,
    Color background = Colors.white,
    double? textOffsetX,
    bool disableTextKerning = false,
  }) : this(
         snapshot: snapshot,
         images: images,
         sourceResolver: sourceResolver,
         pageSize: pageSize,
         metadata: metadata,
         background: background,
         textMeasureScaleX: font.measureScale,
         textDrawScaleX: font.drawScale,
         textOffsetX: textOffsetX ?? font.offsetX,
         disableTextKerning: disableTextKerning,
         textFontFamily: font.family,
         textFontPackage: font.package,
       );

  final CloudNoteSnapshot snapshot;
  final Map<String, ui.Image> images;
  final CloudNoteSourceResolver? sourceResolver;
  final Size? pageSize;
  final CloudNotePageMetadata? metadata;
  final Color background;
  final double textMeasureScaleX;
  final double textDrawScaleX;
  final double textOffsetX;
  final bool disableTextKerning;
  final String textFontFamily;
  final String? textFontPackage;

  /// Size of the native content thumbnail, in page coordinates. The header
  /// is the initial viewport; MoveConfig can allow a longer sheet.
  Size get intrinsicSize {
    if (pageSize != null) return pageSize!;
    final root = snapshot.graphSnapshot;
    final bounds = root == null
        ? Rect.zero
        : metadata == null
        ? _graphBounds(root)
        : root.childGraph.fold<Rect>(
            Rect.zero,
            (bounds, child) => bounds.expandToInclude(_graphBounds(child)),
          );
    final settings = metadata;
    if (settings != null && settings.width > 0 && settings.height > 0) {
      final move = settings.moveConfig;
      final maxWidth = move?.isEnable == true && move!.maxWidthTimes > 0
          ? move.maxWidthTimes
          : 1;
      final maxHeight = move?.isEnable == true && move!.maxHeightTimes > 0
          ? move.maxHeightTimes
          : 1;
      final bottom = mathMin(
        settings.height * maxHeight.toDouble(),
        bounds.bottom,
      );
      return Size(
        (settings.width * maxWidth).toDouble(),
        (bottom < settings.height ? settings.height : bottom)
            .truncateToDouble(),
      );
    }
    return Size(
      bounds.right > 0 ? bounds.right : 2200,
      bounds.bottom > 0 ? bounds.bottom : 1389,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final root = snapshot.graphSnapshot;
    final bounds = root == null ? Rect.zero : _graphBounds(root);
    final sourceBounds = pageSize == null && metadata == null
        ? Rect.fromLTRB(
            mathMin(0, bounds.left),
            mathMin(0, bounds.top),
            bounds.right,
            bounds.bottom,
          )
        : Offset.zero & intrinsicSize;
    final width = sourceBounds.width.abs();
    final height = sourceBounds.height.abs();
    if (width <= 0 || height <= 0 || !width.isFinite || !height.isFinite) {
      if (root != null) _drawGraph(canvas, root);
      return;
    }

    final scale = _fitScale(size, width, height);
    final dx = (size.width - width * scale) / 2 - sourceBounds.left * scale;
    final dy = (size.height - height * scale) / 2 - sourceBounds.top * scale;
    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);
    canvas.clipRect(sourceBounds);
    _drawBackground(canvas, sourceBounds);
    if (root != null) _drawGraph(canvas, root);
    canvas.restore();
  }

  void _drawBackground(Canvas canvas, Rect bounds) {
    canvas.drawRect(
      bounds,
      Paint()
        ..color = metadata == null
            ? background
            : Color(metadata!.lastBackgroundColorArgb),
    );
    final line = metadata?.lastBackgroundLineConfig;
    if (line == null ||
        line.colorArgb == 0 ||
        line.space <= 0 ||
        !line.space.isFinite) {
      return;
    }
    // BackgroundView starts from a `Paint` whose stroke width is 3 and only
    // overrides it from the stored config. Pages that never stored a width
    // therefore keep the native 3px default; a hairline would paint the grid
    // at roughly half opacity after anti-aliasing.
    final strokeWidth = line.width > 0 ? line.width : 3.0;
    final path = ui.Path();
    for (var y = 0.0; y <= bounds.bottom; y += line.space) {
      path.moveTo(bounds.left, y);
      path.lineTo(bounds.right, y);
    }
    if (line.type == 1) {
      for (var x = 0.0; x <= bounds.right; x += line.space) {
        path.moveTo(x, bounds.top);
        path.lineTo(x, bounds.bottom);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..color = Color(line.colorArgb),
    );
  }

  double _fitScale(Size size, double width, double height) {
    if (size.width <= 0 || size.height <= 0) return 1;
    final scale = mathMin(size.width / width, size.height / height);
    if (!scale.isFinite || scale <= 0) return 1;
    return scale;
  }

  void _drawGraph(Canvas canvas, CloudNoteGraph graph) {
    _drawNode(canvas, graph);
    // Native graph matrices already include group edits. Applying a parent's
    // matrix again would transform every descendant twice.
    for (final child in graph.childGraph) {
      _drawGraph(canvas, child);
    }
  }

  void _drawNode(Canvas canvas, CloudNoteGraph graph) {
    final rect = _rect(graph.outRect);
    if (graph.backgroundColorArgb != 0 && _finiteRect(rect)) {
      final path = ui.Path()..addRect(rect!);
      canvas.drawPath(
        _transformPath(path, graph.matrix),
        Paint()..color = Color(graph.backgroundColorArgb),
      );
    }
    switch (graph.graphEnum) {
      case 2:
        _drawImage(canvas, graph);
      case 3:
      case 4:
        _drawStroke(canvas, graph, straight: graph.graphEnum == 4);
      case 5:
        _drawText(canvas, graph);
      case 6:
        _drawGeometry(canvas, graph);
      case 0:
      case 1:
      default:
        // Containers and groups are represented by their children.
        break;
    }
  }

  void _drawImage(Canvas canvas, CloudNoteGraph graph) {
    final rect = _rect(graph.outRect);
    if (rect == null || rect.width <= 0 || rect.height <= 0) return;
    final path = _imagePath(graph);
    final image = path == null
        ? null
        : images[_cloudNoteImageKey(path, rect.width)] ?? images[path];
    canvas.save();
    _applyMatrix(canvas, graph.matrix);
    if (image == null) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x55333333);
      canvas.drawRect(rect, paint);
      canvas.restore();
      return;
    }
    final source = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    canvas.drawImageRect(
      image,
      source,
      Rect.fromLTWH(
        rect.left,
        rect.top,
        rect.width,
        rect.width * image.height / image.width,
      ),
      Paint()
        ..isAntiAlias = false
        ..filterQuality = FilterQuality.none,
    );
    canvas.restore();
  }

  void _drawStroke(
    Canvas canvas,
    CloudNoteGraph graph, {
    required bool straight,
  }) {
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
    final sourcePaint = graph.paint ?? touch?.paint;
    final paint = _paint(sourcePaint, forceStroke: true);
    if (points.length == 1) {
      // Skia does not rasterize a path containing only moveTo.  A tap or
      // single-point pen mark is still a valid vector stroke, so draw it as
      // a filled dot with the stroke width as its diameter.
      final point = points.first;
      final radius = (paint.strokeWidth > 0 ? paint.strokeWidth : 1) / 2;
      canvas.drawCircle(
        _CloudMatrix.fromSnapshot(
          graph.matrix,
        ).transformPoint(Offset(point.x, point.y)),
        radius,
        paint..style = PaintingStyle.fill,
      );
      return;
    }
    final path = ui.Path();
    path.moveTo(points.first.x, points.first.y);
    path.lineTo(points.first.x, points.first.y);
    if (straight || points.length == 2) {
      for (final point in points.skip(1)) {
        path.lineTo(point.x, point.y);
      }
    } else {
      var previous = points.first;
      for (var index = 1; index < points.length; index++) {
        final point = points[index];
        final midpoint = Offset(
          (previous.x + point.x) / 2,
          (previous.y + point.y) / 2,
        );
        path.quadraticBezierTo(
          previous.x,
          previous.y,
          midpoint.dx,
          midpoint.dy,
        );
        previous = point;
      }
      path.lineTo(previous.x, previous.y);
    }
    _drawPath(canvas, path, graph.matrix, sourcePaint, forceStroke: true);
  }

  void _drawText(Canvas canvas, CloudNoteGraph graph) {
    final source = _sourceFor(graph);
    final text = source is CloudNoteTextSource && source.textInfo.isNotEmpty
        ? source.textInfo.first
        : null;
    final content = graph.content?.isNotEmpty == true
        ? graph.content
        : text?.content;
    final rect = _rect(graph.outRect);
    if (content == null || content.isEmpty || rect == null || rect.width <= 0) {
      return;
    }
    final sourcePaint = graph.paint ?? text?.paint;
    final textSize = sourcePaint?.textSize ?? 16;
    final fontSize = textSize > 0 ? textSize : 16.0;
    final style = TextStyle(
      inherit: false,
      fontFamily: textFontFamily,
      fontFamilyFallback: const ['Board Document'],
      package: textFontPackage,
      fontSize: fontSize,
      foreground: _paint(sourcePaint),
      letterSpacing: 0,
      fontFeatures: disableTextKerning
          ? const [FontFeature.disable('kern')]
          : null,
    );
    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      maxLines: 1,
    );
    canvas.save();
    _applyMatrix(canvas, graph.matrix);
    canvas.scale(textDrawScaleX, 1);
    // Android Paint.getTextPath starts at -fontMetrics.top. The bundled
    // cloud-note font tracks Android's default outlines; Flutter's paragraph
    // leading and wrapping still differ from this native character wrapping.
    var baseline = fontSize * 2163 / 2048;
    var lineLength = 0;
    for (final paragraph in content.split('\n')) {
      double measureText(int start, int length) {
        final end = start + length;
        textPainter.text = TextSpan(
          text: paragraph.substring(start, end),
          style: style,
        );
        textPainter.layout();
        return textPainter.width * textMeasureScaleX;
      }

      if (paragraph.isNotEmpty && lineLength == 0) {
        final paragraphWidth = measureText(0, paragraph.length);
        if (paragraphWidth > 0 && paragraphWidth.isFinite) {
          lineLength = (paragraph.length * rect.width / paragraphWidth).ceil();
        }
      }
      for (var start = 0; start < paragraph.length;) {
        final remaining = paragraph.length - start;
        if (lineLength > remaining) lineLength = remaining;
        while (lineLength < remaining &&
            measureText(start, lineLength) <= rect.width) {
          lineLength++;
        }
        while (measureText(start, lineLength) >= rect.width && lineLength > 1) {
          lineLength--;
        }
        final end = start + lineLength;
        final line = paragraph.substring(start, end);
        textPainter.text = TextSpan(text: line, style: style);
        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(
            rect.left + textOffsetX,
            rect.top +
                baseline -
                textPainter.computeDistanceToActualBaseline(
                  TextBaseline.alphabetic,
                ),
          ),
        );
        baseline += fontSize * 2718 / 2048;
        start = end;
      }
    }
    canvas.restore();
    textPainter.dispose();
  }

  void _drawGeometry(Canvas canvas, CloudNoteGraph graph) {
    final rect = _rect(graph.outRect);
    if (rect == null) return;
    final source = _sourceFor(graph);
    final geometry =
        source is CloudNoteGeometrySource && source.geometryInfo.isNotEmpty
        ? source.geometryInfo.first
        : null;
    final points = graph.pointList.isNotEmpty
        ? graph.pointList
        : geometry?.points ?? const <CloudNotePoint>[];
    final sourcePaint = graph.paint ?? geometry?.paint;
    final path = ui.Path();
    final isOval = geometry != null
        ? geometry.geometryType == 0
        : points.length < 3;
    if (isOval) {
      path.addOval(rect);
    } else if (points.length >= 3) {
      path.moveTo(points.first.x, points.first.y);
      for (final point in points.skip(1)) {
        path.lineTo(point.x, point.y);
      }
      path.close();
    }
    _drawPath(canvas, path, graph.matrix, sourcePaint);
  }

  ui.Path _transformPath(ui.Path path, CloudNoteMatrix? matrix) =>
      matrix == null
      ? path
      : path.transform(Float64List.fromList(matrix.values));

  void _drawPath(
    Canvas canvas,
    ui.Path path,
    CloudNoteMatrix? matrix,
    CloudNotePaint? source, {
    bool forceStroke = false,
  }) {
    // The Android implementation transforms the path before drawing, so
    // editing/scaling a graph must not scale its paint width or dash pattern.
    final transformed = _transformPath(path, matrix);
    final paint = _paint(source, forceStroke: forceStroke);
    final style = forceStroke ? 1 : source?.style ?? 0;
    if (style != 1) {
      canvas.drawPath(transformed, paint..style = PaintingStyle.fill);
    }
    if (style == 0) return;
    paint.style = PaintingStyle.stroke;
    final on = source?.itemLength ?? 0;
    final off = source?.spacing ?? 0;
    if (on > 0 && off > 0 && (on + off).isFinite) {
      final dashed = ui.Path();
      for (final contour in transformed.computeMetrics()) {
        for (
          var distance = 0.0;
          distance < contour.length;
          distance += on + off
        ) {
          dashed.addPath(
            contour.extractPath(distance, distance + on),
            Offset.zero,
          );
        }
      }
      canvas.drawPath(dashed, paint);
    } else {
      canvas.drawPath(transformed, paint);
    }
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

  CloudNoteSource? _sourceFor(CloudNoteGraph graph) {
    final sourceFileName = graph.sourceFileName;
    if (sourceFileName == null || sourceFileName.isEmpty) return null;
    return sourceResolver?.call(sourceFileName, graph.sourceId);
  }

  Paint _paint(CloudNotePaint? source, {bool forceStroke = false}) {
    final paint = Paint()..isAntiAlias = true;
    if (source == null) {
      paint
        ..color = Colors.black
        ..strokeWidth = 1
        ..style = forceStroke ? PaintingStyle.stroke : PaintingStyle.fill;
      return paint;
    }
    paint
      ..color = Color(source.colorArgb)
      ..strokeWidth = source.width >= 0 ? source.width : 0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = forceStroke ? PaintingStyle.stroke : _style(source.style);
    return paint;
  }

  PaintingStyle _style(int value) {
    switch (value) {
      case 1:
        return PaintingStyle.stroke;
      case 2:
        // Flutter exposes fill and stroke separately.  Fill-and-stroke is
        // rendered as fill here; the graph's bounds remain visible through
        // its child/stroke nodes when present.
        return PaintingStyle.fill;
      default:
        return PaintingStyle.fill;
    }
  }

  Rect? _rect(CloudNoteRect? rect) {
    if (rect == null) return null;
    return Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom);
  }

  bool _finiteRect(Rect? rect) =>
      rect != null &&
      [
        rect.left,
        rect.top,
        rect.right,
        rect.bottom,
      ].every((value) => value.isFinite && value.abs() < 1e12);

  Rect _graphBounds(CloudNoteGraph graph) {
    final ownRect = _rect(graph.outRect);
    // BoundedContainerGraph uses +/- Float.MAX_VALUE for an infinite page.
    // It is a sentinel, not a drawable or measurable paper rectangle.
    var result = _finiteRect(ownRect)
        ? _CloudMatrix.fromSnapshot(graph.matrix).transformRect(ownRect!)
        : Rect.zero;
    if (_finiteRect(ownRect)) {
      final source = _sourceFor(graph);
      final sourcePaint =
          graph.paint ??
          switch (source) {
            CloudNoteTouchSource(:final touchInfo) when touchInfo.isNotEmpty =>
              touchInfo.first.paint,
            CloudNoteGeometrySource(:final geometryInfo)
                when geometryInfo.isNotEmpty =>
              geometryInfo.first.paint,
            _ => null,
          };
      final width = sourcePaint?.width ?? 0;
      if (graph.graphEnum == 3 || graph.graphEnum == 4) {
        result = result.inflate(width);
      } else if (graph.graphEnum == 6) {
        result = result.inflate(width / 2);
      }
    }
    for (final child in graph.childGraph) {
      final childBounds = _graphBounds(child);
      result = result == Rect.zero
          ? childBounds
          : result.expandToInclude(childBounds);
    }
    return result;
  }

  void _applyMatrix(Canvas canvas, CloudNoteMatrix? matrix) {
    if (matrix == null) return;
    canvas.transform(Float64List.fromList(matrix.values));
  }

  @override
  bool shouldRepaint(covariant CloudNoteSnapshotPainter oldDelegate) =>
      !identical(oldDelegate.snapshot, snapshot) ||
      !identical(oldDelegate.images, images) ||
      oldDelegate.sourceResolver != sourceResolver ||
      oldDelegate.pageSize != pageSize ||
      oldDelegate.metadata != metadata ||
      oldDelegate.background != background ||
      oldDelegate.textMeasureScaleX != textMeasureScaleX ||
      oldDelegate.textDrawScaleX != textDrawScaleX ||
      oldDelegate.textOffsetX != textOffsetX ||
      oldDelegate.disableTextKerning != disableTextKerning ||
      oldDelegate.textFontFamily != textFontFamily ||
      oldDelegate.textFontPackage != textFontPackage;
}

/// Reproduces the native screenshot/export compositing path.
///
/// The interactive [CloudNoteSnapshotPainter] remains fully vector. Native
/// screenshots, however, rasterize cacheable root layers into intermediate
/// bitmaps before drawing them onto the page, and the Android client stores
/// those layers (as well as the page surface of the exported screenshot) in
/// RGB565. This asynchronous renderer mirrors that observable export
/// compositing while reusing the painter's vector node implementation and
/// preserving nested graph order within each cached layer.
///
/// The caller owns and must dispose the image.
class CloudNoteSnapshotRasterizer {
  CloudNoteSnapshotRasterizer({
    required CloudNoteSnapshot snapshot,
    Map<String, ui.Image> images = const <String, ui.Image>{},
    CloudNoteSourceResolver? sourceResolver,
    CloudNotePageMetadata? metadata,
    Color background = Colors.white,
    CloudNoteTextFont? textFont,
    double? textMeasureScaleX,
    double? textDrawScaleX,
    double? textOffsetX,
    bool disableTextKerning = false,
    this.emulateRgb565 = true,
  }) : _painter = CloudNoteSnapshotPainter(
         snapshot: snapshot,
         images: images,
         sourceResolver: sourceResolver,
         metadata: metadata,
         background: background,
         textMeasureScaleX:
             textMeasureScaleX ??
             (textFont ?? CloudNoteTextFonts.current).measureScale,
         textDrawScaleX:
             textDrawScaleX ??
             (textFont ?? CloudNoteTextFonts.current).drawScale,
         textOffsetX:
             textOffsetX ?? (textFont ?? CloudNoteTextFonts.current).offsetX,
         disableTextKerning: disableTextKerning,
         textFontFamily: (textFont ?? CloudNoteTextFonts.current).family,
         textFontPackage: (textFont ?? CloudNoteTextFonts.current).package,
       );

  final CloudNoteSnapshotPainter _painter;

  /// Applies the native 5/6/5-bit channel quantization to the rendered page.
  ///
  /// Flutter only exposes ARGB8888 surfaces, so the exported page is quantized
  /// after rasterization. The Android client's screenshots store every color
  /// through an RGB565 surface and convert back with rounding, which is why a
  /// stored `#FFF6F0E9` page background appears as `#FFF7EFE6`.
  final bool emulateRgb565;

  Size get intrinsicSize => _painter.intrinsicSize;

  /// Renders into [size] page pixels without scaling the page content.
  ///
  /// Omitting [size] uses [intrinsicSize]. A larger or smaller explicit size
  /// extends or clips the native-coordinate canvas respectively.
  Future<ui.Image> render({Size? size}) async {
    final outputSize = size ?? intrinsicSize;
    final width = outputSize.width.toInt();
    final height = outputSize.height.toInt();
    if (width <= 0 || height <= 0) {
      throw ArgumentError.value(outputSize, 'size', 'must be positive');
    }

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final outputBounds =
        Offset.zero & Size(width.toDouble(), height.toDouble());
    _painter._drawBackground(canvas, outputBounds);
    final root = _painter.snapshot.graphSnapshot;
    if (root != null) {
      _painter._drawNode(canvas, root);
      for (final child in root.childGraph) {
        await _drawTopLevelGraph(canvas, child, outputBounds.size);
      }
    }

    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      if (!emulateRgb565) return image;
      try {
        return await _quantizeRgb565(image);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  Future<Uint8List> renderPng({Size? size}) async {
    final image = await render(size: size);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw StateError('Flutter could not encode the cloud note image');
      }
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  }

  Future<ui.Image> _quantizeRgb565(ui.Image source) async {
    final data = await source.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return source;
    final pixels = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    for (var offset = 0; offset < pixels.length; offset += 4) {
      final alpha = pixels[offset + 3];
      if (alpha == 0) continue;
      // rawRgba is premultiplied; un-premultiply so quantization matches the
      // straight-alpha values Android stores in the 565 surface.
      final red = _unpremultiply(pixels[offset], alpha);
      final green = _unpremultiply(pixels[offset + 1], alpha);
      final blue = _unpremultiply(pixels[offset + 2], alpha);
      pixels[offset] = (rgb565Channel(red, 31) * alpha + 127) ~/ 255;
      pixels[offset + 1] = (rgb565Channel(green, 63) * alpha + 127) ~/ 255;
      pixels[offset + 2] = (rgb565Channel(blue, 31) * alpha + 127) ~/ 255;
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: source.width,
      height: source.height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    try {
      final codec = await descriptor.instantiateCodec();
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
      buffer.dispose();
    }
  }

  int _unpremultiply(int value, int alpha) {
    final straight = (value * 255 + alpha ~/ 2) ~/ alpha;
    return straight > 255 ? 255 : straight;
  }

  Future<void> _drawTopLevelGraph(
    Canvas canvas,
    CloudNoteGraph graph,
    Size pageSize,
  ) async {
    if (_usesNativeBitmapCache(graph.graphEnum)) {
      final cached = await _renderCachedGraph(graph, pageSize);
      if (cached == null) return;
      try {
        canvas.drawImage(
          cached.image,
          cached.bounds.topLeft,
          Paint()
            ..isAntiAlias = false
            ..filterQuality = FilterQuality.none,
        );
      } finally {
        // drawImage records its own image reference in the parent picture.
        cached.image.dispose();
      }
      return;
    }

    _painter._drawGraph(canvas, graph);
  }

  Future<({ui.Image image, Rect bounds})?> _renderCachedGraph(
    CloudNoteGraph graph,
    Size pageSize,
  ) async {
    final bounds = _painter._graphBounds(graph);
    if (bounds.isEmpty ||
        ![
          bounds.left,
          bounds.top,
          bounds.right,
          bounds.bottom,
        ].every((value) => value.isFinite && value.abs() < 1e12)) {
      return null;
    }
    final width = bounds.width.toInt() + 1;
    final height = bounds.height.toInt() + 1;
    if (width <= 0 || height <= 0) return null;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..translate(-bounds.left, -bounds.top);
    final metadata = _painter.metadata;
    final transparentMetadata = CloudNotePageMetadata(
      pageId: metadata?.pageId ?? '',
      width: pageSize.width.toInt(),
      height: pageSize.height.toInt(),
      version: metadata?.version ?? 0,
      defaultBackgroundColor: 0,
      lastBackgroundColor: 0,
      moveConfig: metadata?.moveConfig,
    );
    CloudNoteSnapshotPainter(
      snapshot: CloudNoteSnapshot(graphSnapshot: graph),
      images: _painter.images,
      sourceResolver: _painter.sourceResolver,
      pageSize: pageSize,
      metadata: transparentMetadata,
      background: Colors.transparent,
      textMeasureScaleX: _painter.textMeasureScaleX,
      textDrawScaleX: _painter.textDrawScaleX,
      textOffsetX: _painter.textOffsetX,
      disableTextKerning: _painter.disableTextKerning,
      textFontFamily: _painter.textFontFamily,
      textFontPackage: _painter.textFontPackage,
    ).paint(canvas, pageSize);
    final picture = recorder.endRecording();
    try {
      return (image: await picture.toImage(width, height), bounds: bounds);
    } finally {
      picture.dispose();
    }
  }

  bool _usesNativeBitmapCache(int graphEnum) =>
      graphEnum == 1 || graphEnum == 2 || graphEnum == 5 || graphEnum == 6;
}

double mathMin(double a, double b) => a < b ? a : b;

class _CloudMatrix {
  const _CloudMatrix._(this.values);

  const _CloudMatrix.identity()
    : values = const <double>[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];

  final List<double> values;

  factory _CloudMatrix.fromSnapshot(CloudNoteMatrix? matrix) {
    return matrix == null
        ? const _CloudMatrix.identity()
        : _CloudMatrix._(matrix.values);
  }

  Rect transformRect(Rect rect) {
    final points = <Offset>[
      transformPoint(Offset(rect.left, rect.top)),
      transformPoint(Offset(rect.right, rect.top)),
      transformPoint(Offset(rect.right, rect.bottom)),
      transformPoint(Offset(rect.left, rect.bottom)),
    ];
    if (points.any((point) => !point.dx.isFinite || !point.dy.isFinite)) {
      return Rect.zero;
    }
    return Rect.fromLTRB(
      points.map((point) => point.dx).reduce((a, b) => a < b ? a : b),
      points.map((point) => point.dy).reduce((a, b) => a < b ? a : b),
      points.map((point) => point.dx).reduce((a, b) => a > b ? a : b),
      points.map((point) => point.dy).reduce((a, b) => a > b ? a : b),
    );
  }

  Offset transformPoint(Offset point) {
    final x = values[0] * point.dx + values[4] * point.dy + values[12];
    final y = values[1] * point.dx + values[5] * point.dy + values[13];
    final w = values[3] * point.dx + values[7] * point.dy + values[15];
    if (w == 0 || !w.isFinite) return const Offset(double.nan, double.nan);
    return Offset(x / w, y / w);
  }
}

/// Quantizes one 8-bit channel to [bits] bits and back with rounding, matching
/// Android's RGB565 surface conversions.
int rgb565Channel(int value, int max) {
  final quantized = (value * max + 127) ~/ 255;
  return (quantized * 255 + max ~/ 2) ~/ max;
}

int mathIntMax(int a, int b) => a > b ? a : b;
