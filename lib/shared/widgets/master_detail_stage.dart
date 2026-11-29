import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_motion.dart';

/// 桌面端「列表 → 详情」双栏舞台。
///
/// 学习页（专栏 → 文章列表 → 文章预览）与优客畅学（课程 → 章节 → 章节内容）
/// 共用同一套交互：
/// - 左栏是内容源，右栏是二级列表；未选内容源时右栏显示 [listPane] 自己的占位；
/// - 二级列表选中条目后，[listPane] 滑到左栏并收缩为左栏宽度，右栏挂载
///   [detailPane]；此时左栏带返回按钮（由调用方在 [listPane] 里自行渲染）；
/// - 中间分界线可鼠标拖动，左右栏宽度实时变化。
class MasterDetailStage extends StatefulWidget {
  const MasterDetailStage({
    super.key,
    required this.sourcePane,
    required this.listPane,
    this.detailPane,
    this.initialSplit = 0.5,
    this.onSplitChanged,
  });

  /// 左栏：内容源列表。
  final Widget sourcePane;

  /// 二级列表；没有选中内容源时由它自己显示占位。
  final Widget listPane;

  /// 右栏详情；为空表示还没选中二级条目。
  final Widget? detailPane;

  /// 左栏初始占比（0..1）。
  final double initialSplit;
  final ValueChanged<double>? onSplitChanged;

  @override
  State<MasterDetailStage> createState() => _MasterDetailStageState();
}

class _MasterDetailStageState extends State<MasterDetailStage> {
  static const double _minLeftPane = 300;
  static const double _minRightPane = 360;

  late double _split;
  bool _resizing = false;
  bool _dividerHovered = false;

  @override
  void initState() {
    super.initState();
    _split = widget.initialSplit.clamp(0.2, 0.8);
  }

  double _minLeftFor(double width) => math.min(_minLeftPane, width * 0.35);

  double _minRightFor(double width) => math.min(_minRightPane, width * 0.35);

  double _effectivePaneWidth(double width) {
    if (width <= 0) return 0;
    return (width * _split)
        .clamp(_minLeftFor(width), width - _minRightFor(width))
        .toDouble();
  }

  Duration get _paneAnimationDuration =>
      _resizing ? Duration.zero : AppMotion.spatialDefaultDuration;

  void _startResize() {
    if (_resizing) return;
    setState(() => _resizing = true);
  }

  void _resizeBy(double delta, double width) {
    if (width <= 0) return;
    final minLeft = _minLeftFor(width);
    final maxLeft = width - _minRightFor(width);
    final next = (_effectivePaneWidth(width) + delta)
        .clamp(minLeft, maxLeft)
        .toDouble();
    final fraction = next / width;
    if ((fraction - _split).abs() < 0.0001) return;
    setState(() => _split = fraction);
    widget.onSplitChanged?.call(_split);
  }

  void _endResize() {
    if (!_resizing) return;
    setState(() => _resizing = false);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final paneWidth = _effectivePaneWidth(constraints.maxWidth);
        final rightPaneWidth = constraints.maxWidth - paneWidth;
        final detailOpen = widget.detailPane != null;
        final scheme = Theme.of(context).colorScheme;
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedPositioned(
                duration: _paneAnimationDuration,
                curve: AppMotion.spatialDefaultCurve,
                left: detailOpen ? -paneWidth : 0,
                top: 0,
                bottom: 0,
                width: paneWidth,
                child: ExcludeFocus(
                  excluding: detailOpen,
                  child: widget.sourcePane,
                ),
              ),
              // 二级列表在右栏时占满右栏宽度，左移后收缩为左栏宽度。
              AnimatedPositioned(
                duration: _paneAnimationDuration,
                curve: AppMotion.spatialDefaultCurve,
                left: detailOpen ? 0 : paneWidth,
                top: 0,
                bottom: 0,
                width: detailOpen ? paneWidth : rightPaneWidth,
                child: widget.listPane,
              ),
              if (detailOpen)
                Positioned(
                  left: paneWidth,
                  top: 0,
                  right: 0,
                  bottom: 0,
                  child: widget.detailPane!,
                ),
              // 分界线兼拖动手柄：悬停高亮，按住可左右拖动自定义两栏宽度。
              Positioned(
                left: paneWidth - 5,
                top: 0,
                bottom: 0,
                width: 10,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeColumn,
                  onEnter: (_) {
                    if (!_dividerHovered) {
                      setState(() => _dividerHovered = true);
                    }
                  },
                  onExit: (_) {
                    if (_dividerHovered) {
                      setState(() => _dividerHovered = false);
                    }
                  },
                  child: GestureDetector(
                    key: const Key('master-detail-divider'),
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) => _startResize(),
                    onHorizontalDragUpdate: (details) =>
                        _resizeBy(details.delta.dx, constraints.maxWidth),
                    onHorizontalDragEnd: (_) => _endResize(),
                    onHorizontalDragCancel: _endResize,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          width: (_dividerHovered || _resizing) ? 2 : 1,
                          color: (_dividerHovered || _resizing)
                              ? scheme.primary.withValues(alpha: 0.55)
                              : scheme.outlineVariant.withValues(alpha: 0.45),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
