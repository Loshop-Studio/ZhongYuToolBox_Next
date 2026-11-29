import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Tools shown in the left rail, mirroring the cloud-note editor.
enum NoteTool { touch, select, pen, eraser, insert, background }

enum PenKind { freehand, line, dashed, highlighter }

enum ShapeKind { rectangle, oval, triangle }

enum EraserMode { stroke, element }

enum InsertKind { image, text, rectangle, oval, triangle }

enum ElementKind { stroke, shape, text, image }

class BackgroundStyle {
  const BackgroundStyle({
    required this.name,
    required this.color,
    this.gridColor,
    this.gridSpace = 0,
    this.gridBothDirections = true,
  });

  final String name;
  final Color color;
  final Color? gridColor;
  final double gridSpace;
  final bool gridBothDirections;

  static const white = BackgroundStyle(name: '白色', color: Color(0xFFFFFFFF));
  static const black = BackgroundStyle(name: '黑色', color: Color(0xFF000000));
  static const darkBlue = BackgroundStyle(name: '深蓝', color: Color(0xFF1F3C88));
  static const darkGreen = BackgroundStyle(
    name: '深绿',
    color: Color(0xFF1F6B4A),
  );
  static const interweave = BackgroundStyle(
    name: '米色方格',
    color: Color(0xFFF6F0E9),
    gridColor: Color(0xFFB0AEAE),
    gridSpace: 64,
  );
  static const line = BackgroundStyle(
    name: '横线',
    color: Color(0xFFF6F0E8),
    gridColor: Color(0xFFB0AEAE),
    gridSpace: 64,
    gridBothDirections: false,
  );

  static const values = <BackgroundStyle>[
    white,
    black,
    darkBlue,
    darkGreen,
    interweave,
    line,
  ];
}

/// One drawable object on a page.
///
/// The class is intentionally mutable: the interaction layer updates points or
/// rectangles while dragging, then snapshots the page for undo.
class NoteElement {
  NoteElement._({required this.kind, required this.width, required this.color});

  factory NoteElement.stroke({
    required List<Offset> points,
    required double width,
    required Color color,
    bool dashed = false,
    bool highlighter = false,
    bool straight = false,
  }) {
    final element = NoteElement._(
      kind: ElementKind.stroke,
      width: width,
      color: color,
    );
    element.points = List<Offset>.of(points);
    element.dashed = dashed;
    element.highlighter = highlighter;
    element.straight = straight;
    return element;
  }

  factory NoteElement.shape({
    required ShapeKind shape,
    required Rect rect,
    required double width,
    required Color color,
  }) {
    final element = NoteElement._(
      kind: ElementKind.shape,
      width: width,
      color: color,
    );
    element.shape = shape;
    element.rect = rect;
    return element;
  }

  factory NoteElement.text({
    required Rect rect,
    required String text,
    required double fontSize,
    required Color color,
  }) {
    final element = NoteElement._(
      kind: ElementKind.text,
      width: fontSize,
      color: color,
    );
    element.rect = rect;
    element.text = text;
    element.fontSize = fontSize;
    return element;
  }

  factory NoteElement.image({
    required Rect rect,
    required Uint8List bytes,
    required ui.Image image,
  }) {
    final element = NoteElement._(
      kind: ElementKind.image,
      width: 0,
      color: const Color(0xFFFFFFFF),
    );
    element.rect = rect;
    element.imageBytes = bytes;
    element.image = image;
    return element;
  }

  final ElementKind kind;
  double width;
  Color color;

  List<Offset> points = const <Offset>[];
  Rect rect = Rect.zero;
  ShapeKind? shape;
  String? text;
  double fontSize = 40;
  Uint8List? imageBytes;
  ui.Image? image;
  bool dashed = false;
  bool highlighter = false;
  bool straight = false;

  /// Rotation in radians around [rotationCenter]. Strokes bake rotation into
  /// their points instead, so this is 0 for stroke elements.
  double rotation = 0;

  NoteElement copy() {
    final clone = NoteElement._(kind: kind, width: width, color: color)
      ..points = List<Offset>.of(points)
      ..rect = rect
      ..shape = shape
      ..text = text
      ..fontSize = fontSize
      ..imageBytes = imageBytes
      ..image = image
      ..dashed = dashed
      ..highlighter = highlighter
      ..straight = straight
      ..rotation = rotation;
    return clone;
  }

  Offset get rotationCenter =>
      kind == ElementKind.stroke ? bounds.center : rect.center;

  List<Offset> selectionCorners({double inflate = 0}) {
    final source = kind == ElementKind.stroke ? bounds : rect;
    final boundsRect = inflate == 0 ? source : source.inflate(inflate);
    final center = rotationCenter;
    final corners = <Offset>[
      boundsRect.topLeft,
      boundsRect.topRight,
      boundsRect.bottomRight,
      boundsRect.bottomLeft,
    ];
    return <Offset>[
      for (final corner in corners) _rotateAround(corner, center, rotation),
    ];
  }

  Offset rotationHandle({double distance = 38}) {
    final center = rotationCenter;
    final top = Offset(
      center.dx,
      (kind == ElementKind.stroke ? bounds : rect).top,
    );
    final rotatedTop = _rotateAround(top, center, rotation);
    final direction = Offset(math.sin(rotation), -math.cos(rotation));
    return rotatedTop + direction * distance;
  }

  void rotateBy(double delta, {Offset? center}) {
    if (delta == 0) return;
    if (kind == ElementKind.stroke) {
      final pivot = center ?? bounds.center;
      points = <Offset>[
        for (final point in points) _rotateAround(point, pivot, delta),
      ];
    } else {
      rotation = (rotation + delta) % (math.pi * 2);
    }
  }

  /// Maps a page-space point into the element's unrotated local space.
  Offset toLocal(Offset point) {
    if (rotation == 0) return point;
    return _rotateAround(point, rotationCenter, -rotation);
  }

  static Offset _rotateAround(Offset point, Offset center, double angle) {
    if (angle == 0) return point;
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    final dx = point.dx - center.dx;
    final dy = point.dy - center.dy;
    return Offset(
      center.dx + dx * cos - dy * sin,
      center.dy + dx * sin + dy * cos,
    );
  }

  Rect get bounds {
    if (kind == ElementKind.stroke) {
      if (points.isEmpty) return Rect.zero;
      var minX = points.first.dx;
      var minY = points.first.dy;
      var maxX = minX;
      var maxY = minY;
      for (final point in points.skip(1)) {
        minX = point.dx < minX ? point.dx : minX;
        minY = point.dy < minY ? point.dy : minY;
        maxX = point.dx > maxX ? point.dx : maxX;
        maxY = point.dy > maxY ? point.dy : maxY;
      }
      final inflate = width / 2 + 4;
      return Rect.fromLTRB(minX, minY, maxX, maxY).inflate(inflate);
    }
    return rect;
  }

  bool hitTest(Offset point, {double tolerance = 8}) {
    final target = toLocal(point);
    if (kind == ElementKind.stroke) {
      final radius = width / 2 + tolerance;
      for (var index = 1; index < points.length; index++) {
        if (_distanceToSegment(target, points[index - 1], points[index]) <=
            radius) {
          return true;
        }
      }
      return points.length == 1 && (target - points.first).distance <= radius;
    }
    if (kind == ElementKind.image || kind == ElementKind.text) {
      return rect.contains(target);
    }
    if (kind == ElementKind.shape) {
      if (rect.contains(target)) return true;
      return _distanceToRectEdge(target, rect) <= tolerance;
    }
    return false;
  }

  void translate(Offset delta) {
    if (kind == ElementKind.stroke) {
      points = points.map((point) => point + delta).toList();
    } else {
      rect = rect.shift(delta);
    }
  }

  static double _distanceToSegment(Offset point, Offset a, Offset b) {
    final ab = b - a;
    final lengthSquared = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lengthSquared == 0) return (point - a).distance;
    var t = ((point - a).dx * ab.dx + (point - a).dy * ab.dy) / lengthSquared;
    t = t.clamp(0.0, 1.0);
    final projection = Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
    return (point - projection).distance;
  }

  static double _distanceToRectEdge(Offset point, Rect rect) {
    final dx = (point.dx - rect.center.dx).abs() - rect.width / 2;
    final dy = (point.dy - rect.center.dy).abs() - rect.height / 2;
    return (Offset(dx, dy)).distance;
  }
}

class EditorPage {
  EditorPage({
    required this.id,
    this.width = 2200,
    this.height = 1389,
    this.background = BackgroundStyle.interweave,
    List<NoteElement>? elements,
  }) : elements = elements ?? <NoteElement>[];

  final String id;
  final int width;
  final int height;
  BackgroundStyle background;
  final List<NoteElement> elements;

  Size get size => Size(width.toDouble(), height.toDouble());

  EditorPage copy({bool keepId = false}) {
    return EditorPage(
      id: keepId ? id : 'page-${DateTime.now().microsecondsSinceEpoch}',
      width: width,
      height: height,
      background: background,
      elements: elements.map((element) => element.copy()).toList(),
    );
  }
}

class NoteEditorSnapshot {
  NoteEditorSnapshot({required this.pages, required this.activePage});

  final List<EditorPage> pages;
  final int activePage;

  static NoteEditorSnapshot capture(List<EditorPage> pages, int activePage) {
    return NoteEditorSnapshot(
      pages: pages.map((page) => page.copy(keepId: true)).toList(),
      activePage: activePage,
    );
  }
}
