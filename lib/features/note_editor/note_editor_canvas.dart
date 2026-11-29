import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'note_editor_controller.dart';
import 'note_editor_models.dart';
import 'note_editor_painter.dart';

/// Zoomable page canvas. Touch tool pans/zooms; pen, eraser, select and shape
/// tools hit-test in page coordinates.
class NoteEditorCanvas extends StatefulWidget {
  const NoteEditorCanvas({
    super.key,
    required this.controller,
    required this.onRequestText,
    required this.onRequestImage,
  });

  final NoteEditorController controller;
  final ValueChanged<Offset> onRequestText;
  final VoidCallback onRequestImage;

  @override
  State<NoteEditorCanvas> createState() => NoteEditorCanvasState();
}

class NoteEditorCanvasState extends State<NoteEditorCanvas> {
  double _scale = 1;
  Offset _offset = Offset.zero;
  String? _fittedPageId;
  Size _viewport = Size.zero;

  double _gestureStartScale = 1;
  Offset _gestureFocalPage = Offset.zero;
  Offset _shapeOrigin = Offset.zero;
  bool _resizing = false;
  bool _rotating = false;

  EditorPage get _page => widget.controller.activePage;

  Offset _toPage(Offset local) => (local - _offset) / _scale;

  Offset _clampToPage(Offset point) {
    return Offset(
      point.dx.clamp(0.0, _page.width.toDouble()),
      point.dy.clamp(0.0, _page.height.toDouble()),
    );
  }

  void _fit(Size viewport, {bool force = false}) {
    if (!force && _fittedPageId == _page.id && _viewport == viewport) {
      return;
    }
    _viewport = viewport;
    _fittedPageId = _page.id;
    final availableWidth = math.max(viewport.width - 150, 80);
    final availableHeight = math.max(viewport.height - 90, 80);
    final scale = math.min(
      availableWidth / _page.width,
      availableHeight / _page.height,
    );
    _scale = scale.clamp(0.05, 4);
    _offset = Offset(
      (viewport.width - _page.width * _scale) / 2,
      (viewport.height - _page.height * _scale) / 2 + 8,
    );
  }

  void zoomIn() =>
      _zoomAround(Offset(_viewport.width / 2, _viewport.height / 2), 1.25);
  void zoomOut() =>
      _zoomAround(Offset(_viewport.width / 2, _viewport.height / 2), 0.8);
  void resetZoom() {
    if (_viewport == Size.zero) return;
    setState(() => _fit(_viewport, force: true));
  }

  void _zoomAround(Offset anchor, double factor) {
    final before = _toPage(anchor);
    final next = (_scale * factor).clamp(0.05, 5.0);
    setState(() {
      _scale = next;
      _offset = anchor - before * next;
    });
  }

  void _handleScaleStart(ScaleStartDetails details) {
    _gestureStartScale = _scale;
    _gestureFocalPage = _toPage(details.localFocalPoint);
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    final nextScale = (_gestureStartScale * details.scale).clamp(0.05, 5.0);
    setState(() {
      _scale = nextScale;
      _offset = details.localFocalPoint - _gestureFocalPage * nextScale;
    });
  }

  void _handlePanStart(DragStartDetails details) {
    final point = _clampToPage(_toPage(details.localPosition));
    switch (widget.controller.tool) {
      case NoteTool.pen:
        widget.controller.beginStroke(point);
      case NoteTool.eraser:
        widget.controller.beginErase(point);
      case NoteTool.insert:
        if (widget.controller.insertKind == InsertKind.text) return;
        if (widget.controller.insertKind == InsertKind.image) return;
        _shapeOrigin = point;
        widget.controller.beginShape(point);
      case NoteTool.select:
        _rotating = widget.controller.beginRotateAt(point);
        if (!_rotating) {
          _resizing = widget.controller.beginResizeAt(point);
        }
        if (!_rotating && !_resizing) widget.controller.selectAt(point);
      case NoteTool.touch:
      case NoteTool.background:
        break;
    }
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    final point = _clampToPage(_toPage(details.localPosition));
    switch (widget.controller.tool) {
      case NoteTool.pen:
        widget.controller.extendStroke(point);
      case NoteTool.eraser:
        widget.controller.eraseAt(point);
      case NoteTool.insert:
        if (widget.controller.insertKind == InsertKind.text ||
            widget.controller.insertKind == InsertKind.image) {
          return;
        }
        widget.controller.updateShape(point, _shapeOrigin);
      case NoteTool.select:
        if (_rotating) {
          widget.controller.rotateSelection(point);
        } else if (_resizing) {
          widget.controller.resizeSelection(point);
        } else {
          widget.controller.dragSelection(point);
        }
      case NoteTool.touch:
      case NoteTool.background:
        break;
    }
  }

  void _handlePanEnd(DragEndDetails details) {
    switch (widget.controller.tool) {
      case NoteTool.pen:
        widget.controller.endStroke();
      case NoteTool.eraser:
        widget.controller.endErase();
      case NoteTool.insert:
        widget.controller.endShape();
      case NoteTool.select:
        if (_rotating) {
          widget.controller.endRotate();
          _rotating = false;
        } else if (_resizing) {
          widget.controller.endResize();
          _resizing = false;
        } else {
          widget.controller.endSelection();
        }
      case NoteTool.touch:
      case NoteTool.background:
        break;
    }
  }

  void _handleTapDown(TapDownDetails details) {
    if (widget.controller.tool != NoteTool.insert) return;
    switch (widget.controller.insertKind) {
      case InsertKind.text:
        final point = _clampToPage(_toPage(details.localPosition));
        widget.onRequestText(point);
      case InsertKind.image:
        widget.onRequestImage();
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        _fit(viewport);
        final controller = widget.controller;
        final painter = NotePagePainter(
          page: page,
          selected: controller.selected,
          draft: controller.draft,
        );
        final pageView = SizedBox(
          width: page.width.toDouble(),
          height: page.height.toDouble(),
          child: RepaintBoundary(
            child: CustomPaint(painter: painter, size: page.size),
          ),
        );
        final content = Transform(
          alignment: Alignment.topLeft,
          transform: Matrix4.identity()
            ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
            ..scaleByDouble(_scale, _scale, 1, 1),
          child: pageView,
        );

        final gesture = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _handleTapDown,
          onPanStart: controller.tool == NoteTool.touch
              ? null
              : _handlePanStart,
          onPanUpdate: controller.tool == NoteTool.touch
              ? null
              : _handlePanUpdate,
          onPanEnd: controller.tool == NoteTool.touch ? null : _handlePanEnd,
          onScaleStart: controller.tool == NoteTool.touch
              ? _handleScaleStart
              : null,
          onScaleUpdate: controller.tool == NoteTool.touch
              ? _handleScaleUpdate
              : null,
          child: const SizedBox.expand(),
        );

        return Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              _zoomAround(
                event.localPosition,
                event.scrollDelta.dy > 0 ? 0.9 : 1.1,
              );
            }
          },
          child: MouseRegion(
            cursor: switch (controller.tool) {
              NoteTool.pen => SystemMouseCursors.precise,
              NoteTool.eraser => SystemMouseCursors.precise,
              NoteTool.select => SystemMouseCursors.click,
              NoteTool.touch => SystemMouseCursors.grab,
              _ => SystemMouseCursors.basic,
            },
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(left: 0, top: 0, child: content),
                  Positioned.fill(child: gesture),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
