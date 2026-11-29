import 'dart:math' as math;
import 'dart:ui';
import 'dart:ui' as ui show ImageByteFormat;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'codec/board_file.dart';
import 'codec/generated/board/utils/Paint.pb.dart' as wire;

/// 笔迹类型，与官方随身答画笔面板一致。
enum StrokeKind { free, line, dotted, highlighter }

/// 图形种类，与官方随身答「图形」面板一致。
enum BoardShapeKind { rectangle, oval, triangle }

/// 画板上的一个元素。
sealed class BoardItem {
  const BoardItem({this.timeMs = 0, this.durationMs = 0});

  /// 录制模式下该元素出现的时间（相对录制开始）。
  final int timeMs;

  /// 录制模式下该元素持续的时间（对象通常为 0）。
  final int durationMs;

  BoardItem shifted(Offset delta);
  Rect bounds();

  /// 包含旋转后的显示范围；默认与 [bounds] 相同。
  Rect visualBounds() => bounds();
}

Rect _rotatedBounds(Rect rect, Offset center, double radians) {
  if (radians == 0) return rect;
  final cos = math.cos(radians), sin = math.sin(radians);
  final points =
      [rect.topLeft, rect.topRight, rect.bottomLeft, rect.bottomRight].map((
        point,
      ) {
        final d = point - center;
        return Offset(
          center.dx + d.dx * cos - d.dy * sin,
          center.dy + d.dx * sin + d.dy * cos,
        );
      });
  var left = points.first.dx, right = points.first.dx;
  var top = points.first.dy, bottom = points.first.dy;
  for (final point in points) {
    left = math.min(left, point.dx);
    right = math.max(right, point.dx);
    top = math.min(top, point.dy);
    bottom = math.max(bottom, point.dy);
  }
  return Rect.fromLTRB(left, top, right, bottom);
}

/// 一笔手写内容。
class BoardStroke extends BoardItem {
  const BoardStroke({
    required this.points,
    required this.argb,
    required this.width,
    this.kind = StrokeKind.free,
    this.eventTimes,
    super.timeMs,
    super.durationMs,
  });

  final List<Offset> points;
  final int argb;
  final double width;
  final StrokeKind kind;
  final List<int>? eventTimes;

  bool get isDot => points.length < 2 || points.every((p) => p == points.first);
  bool get dashed => kind == StrokeKind.dotted;
  bool get highlighter => kind == StrokeKind.highlighter;

  @override
  Rect bounds() {
    if (points.isEmpty) return Rect.zero;
    var left = points.first.dx, right = points.first.dx;
    var top = points.first.dy, bottom = points.first.dy;
    for (final point in points) {
      left = math.min(left, point.dx);
      right = math.max(right, point.dx);
      top = math.min(top, point.dy);
      bottom = math.max(bottom, point.dy);
    }
    final pad = width / 2 + 2;
    return Rect.fromLTRB(left - pad, top - pad, right + pad, bottom + pad);
  }

  @override
  BoardStroke shifted(Offset delta) => BoardStroke(
    points: [for (final point in points) point + delta],
    argb: argb,
    width: width,
    kind: kind,
    eventTimes: eventTimes,
    timeMs: timeMs,
    durationMs: durationMs,
  );
}

/// 文本框。
class BoardText extends BoardItem {
  const BoardText({
    required this.position,
    required this.text,
    required this.argb,
    required this.size,
    this.width,
    super.timeMs,
    super.durationMs,
  });

  final Offset position;
  final String text;
  final int argb;
  final double size;

  /// 文本框宽度；null 表示按单行文字自然宽度。设置后文字在宽度内换行。
  final double? width;

  TextPainter layout() => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: Color(argb),
        fontSize: size,
        height: 1.25,
        fontFamilyFallback: const ['HarmonyOS Sans SC', 'Board Sans'],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width ?? double.infinity);

  @override
  Rect bounds() {
    final painter = layout();
    // 官方渲染器行高/基线与 TextPainter 略有差异，底部留余量避免导出后被裁。
    final lines = math.max(1, painter.computeLineMetrics().length);
    final bottomPadding = size * (0.18 + (lines - 1) * 0.08) + 2;
    return position &
        Size(
          math.max(1, width ?? painter.width),
          math.max(1, painter.height + bottomPadding),
        );
  }

  @override
  BoardText shifted(Offset delta) => BoardText(
    position: position + delta,
    text: text,
    argb: argb,
    size: size,
    width: width,
    timeMs: timeMs,
    durationMs: durationMs,
  );
}

/// 矩形 / 椭圆 / 三角形。
class BoardShape extends BoardItem {
  const BoardShape({
    required this.rect,
    required this.kind,
    required this.argb,
    required this.width,
    this.rotation = 0,
    super.timeMs,
    super.durationMs,
  });

  final Rect rect;
  final BoardShapeKind kind;
  final int argb;
  final double width;

  /// 围绕 rect.center 的旋转弧度。
  final double rotation;

  @override
  Rect bounds() => rect.inflate(width / 2 + 2);

  @override
  Rect visualBounds() => _rotatedBounds(bounds(), rect.center, rotation);

  @override
  BoardShape shifted(Offset delta) => BoardShape(
    rect: rect.shift(delta),
    kind: kind,
    argb: argb,
    width: width,
    rotation: rotation,
    timeMs: timeMs,
    durationMs: durationMs,
  );
}

/// 插入的图片。
class BoardImage extends BoardItem {
  BoardImage({
    required this.rect,
    required this.bytes,
    required this.name,
    this.image,
    this.rotation = 0,
    super.timeMs,
    super.durationMs,
  });

  final Rect rect;
  final Uint8List bytes;
  final String name;
  Image? image;

  /// 围绕 rect.center 的旋转弧度。
  final double rotation;

  @override
  Rect bounds() => rect;

  @override
  Rect visualBounds() => _rotatedBounds(bounds(), rect.center, rotation);

  @override
  BoardImage shifted(Offset delta) => BoardImage(
    rect: rect.shift(delta),
    bytes: bytes,
    name: name,
    image: image,
    rotation: rotation,
    timeMs: timeMs,
    durationMs: durationMs,
  );
}

class _DraftSnapshot {
  _DraftSnapshot({
    required this.items,
    required this.size,
    required this.backgroundColor,
    required this.ruling,
    required this.lineColor,
    required this.lineSpacing,
  });

  final List<BoardItem> items;
  final Size size;
  final int backgroundColor;
  final PaperRuling ruling;
  final int lineColor;
  final double lineSpacing;
}

/// 可编辑的画板草稿：笔迹、文字、图形、图片、背景与录制时间。
class BoardDraft extends ChangeNotifier {
  BoardDraft({
    this.size = const Size(1600, 1000),
    this.backgroundColor = 0xFFFFFFFF,
    this.ruling = PaperRuling.plain,
    this.lineColor = 0xFFEEEEEE,
    this.lineSpacing = 64,
  });

  static const int _maxUndo = 60;
  static const double cropMargin = 24;

  Size size;
  int backgroundColor;
  PaperRuling ruling;
  int lineColor;
  double lineSpacing;

  final List<BoardItem> _items = <BoardItem>[];
  final List<_DraftSnapshot> _undoStack = <_DraftSnapshot>[];
  final List<_DraftSnapshot> _redoStack = <_DraftSnapshot>[];
  _DraftSnapshot? _editBefore;
  bool _editChanged = false;

  List<BoardItem> get items => List<BoardItem>.unmodifiable(_items);
  List<BoardStroke> get strokes =>
      _items.whereType<BoardStroke>().toList(growable: false);
  bool get isEmpty => _items.isEmpty;
  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  int get itemCount => _items.length;
  int get strokeCount => _items.whereType<BoardStroke>().length;

  _DraftSnapshot _snapshot() => _DraftSnapshot(
    items: List<BoardItem>.of(_items),
    size: size,
    backgroundColor: backgroundColor,
    ruling: ruling,
    lineColor: lineColor,
    lineSpacing: lineSpacing,
  );

  void _restore(_DraftSnapshot snapshot) {
    _items
      ..clear()
      ..addAll(snapshot.items);
    size = snapshot.size;
    backgroundColor = snapshot.backgroundColor;
    ruling = snapshot.ruling;
    lineColor = snapshot.lineColor;
    lineSpacing = snapshot.lineSpacing;
  }

  void _pushUndo() {
    if (_editBefore != null) {
      _editChanged = true;
      return;
    }
    _undoStack.add(_snapshot());
    if (_undoStack.length > _maxUndo) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  /// Groups a continuous edit (drag / eraser stroke) into one undo step.
  void beginEdit() {
    _editBefore ??= _snapshot();
    _editChanged = false;
  }

  void endEdit() {
    final before = _editBefore;
    _editBefore = null;
    if (before == null || !_editChanged) return;
    _undoStack.add(before);
    if (_undoStack.length > _maxUndo) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void add(BoardItem item) {
    _pushUndo();
    _items.add(item);
    notifyListeners();
  }

  void remove(BoardItem item) {
    if (!_items.contains(item)) return;
    _pushUndo();
    _items.remove(item);
    notifyListeners();
  }

  void replace(BoardItem oldItem, BoardItem newItem) {
    final index = _items.indexOf(oldItem);
    if (index < 0) return;
    _pushUndo();
    _items[index] = newItem;
    notifyListeners();
  }

  /// Removes every stroke touched by an eraser disc centered on [center].
  int eraseAt(Offset center, double radius) {
    final hit = <BoardStroke>{
      for (final stroke in _items.whereType<BoardStroke>())
        if (stroke.points.any(
          (point) => (point - center).distance <= radius + stroke.width / 2,
        ))
          stroke,
    };
    if (hit.isEmpty) return 0;
    _pushUndo();
    _items.removeWhere(hit.contains);
    notifyListeners();
    return hit.length;
  }

  void clear() {
    if (_items.isEmpty) return;
    _pushUndo();
    _items.clear();
    notifyListeners();
  }

  void setBackground({
    int? color,
    PaperRuling? paper,
    int? line,
    double? spacing,
  }) {
    final nextColor = color ?? backgroundColor;
    final nextRuling = paper ?? ruling;
    final nextLine = line ?? lineColor;
    final nextSpacing = spacing ?? lineSpacing;
    if (nextColor == backgroundColor &&
        nextRuling == ruling &&
        nextLine == lineColor &&
        nextSpacing == lineSpacing) {
      return;
    }
    _pushUndo();
    backgroundColor = nextColor;
    ruling = nextRuling;
    lineColor = nextLine;
    lineSpacing = nextSpacing;
    notifyListeners();
  }

  bool undo() {
    if (_undoStack.isEmpty) return false;
    _redoStack.add(_snapshot());
    _restore(_undoStack.removeLast());
    notifyListeners();
    return true;
  }

  bool redo() {
    if (_redoStack.isEmpty) return false;
    _undoStack.add(_snapshot());
    _restore(_redoStack.removeLast());
    notifyListeners();
    return true;
  }

  Rect contentRect({List<BoardItem>? source}) {
    final items = source ?? _items;
    if (items.isEmpty) return Offset.zero & size;
    Rect? union;
    for (final item in items) {
      final rect = item.visualBounds();
      union = union == null ? rect : union.expandToInclude(rect);
    }
    var result = union!.inflate(cropMargin);
    if (result.width < 240) {
      result = Rect.fromCenter(
        center: result.center,
        width: 240,
        height: result.height,
      );
    }
    if (result.height < 180) {
      result = Rect.fromCenter(
        center: result.center,
        width: result.width,
        height: 180,
      );
    }
    final left = result.left
        .clamp(0.0, math.max(0.0, size.width - 1))
        .toDouble();
    final top = result.top
        .clamp(0.0, math.max(0.0, size.height - 1))
        .toDouble();
    final right = result.right.clamp(left + 1, size.width).toDouble();
    final bottom = result.bottom.clamp(top + 1, size.height).toDouble();
    return Rect.fromLTRB(left, top, right, bottom);
  }

  /// 直接把页面裁到内容范围（工具栏「裁剪」），之后导出也不再留白。
  bool cropToContent() {
    if (_items.isEmpty) return false;
    final crop = contentRect();
    if (crop == Offset.zero & size) return false;
    _pushUndo();
    final delta = -crop.topLeft;
    for (var i = 0; i < _items.length; i++) {
      _items[i] = _items[i].shifted(delta);
    }
    size = crop.size;
    notifyListeners();
    return true;
  }

  void paint(Canvas canvas, {BoardStroke? live, BoardShape? previewShape}) {
    _paintBackground(canvas, size);
    _paintItems(canvas, _items, Offset.zero);
    if (previewShape != null) _paintShape(canvas, previewShape, Offset.zero);
    if (live != null) _paintStroke(canvas, live, Offset.zero);
  }

  void _paintBackground(Canvas canvas, Size page) {
    canvas.drawRect(
      Offset.zero & page,
      Paint()..color = Color(backgroundColor),
    );
    if (ruling == PaperRuling.plain || lineColor == 0) return;
    final pen = Paint()
      ..color = Color(lineColor)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final step = lineSpacing <= 4 ? 4.0 : lineSpacing;
    final path = Path();
    for (double y = step; y < page.height; y += step) {
      path
        ..moveTo(0, y)
        ..lineTo(page.width, y);
    }
    if (ruling == PaperRuling.grid) {
      for (double x = step; x < page.width; x += step) {
        path
          ..moveTo(x, 0)
          ..lineTo(x, page.height);
      }
    }
    canvas.drawPath(path, pen);
  }

  void _paintItems(Canvas canvas, List<BoardItem> items, Offset shift) {
    for (final item in items) {
      switch (item) {
        case BoardStroke stroke:
          _paintStroke(canvas, stroke, shift);
        case BoardText text:
          final painter = text.layout();
          painter.paint(canvas, text.position + shift);
        case BoardShape shape:
          _paintShape(canvas, shape, shift);
        case BoardImage image:
          final decoded = image.image;
          if (decoded != null) {
            final rect = image.rect.shift(shift);
            canvas.save();
            if (image.rotation != 0) {
              canvas.translate(rect.center.dx, rect.center.dy);
              canvas.rotate(image.rotation);
              canvas.translate(-rect.center.dx, -rect.center.dy);
            }
            canvas.drawImageRect(
              decoded,
              Rect.fromLTWH(
                0,
                0,
                decoded.width.toDouble(),
                decoded.height.toDouble(),
              ),
              rect,
              Paint()..filterQuality = FilterQuality.medium,
            );
            canvas.restore();
          }
      }
    }
  }

  void _paintShape(Canvas canvas, BoardShape shape, Offset shift) {
    final pen = Paint()
      ..color = Color(shape.argb)
      ..strokeWidth = shape.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final rect = shape.rect.shift(shift);
    canvas.save();
    if (shape.rotation != 0) {
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.rotate(shape.rotation);
      canvas.translate(-rect.center.dx, -rect.center.dy);
    }
    switch (shape.kind) {
      case BoardShapeKind.rectangle:
        canvas.drawRect(rect, pen);
      case BoardShapeKind.oval:
        canvas.drawOval(rect, pen);
      case BoardShapeKind.triangle:
        final path = Path()
          ..moveTo(rect.center.dx, rect.top)
          ..lineTo(rect.right, rect.bottom)
          ..lineTo(rect.left, rect.bottom)
          ..close();
        canvas.drawPath(path, pen);
    }
    canvas.restore();
  }

  void _paintStroke(Canvas canvas, BoardStroke stroke, Offset shift) {
    final points = [for (final p in stroke.points) p + shift];
    if (points.isEmpty) return;
    final pen = Paint()
      ..color = Color(stroke.argb)
      ..strokeWidth = stroke.width.clamp(0.25, 256).toDouble()
      ..strokeCap = stroke.highlighter ? StrokeCap.butt : StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (stroke.kind == StrokeKind.line || stroke.kind == StrokeKind.dotted) {
      final a = points.first, b = points.last;
      if (stroke.kind == StrokeKind.line || a == b) {
        canvas.drawLine(a, b, pen);
        return;
      }
      final dash = math.max(4.0, stroke.width * 3);
      final gap = math.max(3.0, stroke.width * 2);
      final distance = (b - a).distance;
      if (distance <= 0) return;
      final direction = (b - a) / distance;
      for (double offset = 0; offset < distance; offset += dash + gap) {
        final end = math.min(distance, offset + dash);
        canvas.drawLine(a + direction * offset, a + direction * end, pen);
      }
      return;
    }
    if (stroke.isDot) {
      pen.style = PaintingStyle.fill;
      canvas.drawCircle(points.first, pen.strokeWidth / 2, pen);
      return;
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final point = points[i], previous = points[i - 1];
      path.quadraticBezierTo(
        previous.dx,
        previous.dy,
        (point.dx + previous.dx) / 2,
        (point.dy + previous.dy) / 2,
      );
      if (i == points.length - 1) path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path, pen);
  }

  /// Rasterizes the page (or a cropped area) at [scale] pixels per board unit.
  Future<Uint8List> renderPng({double scale = 2, Rect? crop}) async {
    final area = crop ?? (Offset.zero & size);
    final longest = math.max(area.width, area.height);
    final effective = longest <= 0 ? scale : math.min(scale, 4096 / longest);
    final width = (area.width * effective).round();
    final height = (area.height * effective).round();
    if (width <= 0 || height <= 0) {
      throw const FormatException('画板尺寸无效');
    }
    final recorder = PictureRecorder();
    final canvas = Canvas(
      recorder,
      Offset.zero & Size(width.toDouble(), height.toDouble()),
    );
    canvas.scale(effective);
    canvas.translate(-area.left, -area.top);
    _paintBackground(canvas, size);
    _paintItems(canvas, _items, Offset.zero);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('画板导出图片失败');
        return data.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  /// Builds the native `quora_v2` board ZIP. Blank margins are trimmed by
  /// default so a phone-portrait page does not become a long empty strip.
  Future<Uint8List> buildZip({
    bool record = false,
    int trimStartMs = 0,
    int? trimEndMs,
    Uint8List? audioBytes,
    String? audioName,
    int audioDurationMs = 0,
    bool crop = true,
  }) async {
    final trimStart = record ? math.max(0, trimStartMs) : 0;
    final trimEnd = record ? trimEndMs : null;
    final kept = record
        ? _items
              .where(
                (item) =>
                    item.timeMs + item.durationMs > trimStart &&
                    (trimEnd == null || item.timeMs < trimEnd),
              )
              .toList(growable: false)
        : _items;
    final cropRect = crop ? contentRect(source: kept) : (Offset.zero & size);
    final shift = -cropRect.topLeft;
    final archive = BoardArchive.blankAnswerPage(
      size: cropRect.size,
      backgroundColor: backgroundColor,
      ruling: ruling,
      lineColor: lineColor,
      lineSpacing: lineSpacing,
    );
    final page = archive.current as BlackboardPage;
    // 音频目前只能裁掉结尾；裁掉开头会移除录音（见编辑器提示）。
    final includeAudio =
        audioBytes != null &&
        audioName != null &&
        audioName.isNotEmpty &&
        audioDurationMs > 0 &&
        trimStart == 0;
    final clippedAudioMs = includeAudio
        ? math.min(
            audioDurationMs,
            trimEnd == null ? audioDurationMs : math.max(0, trimEnd),
          )
        : 0;
    if (includeAudio && clippedAudioMs > 0) {
      page.appendAudio(audioName, audioBytes, clippedAudioMs);
    }
    var clock = 0;
    for (final original in kept) {
      final item = original.shifted(shift);
      final itemTime = record ? math.max(0, original.timeMs - trimStart) : 0;
      final delay = record ? math.max(0, itemTime - clock) : 0;
      switch (item) {
        case BoardStroke stroke:
          page.draw(
            Ink(
              stroke.points,
              stroke.argb,
              stroke.width,
              eventTimes: stroke.eventTimes,
              dashed: stroke.dashed,
              boardPaint: stroke.dashed
                  ? (wire.Paint(
                      width: stroke.width,
                      color: stroke.argb.toSigned(32),
                      style: 1,
                      spacing: math.max(3.0, stroke.width * 2),
                      itemLength: math.max(4.0, stroke.width * 3),
                    ))
                  : null,
            ),
            isPlay: record ? true : null,
            delayTime: record ? delay : null,
            duration: record ? item.durationMs : null,
          );
        case BoardText text:
          page.createArtwork(
            ArtworkKind.text,
            area: text.bounds(),
            argb: text.argb,
            penSize: text.size,
            content: text.text,
            isPlay: record,
            delayTime: delay,
          );
        case BoardShape shape:
          page.createArtwork(
            shape.kind == BoardShapeKind.rectangle
                ? ArtworkKind.rectangle
                : shape.kind == BoardShapeKind.oval
                ? ArtworkKind.oval
                : ArtworkKind.triangle,
            area: shape.rect,
            argb: shape.argb,
            penSize: shape.width,
            isPlay: record,
            delayTime: delay,
            rotation: shape.rotation,
          );
        case BoardImage image:
          page.createArtwork(
            ArtworkKind.image,
            area: image.rect,
            argb: 0xFFFFFFFF,
            imageName: image.name,
            imageBytes: image.bytes,
            isPlay: record,
            delayTime: delay,
            rotation: image.rotation,
          );
      }
      if (record) clock += delay + item.durationMs;
    }
    if (record) {
      final trimmedDuration = trimEnd == null
          ? clock
          : math.max(0, trimEnd - trimStart);
      page.setPageDuration(math.max(trimmedDuration, clippedAudioMs));
    }
    final preview = await renderPng(scale: 2, crop: cropRect);
    final exported = await archive.export(
      cloudCopy: false,
      renderPreview: (_) async => preview,
    );
    return exported.bytes;
  }
}

/// Shared stroke painter used by the editor surface and the ZIP preview.
void paintBoardStrokes(Canvas canvas, List<BoardStroke> strokes) {
  final draft = BoardDraft();
  for (final stroke in strokes) {
    draft._paintStroke(canvas, stroke, Offset.zero);
  }
}
