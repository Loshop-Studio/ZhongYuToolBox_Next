import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/network/api_exception.dart';
import '../../shared/widgets/common.dart';

/// 答题画板：手写后导出白底 PNG，交给习题页上传。
///
/// 只用最基础的画笔 / 撤销 / 清空，避免把笔记编辑器的复杂交互带进来。
class QuizAnswerBoardPage extends StatefulWidget {
  const QuizAnswerBoardPage({super.key});

  @override
  State<QuizAnswerBoardPage> createState() => _QuizAnswerBoardPageState();
}

class _QuizAnswerBoardPageState extends State<QuizAnswerBoardPage> {
  final GlobalKey _canvasKey = GlobalKey();
  final List<_BoardStroke> _strokes = <_BoardStroke>[];
  _BoardStroke? _activeStroke;
  bool _exporting = false;

  static const double _penWidth = 3.0;

  void _startStroke(Offset point) {
    setState(() {
      _activeStroke = _BoardStroke(points: <Offset>[point]);
    });
  }

  void _extendStroke(Offset point) {
    final stroke = _activeStroke;
    if (stroke == null) return;
    if (stroke.points.isNotEmpty &&
        (point - stroke.points.last).distance < 0.6) {
      return;
    }
    setState(() => stroke.points.add(point));
  }

  void _endStroke() {
    final stroke = _activeStroke;
    if (stroke == null) return;
    setState(() {
      _strokes.add(stroke);
      _activeStroke = null;
    });
  }

  void _undo() {
    if (_strokes.isEmpty) return;
    setState(() => _strokes.removeLast());
  }

  void _clear() {
    if (_strokes.isEmpty && _activeStroke == null) return;
    setState(() {
      _strokes.clear();
      _activeStroke = null;
    });
  }

  Future<void> _export() async {
    if (_exporting) return;
    if (_strokes.isEmpty && _activeStroke == null) {
      showToast(context, '请先在画板上书写答案');
      return;
    }
    setState(() => _exporting = true);
    try {
      final boundary =
          _canvasKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) throw ApiException('画板尚未准备好');
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw ApiException('导出画板失败');
      if (!mounted) return;
      Navigator.of(
        context,
      ).pop(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('画板作答'),
        actions: [
          IconButton(
            tooltip: '撤销',
            onPressed: _strokes.isEmpty ? null : _undo,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: '清空',
            onPressed: _strokes.isEmpty ? null : _clear,
            icon: const Icon(Icons.delete_outline),
          ),
          TextButton(
            onPressed: _exporting ? null : _export,
            child: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('完成'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: Row(
              children: [
                Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '在下方白板上作答，完成后会以图片形式提交',
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: RepaintBoundary(
                    key: _canvasKey,
                    child: ColoredBox(
                      color: Colors.white,
                      child: GestureDetector(
                        key: const ValueKey<String>('quiz-answer-board'),
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (details) =>
                            _startStroke(details.localPosition),
                        onPanUpdate: (details) =>
                            _extendStroke(details.localPosition),
                        onPanEnd: (_) => _endStroke(),
                        onPanCancel: _endStroke,
                        child: SizedBox.expand(
                          child: CustomPaint(
                            painter: _BoardPainter(
                              strokes: _strokes,
                              active: _activeStroke,
                              penWidth: _penWidth,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BoardStroke {
  _BoardStroke({required this.points});

  final List<Offset> points;
}

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.strokes,
    required this.active,
    required this.penWidth,
  });

  final List<_BoardStroke> strokes;
  final _BoardStroke? active;
  final double penWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = penWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final all = <_BoardStroke>[...strokes, ?active];
    for (final stroke in all) {
      final points = stroke.points;
      if (points.isEmpty) continue;
      if (points.length == 1) {
        canvas.drawCircle(
          points.first,
          penWidth / 2,
          paint..style = PaintingStyle.fill,
        );
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        final previous = points[i - 1];
        final current = points[i];
        final middle = Offset(
          (previous.dx + current.dx) / 2,
          (previous.dy + current.dy) / 2,
        );
        path.quadraticBezierTo(previous.dx, previous.dy, middle.dx, middle.dy);
      }
      path.lineTo(points.last.dx, points.last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BoardPainter oldDelegate) => true;
}
