import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'note_editor_models.dart';

/// Editor state: pages, active tool, in-progress gesture, selection and undo.
///
/// Rendering is stateless; all mutations go through this controller so undo,
/// selection and tool switching stay consistent.
class NoteEditorController extends ChangeNotifier {
  NoteEditorController({int pageWidth = 2200, int pageHeight = 1389})
    : _pageWidth = pageWidth,
      _pageHeight = pageHeight {
    pages.add(
      EditorPage(
        id: 'page-1',
        width: pageWidth,
        height: pageHeight,
        background: BackgroundStyle.interweave,
      ),
    );
  }

  static const List<double> penWidths = <double>[3, 8, 15];
  static const List<double> eraserWidths = <double>[24, 48, 96];
  static const List<Color> penColors = <Color>[
    Color(0xFF000000),
    Color(0xFFFFFFFF),
    Color(0xFFFF4931),
    Color(0xFFFFB82E),
    Color(0xFF40CA00),
    Color(0xFF3399FF),
    Color(0xFFB366FF),
    Color(0xFFFF55D1),
  ];

  final int _pageWidth;
  final int _pageHeight;

  final List<EditorPage> pages = <EditorPage>[];
  int _activePage = 0;

  NoteTool _tool = NoteTool.pen;
  PenKind _penKind = PenKind.freehand;
  int _penWidthIndex = 1;
  Color _penColor = penColors.first;
  EraserMode _eraserMode = EraserMode.stroke;
  int _eraserWidthIndex = 1;
  InsertKind _insertKind = InsertKind.image;

  NoteElement? _draft;
  NoteElement? _selected;
  Offset? _lastSelectPoint;
  EditorPage? _erasingPage;

  final List<NoteEditorSnapshot> _undo = <NoteEditorSnapshot>[];
  final List<NoteEditorSnapshot> _redo = <NoteEditorSnapshot>[];
  static const int _historyLimit = 60;

  int get activePageIndex => _activePage;
  EditorPage get activePage => pages[_activePage];
  int get pageWidth => _pageWidth;
  int get pageHeight => _pageHeight;

  NoteTool get tool => _tool;
  PenKind get penKind => _penKind;
  double get penWidth => penWidths[_penWidthIndex];
  int get penWidthIndex => _penWidthIndex;
  Color get penColor => _penColor;
  EraserMode get eraserMode => _eraserMode;
  double get eraserWidth => eraserWidths[_eraserWidthIndex];
  int get eraserWidthIndex => _eraserWidthIndex;
  InsertKind get insertKind => _insertKind;

  NoteElement? get draft => _draft;
  NoteElement? get selected => _selected;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void setTool(NoteTool value) {
    if (_tool == value) return;
    _tool = value;
    _draft = null;
    if (value != NoteTool.select) _selected = null;
    notifyListeners();
  }

  void setPenKind(PenKind value) {
    _penKind = value;
    notifyListeners();
  }

  void setPenWidthIndex(int value) {
    _penWidthIndex = value.clamp(0, penWidths.length - 1);
    notifyListeners();
  }

  void setPenColor(Color value) {
    _penColor = value;
    notifyListeners();
  }

  void setEraserMode(EraserMode value) {
    _eraserMode = value;
    notifyListeners();
  }

  void setEraserWidthIndex(int value) {
    _eraserWidthIndex = value.clamp(0, eraserWidths.length - 1);
    notifyListeners();
  }

  void setInsertKind(InsertKind value) {
    _insertKind = value;
    notifyListeners();
  }

  void setActivePage(int index) {
    if (index < 0 || index >= pages.length || index == _activePage) return;
    _activePage = index;
    _draft = null;
    _selected = null;
    notifyListeners();
  }

  /// Replaces the blank document with pages loaded from a native mdb note.
  void replacePages(List<EditorPage> loaded) {
    _resizeElement = null;
    _resizeCorner = null;
    if (loaded.isEmpty) return;
    pages
      ..clear()
      ..addAll(loaded);
    _activePage = 0;
    _draft = null;
    _selected = null;
    _undo.clear();
    _redo.clear();
    notifyListeners();
  }

  void _pushUndo() {
    _undo.add(NoteEditorSnapshot.capture(pages, _activePage));
    if (_undo.length > _historyLimit) _undo.removeAt(0);
    _redo.clear();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(NoteEditorSnapshot.capture(pages, _activePage));
    _restore(_undo.removeLast());
    notifyListeners();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(NoteEditorSnapshot.capture(pages, _activePage));
    _restore(_redo.removeLast());
    notifyListeners();
  }

  void _restore(NoteEditorSnapshot snapshot) {
    pages
      ..clear()
      ..addAll(snapshot.pages);
    _activePage = snapshot.activePage.clamp(0, pages.length - 1);
    _draft = null;
    _selected = null;
  }

  // ------------------------------------------------------------------ pen

  void beginStroke(Offset point) {
    _pushUndo();
    _draft = NoteElement.stroke(
      points: <Offset>[point],
      width: penWidth,
      color: penColor,
      dashed: _penKind == PenKind.dashed,
      highlighter: _penKind == PenKind.highlighter,
      straight: _penKind == PenKind.line || _penKind == PenKind.dashed,
    );
    notifyListeners();
  }

  void extendStroke(Offset point) {
    final draft = _draft;
    if (draft == null || draft.kind != ElementKind.stroke) return;
    if (draft.points.isNotEmpty && (draft.points.last - point).distance < 1.5) {
      return;
    }
    draft.points = <Offset>[...draft.points, point];
    notifyListeners();
  }

  void endStroke() {
    final draft = _draft;
    if (draft == null || draft.kind != ElementKind.stroke) return;
    if (_penKind == PenKind.line && draft.points.length > 2) {
      draft.points = <Offset>[draft.points.first, draft.points.last];
    }
    if (draft.points.isNotEmpty) activePage.elements.add(draft);
    _draft = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------- shape

  void beginShape(Offset point) {
    _pushUndo();
    _draft = NoteElement.shape(
      shape: switch (_insertKind) {
        InsertKind.oval => ShapeKind.oval,
        InsertKind.triangle => ShapeKind.triangle,
        _ => ShapeKind.rectangle,
      },
      rect: Rect.fromPoints(point, point),
      width: penWidth,
      color: penColor,
    );
    notifyListeners();
  }

  void updateShape(Offset point, Offset origin) {
    final draft = _draft;
    if (draft == null || draft.kind != ElementKind.shape) return;
    draft.rect = Rect.fromPoints(origin, point);
    notifyListeners();
  }

  void endShape() {
    final draft = _draft;
    if (draft == null || draft.kind != ElementKind.shape) return;
    if (draft.rect.width.abs() >= 4 || draft.rect.height.abs() >= 4) {
      activePage.elements.add(draft);
    }
    _draft = null;
    notifyListeners();
  }

  // ------------------------------------------------------------- selection

  bool selectAt(Offset point) {
    _selected = null;
    for (final element in activePage.elements.reversed) {
      if (element.hitTest(point)) {
        _selected = element;
        _lastSelectPoint = point;
        _pushUndo();
        notifyListeners();
        return true;
      }
    }
    notifyListeners();
    return false;
  }

  void dragSelection(Offset point) {
    final selected = _selected;
    final last = _lastSelectPoint;
    if (selected == null || last == null) return;
    selected.translate(point - last);
    _lastSelectPoint = point;
    notifyListeners();
  }

  NoteElement? _resizeElement;
  _ResizeCorner? _resizeCorner;
  Rect _resizeStartBounds = Rect.zero;
  List<Offset> _resizeStartPoints = const <Offset>[];
  NoteElement? _rotateElement;
  double _rotateStartAngle = 0;
  double _rotateLastDelta = 0;
  Offset _rotateCenter = Offset.zero;

  /// Starts resizing when [point] is near one of the four selection handles.
  bool beginResizeAt(Offset point, {double tolerance = 22}) {
    final selected = _selected;
    if (selected == null) return false;
    final corners = selected.selectionCorners(inflate: 6);
    final handles = <_ResizeCorner, Offset>{
      _ResizeCorner.topLeft: corners[0],
      _ResizeCorner.topRight: corners[1],
      _ResizeCorner.bottomRight: corners[2],
      _ResizeCorner.bottomLeft: corners[3],
    };
    for (final entry in handles.entries) {
      if ((point - entry.value).distance <= tolerance) {
        _pushUndo();
        _resizeElement = selected;
        _resizeCorner = entry.key;
        _resizeStartBounds = selected.kind == ElementKind.stroke
            ? selected.bounds
            : selected.rect;
        _resizeStartPoints = List<Offset>.of(selected.points);
        notifyListeners();
        return true;
      }
    }
    return false;
  }

  void resizeSelection(Offset point) {
    final element = _resizeElement;
    final corner = _resizeCorner;
    if (element == null || corner == null) return;
    final local = element.toLocal(point);
    final start = _resizeStartBounds;
    var left = start.left;
    var top = start.top;
    var right = start.right;
    var bottom = start.bottom;
    switch (corner) {
      case _ResizeCorner.topLeft:
        left = local.dx;
        top = local.dy;
      case _ResizeCorner.topRight:
        right = local.dx;
        top = local.dy;
      case _ResizeCorner.bottomLeft:
        left = local.dx;
        bottom = local.dy;
      case _ResizeCorner.bottomRight:
        right = local.dx;
        bottom = local.dy;
    }
    if (right - left < 24) {
      if (corner == _ResizeCorner.topLeft ||
          corner == _ResizeCorner.bottomLeft) {
        left = right - 24;
      } else {
        right = left + 24;
      }
    }
    if (bottom - top < 24) {
      if (corner == _ResizeCorner.topLeft || corner == _ResizeCorner.topRight) {
        top = bottom - 24;
      } else {
        bottom = top + 24;
      }
    }
    final target = Rect.fromLTRB(left, top, right, bottom);
    if (element.kind == ElementKind.stroke) {
      final startWidth = start.width == 0 ? 1 : start.width;
      final startHeight = start.height == 0 ? 1 : start.height;
      element.points = <Offset>[
        for (final point in _resizeStartPoints)
          Offset(
            target.left + (point.dx - start.left) / startWidth * target.width,
            target.top + (point.dy - start.top) / startHeight * target.height,
          ),
      ];
    } else {
      element.rect = target;
    }
    notifyListeners();
  }

  void endResize() {
    _resizeElement = null;
    _resizeCorner = null;
    notifyListeners();
  }

  bool beginRotateAt(Offset point, {double tolerance = 24}) {
    final selected = _selected;
    if (selected == null) return false;
    if ((point - selected.rotationHandle()).distance > tolerance) return false;
    _pushUndo();
    _rotateElement = selected;
    _rotateCenter = selected.rotationCenter;
    _rotateStartAngle = _angleOf(point, _rotateCenter);
    _rotateLastDelta = 0;
    notifyListeners();
    return true;
  }

  void rotateSelection(Offset point) {
    final element = _rotateElement;
    if (element == null) return;
    final angle = _angleOf(point, _rotateCenter);
    final delta = angle - _rotateStartAngle;
    element.rotateBy(delta - _rotateLastDelta, center: _rotateCenter);
    _rotateLastDelta = delta;
    notifyListeners();
  }

  void endRotate() {
    _rotateElement = null;
    _rotateLastDelta = 0;
    notifyListeners();
  }

  static double _angleOf(Offset point, Offset center) {
    return math.atan2(point.dy - center.dy, point.dx - center.dx);
  }

  void endSelection() {
    _lastSelectPoint = null;
    _resizeElement = null;
    _resizeCorner = null;
    _rotateElement = null;
    notifyListeners();
  }

  void deleteSelected() {
    final selected = _selected;
    if (selected == null) return;
    _pushUndo();
    activePage.elements.remove(selected);
    _selected = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------- eraser

  void beginErase(Offset point) {
    _pushUndo();
    _erasingPage = activePage;
    eraseAt(point);
  }

  void eraseAt(Offset point) {
    final page = _erasingPage ?? activePage;
    final radius = eraserWidth / 2;
    final removed = <NoteElement>[];
    if (_eraserMode == EraserMode.element) {
      for (final element in page.elements.reversed) {
        if (element.hitTest(point, tolerance: radius)) {
          removed.add(element);
          break;
        }
      }
    } else {
      for (final element in page.elements.reversed) {
        if (element.kind == ElementKind.stroke) {
          if (element.hitTest(point, tolerance: radius)) removed.add(element);
        } else if (element.bounds.inflate(radius).contains(point)) {
          removed.add(element);
        }
      }
    }
    if (removed.isEmpty) return;
    page.elements.removeWhere(removed.contains);
    notifyListeners();
  }

  void endErase() {
    _erasingPage = null;
  }

  // ---------------------------------------------------------------- inserts

  void addText(String text, Offset at) {
    final content = text.trim();
    if (content.isEmpty) return;
    _pushUndo();
    const fontSize = 40.0;
    final painter = TextPainter(
      text: TextSpan(
        text: content,
        style: const TextStyle(fontSize: fontSize, height: 1.35),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 1200);
    final rect = Rect.fromLTWH(
      at.dx,
      at.dy,
      painter.width + 8,
      painter.height + 8,
    );
    painter.dispose();
    activePage.elements.add(
      NoteElement.text(
        rect: rect,
        text: content,
        fontSize: fontSize,
        color: penColor,
      ),
    );
    notifyListeners();
  }

  void addImage(Uint8List bytes, ui.Image image) {
    _pushUndo();
    final pageSize = activePage.size;
    final maxWidth = pageSize.width * 0.7;
    final maxHeight = pageSize.height * 0.7;
    final ratio = image.width / image.height;
    var width = maxWidth;
    var height = width / ratio;
    if (height > maxHeight) {
      height = maxHeight;
      width = height * ratio;
    }
    final rect = Rect.fromCenter(
      center: pageSize.center(Offset.zero),
      width: width,
      height: height,
    );
    activePage.elements.add(
      NoteElement.image(rect: rect, bytes: bytes, image: image),
    );
    notifyListeners();
  }

  void clearPage() {
    if (activePage.elements.isEmpty) return;
    _pushUndo();
    activePage.elements.clear();
    _selected = null;
    notifyListeners();
  }

  void setBackground(BackgroundStyle style) {
    if (activePage.background == style) return;
    _pushUndo();
    activePage.background = style;
    notifyListeners();
  }

  // ------------------------------------------------------------------ pages

  void addPage() {
    _pushUndo();
    pages.add(
      EditorPage(
        id: 'page-${DateTime.now().microsecondsSinceEpoch}',
        width: _pageWidth,
        height: _pageHeight,
        background: activePage.background,
      ),
    );
    _activePage = pages.length - 1;
    _selected = null;
    notifyListeners();
  }

  void copyActivePage() {
    _pushUndo();
    final copy = activePage.copy();
    pages.insert(_activePage + 1, copy);
    _activePage++;
    _selected = null;
    notifyListeners();
  }

  void deleteActivePage() {
    if (pages.length <= 1) return;
    _pushUndo();
    pages.removeAt(_activePage);
    if (_activePage >= pages.length) _activePage = pages.length - 1;
    _selected = null;
    notifyListeners();
  }
}

enum _ResizeCorner { topLeft, topRight, bottomLeft, bottomRight }
