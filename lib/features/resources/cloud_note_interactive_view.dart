import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/util/file_saver.dart';
import 'cloud_note_local_document.dart';
import 'cloud_note_page_metadata.dart';
import 'cloud_note_renderer.dart';
import 'cloud_note_snapshot.dart';
import 'cloud_note_source.dart';
import 'cloud_note_text_font.dart';

/// Interactive vector preview for one local cloud-note page.
///
/// Desktop: wheel / shift+wheel / right-drag pans, ctrl+wheel zooms, left click
/// selects a text box or image, right click on an image opens a save menu.
/// Touch: two-finger pan/pinch zooms, long press opens copy/save actions.
class CloudNoteInteractiveView extends StatefulWidget {
  const CloudNoteInteractiveView({
    super.key,
    required this.snapshot,
    required this.page,
    required this.images,
    this.sourceResolver,
    this.metadata,
    this.background = Colors.white,
    this.textFont,
  });

  final CloudNoteSnapshot snapshot;
  final CloudNoteLocalPage page;
  final Map<String, ui.Image> images;
  final CloudNoteSourceResolver? sourceResolver;
  final CloudNotePageMetadata? metadata;
  final Color background;
  final CloudNoteTextFont? textFont;

  @override
  State<CloudNoteInteractiveView> createState() =>
      _CloudNoteInteractiveViewState();
}

class _CloudNoteInteractiveViewState extends State<CloudNoteInteractiveView> {
  double _scale = 1;
  Offset _offset = Offset.zero;
  Size _viewport = Size.zero;
  Size _pageSize = const Size(2200, 1389);
  bool _fitted = false;

  CloudNoteGraph? _selected;

  bool _rightPressed = false;
  Offset _rightLast = Offset.zero;
  Offset _rightDown = Offset.zero;
  bool _rightMoved = false;

  double _scaleStartScale = 1;
  Offset _scaleStartFocalPage = Offset.zero;

  double get _minScale => 0.15;
  double get _maxScale => 8;

  @override
  void initState() {
    super.initState();
    _pageSize = cloudNoteIntrinsicSize(
      snapshot: widget.snapshot,
      metadata: widget.metadata,
    );
  }

  @override
  void didUpdateWidget(covariant CloudNoteInteractiveView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.snapshot, widget.snapshot) ||
        oldWidget.metadata != widget.metadata) {
      _pageSize = cloudNoteIntrinsicSize(
        snapshot: widget.snapshot,
        metadata: widget.metadata,
      );
      _fitted = false;
      _selected = null;
    }
  }

  void _fit(Size viewport) {
    _viewport = viewport;
    final usableWidth = math.max(viewport.width - 24, 40);
    final usableHeight = math.max(viewport.height - 24, 40);
    final scale = math.min(
      usableWidth / _pageSize.width,
      usableHeight / _pageSize.height,
    );
    _scale = scale.clamp(_minScale, _maxScale);
    _offset = Offset(
      (viewport.width - _pageSize.width * _scale) / 2,
      (viewport.height - _pageSize.height * _scale) / 2,
    );
    _fitted = true;
  }

  Offset _toPage(Offset local) => (local - _offset) / _scale;

  void _zoomAround(Offset focal, double factor) {
    final next = (_scale * factor).clamp(_minScale, _maxScale);
    if (next == _scale) return;
    final page = _toPage(focal);
    setState(() {
      _scale = next;
      _offset = focal - page * next;
    });
  }

  void _panBy(Offset delta) {
    setState(() => _offset += delta);
  }

  bool _isSelectable(CloudNoteGraph graph) =>
      graph.graphEnum == 5 || graph.graphEnum == 2;

  Offset _applyMatrix(CloudNoteGraph graph, Offset point) {
    final matrix = graph.matrix;
    if (matrix == null) return point;
    return Offset(
      matrix.scaleX * point.dx + matrix.skewX * point.dy + matrix.transX,
      matrix.skewY * point.dx + matrix.scaleY * point.dy + matrix.transY,
    );
  }

  Rect? _localRect(CloudNoteGraph graph) {
    final rect = graph.outRect;
    if (rect != null &&
        (rect.right - rect.left).abs() > 0.5 &&
        (rect.bottom - rect.top).abs() > 0.5) {
      return Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom);
    }
    final matrix = graph.matrix;
    final left = matrix?.transX ?? 0.0;
    final top = matrix?.transY ?? 0.0;
    if (graph.graphEnum == 5) {
      final textSize = (graph.paint?.textSize ?? 16).clamp(8.0, 400.0);
      final content = _textOf(graph) ?? '';
      final width = math.max(60.0, content.runes.length * textSize * 0.65);
      return Rect.fromLTWH(left, top, width, textSize * 1.5);
    }
    if (graph.graphEnum == 2) {
      final source = _sourceOf(graph);
      if (source is CloudNoteFileSource && source.fileInfo.isNotEmpty) {
        final info = source.fileInfo.first;
        if (info.width > 0 && info.height > 0) {
          return Rect.fromLTWH(
            left,
            top,
            info.width.toDouble(),
            info.height.toDouble(),
          );
        }
      }
    }
    return null;
  }

  List<Offset> _pageCorners(CloudNoteGraph graph) {
    final rect = _localRect(graph);
    if (rect == null) return const <Offset>[];
    return <Offset>[
      _applyMatrix(graph, rect.topLeft),
      _applyMatrix(graph, rect.topRight),
      _applyMatrix(graph, rect.bottomRight),
      _applyMatrix(graph, rect.bottomLeft),
    ];
  }

  CloudNoteGraph? _hitTest(Offset local) {
    final point = _toPage(local);
    CloudNoteGraph? found;
    bool visit(CloudNoteGraph node) {
      for (final child in node.childGraph.reversed) {
        if (visit(child)) return true;
      }
      if (!_isSelectable(node)) return false;
      final corners = _pageCorners(node);
      if (corners.isEmpty) return false;
      final path = Path()..addPolygon(corners, true);
      if (path.contains(point)) {
        found = node;
        return true;
      }
      return false;
    }

    final root = widget.snapshot.graphSnapshot;
    if (root != null) visit(root);
    return found;
  }

  String? _textOf(CloudNoteGraph graph) {
    if (graph.content != null && graph.content!.isNotEmpty) {
      return graph.content;
    }
    final source = _sourceOf(graph);
    if (source is CloudNoteTextSource && source.textInfo.isNotEmpty) {
      return source.textInfo.first.content;
    }
    return null;
  }

  String? _imageNameOf(CloudNoteGraph graph) {
    if (graph.filePath != null && graph.filePath!.isNotEmpty) {
      return graph.filePath;
    }
    final source = _sourceOf(graph);
    if (source is CloudNoteFileSource && source.fileInfo.isNotEmpty) {
      return source.fileInfo.first.name;
    }
    return null;
  }

  CloudNoteSource? _sourceOf(CloudNoteGraph graph) {
    final name = graph.sourceFileName;
    if (name == null || name.isEmpty) return null;
    return widget.sourceResolver?.call(name, graph.sourceId);
  }

  Future<void> _copyText(CloudNoteGraph graph) async {
    final text = _textOf(graph);
    if (text == null || text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('已复制文本')));
  }

  Future<void> _saveImage(CloudNoteGraph graph) async {
    final name = _imageNameOf(graph);
    if (name == null || name.isEmpty) return;
    Uint8List? bytes;
    final versionDir = widget.page.versionDirectory;
    final file = File(
      '${versionDir.path}${Platform.pathSeparator}res'
      '${Platform.pathSeparator}image${Platform.pathSeparator}$name',
    );
    if (await file.exists()) {
      bytes = await file.readAsBytes();
    } else {
      final image = widget.images[name];
      if (image != null) {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        bytes = data?.buffer.asUint8List();
      }
    }
    if (bytes == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('找不到图片文件')));
      return;
    }
    final path = await FileSaver.save('云笔记图片-$name', bytes);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(path == null ? '已取消保存' : '图片已保存：$path')),
    );
  }

  void _showActions(CloudNoteGraph graph, Offset? position) {
    final isText = graph.graphEnum == 5;
    if (isText) {
      _copyText(graph);
      return;
    }
    final overlay = Overlay.of(context).context.findRenderObject();
    if (overlay is! RenderBox || position == null) {
      _showMobileActions(graph);
      return;
    }
    showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(position.dx, position.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: const <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'save',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.download_outlined),
            title: Text('保存图片'),
          ),
        ),
      ],
    ).then((value) {
      if (value == 'save') _saveImage(graph);
    });
  }

  void _showMobileActions(CloudNoteGraph graph) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final isText = graph.graphEnum == 5;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isText)
                ListTile(
                  leading: const Icon(Icons.copy_all_outlined),
                  title: const Text('复制文本'),
                  onTap: () {
                    Navigator.of(context).pop();
                    _copyText(graph);
                  },
                ),
              if (!isText)
                ListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('保存图片'),
                  onTap: () {
                    Navigator.of(context).pop();
                    _saveImage(graph);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.fit_screen_outlined),
                title: const Text('适应页面'),
                onTap: () {
                  Navigator.of(context).pop();
                  setState(() => _fitted = false);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _copySelected() {
    final selected = _selected;
    if (selected != null && selected.graphEnum == 5) _copyText(selected);
  }

  void _clearSelected() {
    if (_selected == null) return;
    setState(() => _selected = null);
  }

  void _selectAt(Offset local) {
    final graph = _hitTest(local);
    setState(() => _selected = graph);
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (event.buttons & kSecondaryButton == 0) return;
    _rightPressed = true;
    _rightMoved = false;
    _rightLast = event.localPosition;
    _rightDown = event.localPosition;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (!_rightPressed) return;
    final delta = event.localPosition - _rightLast;
    _rightLast = event.localPosition;
    if ((event.localPosition - _rightDown).distance > 3) _rightMoved = true;
    _panBy(delta);
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (!_rightPressed) return;
    _rightPressed = false;
    if (!_rightMoved) {
      final graph = _hitTest(event.localPosition);
      if (graph != null) {
        setState(() => _selected = graph);
        _showActions(graph, event.localPosition);
      }
    }
  }

  void _handleSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isMetaPressed) {
      final factor = math.exp(-event.scrollDelta.dy / 320);
      _zoomAround(event.localPosition, factor);
      return;
    }
    if (keyboard.isShiftPressed) {
      _panBy(Offset(-event.scrollDelta.dy, 0));
    } else {
      _panBy(Offset(-event.scrollDelta.dx, -event.scrollDelta.dy));
    }
  }

  void _handleScaleStart(ScaleStartDetails details) {
    _scaleStartScale = _scale;
    _scaleStartFocalPage = _toPage(details.localFocalPoint);
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    final next = (_scaleStartScale * details.scale).clamp(_minScale, _maxScale);
    setState(() {
      _scale = next;
      _offset = details.localFocalPoint - _scaleStartFocalPage * next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        if (!_fitted || _viewport != viewport) _fit(viewport);
        final painter = CloudNoteSnapshotPainter.forFont(
          widget.textFont ?? CloudNoteTextFonts.current,
          snapshot: widget.snapshot,
          images: widget.images,
          sourceResolver: widget.sourceResolver,
          metadata: widget.metadata,
          background: widget.background,
        );
        final selection = _selected;
        final selectionRect = selection == null ? null : _screenRect(selection);
        return Focus(
          autofocus: true,
          child: CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.keyC, control: true):
                  _copySelected,
              const SingleActivator(LogicalKeyboardKey.escape): _clearSelected,
            },
            child: ClipRect(
              child: Listener(
                onPointerDown: _handlePointerDown,
                onPointerMove: _handlePointerMove,
                onPointerUp: _handlePointerUp,
                onPointerSignal: _handleSignal,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) => _selectAt(details.localPosition),
                  onLongPressStart: (details) {
                    final graph = _hitTest(details.localPosition);
                    if (graph == null) return;
                    setState(() => _selected = graph);
                    _showMobileActions(graph);
                  },
                  onScaleStart: _handleScaleStart,
                  onScaleUpdate: _handleScaleUpdate,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ColoredBox(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerLowest,
                        ),
                      ),
                      Positioned(
                        left: _offset.dx,
                        top: _offset.dy,
                        child: Transform.scale(
                          scale: _scale,
                          alignment: Alignment.topLeft,
                          child: SizedBox(
                            width: _pageSize.width,
                            height: _pageSize.height,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: painter,
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                                if (selection != null)
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: CustomPaint(
                                        painter: _SelectionPainter(
                                          _pageCorners(selection),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (selection != null && selectionRect != null)
                        _buildToolbar(context, selection, selectionRect),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Rect? _screenRect(CloudNoteGraph graph) {
    final corners = _pageCorners(graph);
    if (corners.isEmpty) return null;
    var left = corners.first.dx;
    var top = corners.first.dy;
    var right = left;
    var bottom = top;
    for (final corner in corners.skip(1)) {
      left = math.min(left, corner.dx);
      top = math.min(top, corner.dy);
      right = math.max(right, corner.dx);
      bottom = math.max(bottom, corner.dy);
    }
    return Rect.fromLTRB(
      _offset.dx + left * _scale,
      _offset.dy + top * _scale,
      _offset.dx + right * _scale,
      _offset.dy + bottom * _scale,
    );
  }

  Widget _buildToolbar(
    BuildContext context,
    CloudNoteGraph graph,
    Rect screenRect,
  ) {
    final isText = graph.graphEnum == 5;
    final left = screenRect.left
        .clamp(8.0, math.max(8.0, _viewport.width - 180))
        .toDouble();
    final top = math.max(8.0, screenRect.top - 48);
    return Positioned(
      left: left,
      top: top,
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(8),
        color: Theme.of(context).colorScheme.surface,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton.icon(
              onPressed: () => isText ? _copyText(graph) : _saveImage(graph),
              icon: Icon(
                isText ? Icons.copy_all_outlined : Icons.download_outlined,
                size: 18,
              ),
              label: Text(isText ? '复制' : '保存'),
            ),
            IconButton(
              tooltip: '取消选中',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => setState(() => _selected = null),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectionPainter extends CustomPainter {
  _SelectionPainter(this.corners);

  final List<Offset> corners;

  @override
  void paint(Canvas canvas, Size size) {
    if (corners.length < 3) return;
    final path = Path()..addPolygon(corners, true);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF2196F3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    final handle = Paint()..color = const Color(0xFF2196F3);
    for (final corner in corners) {
      canvas.drawCircle(corner, 7, handle);
      canvas.drawCircle(
        corner,
        7,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SelectionPainter oldDelegate) =>
      oldDelegate.corners != corners;
}

class CloudNoteInteractivePageView extends StatefulWidget {
  const CloudNoteInteractivePageView({super.key, required this.page});

  final CloudNoteLocalPage page;

  @override
  State<CloudNoteInteractivePageView> createState() =>
      _CloudNoteInteractivePageViewState();
}

class _CloudNoteInteractivePageViewState
    extends State<CloudNoteInteractivePageView> {
  late Future<
    ({CloudNoteLocalPageContent content, Map<String, ui.Image> images})
  >
  _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant CloudNoteInteractivePageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.directory.path != widget.page.directory.path) {
      _future = _load();
    }
  }

  Future<({CloudNoteLocalPageContent content, Map<String, ui.Image> images})>
  _load() async {
    await CloudNoteTextFonts.ensureLoaded();
    final content = await loadCloudNoteLocalPageContent(widget.page);
    final snapshot = content.snapshot;
    final images = snapshot == null || !content.canRenderVector
        ? <String, ui.Image>{}
        : await loadCloudNotePageImages(
            snapshot: snapshot,
            page: widget.page,
            sourceResolver: content.sourceResolver,
          );
    return (content: content, images: images);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<
      ({CloudNoteLocalPageContent content, Map<String, ui.Image> images})
    >(
      future: _future,
      builder: (context, state) {
        if (state.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = state.data;
        final content = data?.content;
        if (content != null &&
            content.snapshot != null &&
            content.canRenderVector) {
          return CloudNoteInteractiveView(
            snapshot: content.snapshot!,
            page: widget.page,
            images: data!.images,
            sourceResolver: content.sourceResolver,
            metadata: content.metadata,
          );
        }
        return CloudNoteLocalPagePreview(page: widget.page);
      },
    );
  }
}
