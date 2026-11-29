import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'note_editor_models.dart';

/// Paints one editor page at page coordinates (used by the canvas, page
/// thumbnails and PNG export).
class NotePagePainter extends CustomPainter {
  NotePagePainter({
    required this.page,
    this.selected,
    this.draft,
    this.showSelection = true,
  });

  final EditorPage page;
  final NoteElement? selected;
  final NoteElement? draft;
  final bool showSelection;

  static const Color selectionColor = Color(0xFF2196F3);

  @override
  void paint(Canvas canvas, Size size) {
    final pageRect = Offset.zero & page.size;
    canvas.drawRect(pageRect, Paint()..color = page.background.color);
    _paintGrid(canvas, pageRect, page.background);
    for (final element in page.elements) {
      _paintElement(canvas, element);
    }
    if (draft != null) _paintElement(canvas, draft!);
    if (showSelection && selected != null) {
      _paintSelection(canvas, selected!);
    }
  }

  void _paintGrid(Canvas canvas, Rect bounds, BackgroundStyle background) {
    final color = background.gridColor;
    final space = background.gridSpace;
    if (color == null || space <= 0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final path = Path();
    for (var y = 0.0; y <= bounds.height; y += space) {
      path.moveTo(0, y);
      path.lineTo(bounds.width, y);
    }
    if (background.gridBothDirections) {
      for (var x = 0.0; x <= bounds.width; x += space) {
        path.moveTo(x, 0);
        path.lineTo(x, bounds.height);
      }
    }
    canvas.drawPath(path, paint);
  }

  void _paintElement(Canvas canvas, NoteElement element) {
    final rotated = element.rotation != 0 && element.kind != ElementKind.stroke;
    if (rotated) {
      final center = element.rect.center;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(element.rotation);
      canvas.translate(-center.dx, -center.dy);
    }
    switch (element.kind) {
      case ElementKind.stroke:
        _paintStroke(canvas, element);
      case ElementKind.shape:
        _paintShape(canvas, element);
      case ElementKind.text:
        _paintText(canvas, element);
      case ElementKind.image:
        _paintImage(canvas, element);
    }
    if (rotated) canvas.restore();
  }

  void _paintStroke(Canvas canvas, NoteElement element) {
    final points = element.points;
    if (points.isEmpty) return;
    final paint = Paint()
      ..color = element.highlighter
          ? element.color.withValues(alpha: 0.35)
          : element.color
      ..strokeWidth = element.highlighter ? element.width * 2.5 : element.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (points.length == 1) {
      canvas.drawCircle(
        points.first,
        paint.strokeWidth / 2,
        paint..style = PaintingStyle.fill,
      );
      return;
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    var previous = points.first;
    if (element.straight) {
      for (final point in points.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
    } else {
      for (var index = 1; index < points.length; index++) {
        final point = points[index];
        final midpoint = Offset(
          (previous.dx + point.dx) / 2,
          (previous.dy + point.dy) / 2,
        );
        path.quadraticBezierTo(
          previous.dx,
          previous.dy,
          midpoint.dx,
          midpoint.dy,
        );
        previous = point;
      }
      path.lineTo(previous.dx, previous.dy);
    }
    if (element.dashed) {
      canvas.drawPath(_dashed(path), paint);
    } else {
      canvas.drawPath(path, paint);
    }
  }

  void _paintShape(Canvas canvas, NoteElement element) {
    final rect = element.rect;
    final path = Path();
    switch (element.shape) {
      case ShapeKind.oval:
        path.addOval(rect);
      case ShapeKind.triangle:
        path
          ..moveTo(rect.center.dx, rect.top)
          ..lineTo(rect.right, rect.bottom)
          ..lineTo(rect.left, rect.bottom)
          ..close();
      case ShapeKind.rectangle:
      case null:
        path.addRect(rect);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = element.color
        ..strokeWidth = element.width
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
  }

  void _paintText(Canvas canvas, NoteElement element) {
    final text = element.text;
    if (text == null || text.isEmpty) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: element.color,
          fontSize: element.fontSize,
          height: 1.35,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(element.rect.width - 8, 10));
    painter.paint(canvas, element.rect.topLeft + const Offset(4, 4));
    painter.dispose();
  }

  void _paintImage(Canvas canvas, NoteElement element) {
    final image = element.image;
    if (image == null) return;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      element.rect,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  void _paintSelection(Canvas canvas, NoteElement element) {
    final corners = element.selectionCorners(inflate: 6);
    final paint = Paint()
      ..color = selectionColor
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke;
    canvas.drawPath(_dashedPolygon(corners), paint);
    final handle = Paint()..color = selectionColor;
    const radius = 7.0;
    for (final point in corners) {
      canvas.drawCircle(point, radius, handle);
      canvas.drawCircle(
        point,
        radius,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }
    final rotationHandle = element.rotationHandle();
    final topMidpoint = Offset(
      (corners[0].dx + corners[1].dx) / 2,
      (corners[0].dy + corners[1].dy) / 2,
    );
    canvas.drawLine(
      topMidpoint,
      rotationHandle,
      Paint()
        ..color = selectionColor
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(rotationHandle, radius, handle);
    canvas.drawCircle(
      rotationHandle,
      radius,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  Path _dashed(Path source, {double on = 24, double off = 16}) {
    final dashed = Path();
    for (final metric in source.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + on, metric.length);
        dashed.addPath(metric.extractPath(distance, end), Offset.zero);
        distance = end + off;
      }
    }
    return dashed;
  }

  Path _dashedPolygon(List<Offset> corners) {
    final path = Path()..addPolygon(corners, true);
    return _dashed(path, on: 10, off: 8);
  }

  @override
  bool shouldRepaint(covariant NotePagePainter oldDelegate) {
    // Pages are mutated in place (elements list / element points), so there is
    // no cheap immutable revision to compare. Repainting a page is inexpensive.
    return true;
  }
}

/// Renders one page to an image (used by PNG export).
Future<ui.Image> renderNotePage(
  EditorPage page, {
  double pixelRatio = 1,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.scale(pixelRatio);
  NotePagePainter(page: page).paint(canvas, page.size);
  final picture = recorder.endRecording();
  return picture.toImage(
    (page.width * pixelRatio).round(),
    (page.height * pixelRatio).round(),
  );
}
