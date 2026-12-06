import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 下载 / 上传等「正在传输」场景统一使用的波形进度指示器。
///
/// 造型取自 Material 3 Expressive 的 wavy progress indicator：
/// - 轨道是一整圈浅色圆环，进度段是一条带正弦起伏的粗描边；
/// - [value] 非空时从 12 点顺时针填充，轨道在进度段两端各让出一小段
///   间隙，端点都是圆头；
/// - [value] 为空时是不确定进度：一段波形弧带轻微呼吸地绕圈旋转，
///   波形本身也会沿弧线流动。
///
/// 颜色默认完全跟随 [ColorScheme]（primary + primary 的浅色轨道），
/// 换主题色、切深色模式都不用额外适配；深色底上可以显式传 [color]。
class TbCircularProgress extends StatefulWidget {
  const TbCircularProgress({
    super.key,
    this.value,
    this.size = 56,
    this.strokeWidth,
    this.color,
    this.trackColor,
    this.showPercentage = false,
    this.percentageStyle,
    this.semanticsLabel,
  });

  /// 0..1 的确定进度；为空表示不确定进度。
  final double? value;

  /// 外接正方形边长，见 [strokeWidth] 的默认比例。
  final double size;

  /// 描边宽度，默认取 [size] 的 11%。
  final double? strokeWidth;

  /// 进度段颜色，默认 [ColorScheme.primary]。
  final Color? color;

  /// 轨道颜色，默认 [color] 的 18% 透明版本。
  final Color? trackColor;

  /// 是否在圆环中心显示百分比（仅确定进度可用）。
  final bool showPercentage;

  /// 中心百分比的文字样式；默认跟随主题并按 [size] 缩放。
  final TextStyle? percentageStyle;

  /// 无障碍描述，默认「加载中」。
  final String? semanticsLabel;

  @override
  State<TbCircularProgress> createState() => _TbCircularProgressState();
}

class _TbCircularProgressState extends State<TbCircularProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant TbCircularProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _syncAnimation();
  }

  void _syncAnimation() {
    // 进度反馈本身就是「还在动」的信息，所以即使系统开了减少动态效果，
    // 不确定进度也保持旋转（Material 的进度指示器同样是这么做的）。
    if (widget.value == null) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = widget.color ?? scheme.primary;
    final trackColor = widget.trackColor ?? color.withValues(alpha: 0.18);
    final strokeWidth = widget.strokeWidth ?? math.max(2.0, widget.size * 0.11);

    final value = widget.value;
    final percentText = value == null
        ? null
        : '${(value.clamp(0.0, 1.0) * 100).round()}%';
    final showPercentage =
        percentText != null && widget.showPercentage && widget.size >= 30;
    final percentageStyle =
        widget.percentageStyle ??
        theme.textTheme.labelLarge?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: (widget.size * 0.22).clamp(10.0, 16.0),
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        );

    final Widget ring;
    if (value == null) {
      ring = AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _TbCircularProgressPainter(
            value: null,
            color: color,
            trackColor: trackColor,
            strokeWidth: strokeWidth,
            spin: _controller.value,
            phase: _controller.value * math.pi * 2,
          ),
        ),
      );
    } else {
      // 确定进度用 Tween 追目标值：上传回调再密，圆环和百分比也是连续
      // 爬升，不会一截一截地瞬跳。
      ring = TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        builder: (context, animated, _) => CustomPaint(
          painter: _TbCircularProgressPainter(
            value: animated,
            color: color,
            trackColor: trackColor,
            strokeWidth: strokeWidth,
            spin: 0,
            phase: 0,
          ),
          child: showPercentage
              ? Center(
                  child: ExcludeSemantics(
                    child: Text(
                      '${(animated * 100).round()}%',
                      style: percentageStyle,
                    ),
                  ),
                )
              : null,
        ),
      );
    }

    return Semantics(
      label: widget.semanticsLabel ?? '加载中',
      value: percentText,
      child: SizedBox.square(
        dimension: widget.size,
        child: RepaintBoundary(child: ring),
      ),
    );
  }
}

class _TbCircularProgressPainter extends CustomPainter {
  const _TbCircularProgressPainter({
    required this.value,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
    required this.spin,
    required this.phase,
  });

  final double? value;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  /// 0..1 的循环位置，只用于不确定进度。
  final double spin;

  /// 波形的相位，只用于不确定进度。
  final double phase;

  static const double _twoPi = math.pi * 2;
  static const double _top = -math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    // 小尺寸（按钮里的 16~18px 转圈）收小振幅、拉长波长，否则会糊成一
    // 圈小锯齿；大尺寸按设计稿的密度走。
    final compact = size.shortestSide < 26;
    final amplitude = strokeWidth * (compact ? 0.16 : 0.30);
    final wavelength = strokeWidth * (compact ? 3.6 : 2.4);
    final radius = size.shortestSide / 2 - strokeWidth / 2 - amplitude;
    if (radius <= 0) return;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final trackRect = Rect.fromCircle(center: center, radius: radius);
    // 轨道在进度段两端各留一点空隙，圆头才不会和进度段粘在一起。
    final gap = math.min(_twoPi * 0.08, strokeWidth * 1.1 / radius);

    final value = this.value;
    if (value != null) {
      final progress = value.clamp(0.0, 1.0);
      final activeSweep = _twoPi * progress;
      if (progress < 1) {
        final trackSweep = _twoPi - activeSweep - gap * 2;
        if (trackSweep > 0) {
          canvas.drawArc(
            trackRect,
            _top + activeSweep + gap,
            trackSweep,
            false,
            trackPaint,
          );
        }
      }
      if (progress > 0) {
        canvas.drawPath(
          _wavyArcPath(
            center: center,
            radius: radius,
            startAngle: _top,
            sweepAngle: activeSweep,
            amplitude: amplitude,
            wavelength: wavelength,
            phase: 0,
          ),
          activePaint,
        );
      }
      return;
    }

    // 不确定进度：整圈轨道 + 一段带呼吸的波形弧绕圈旋转。
    canvas.drawCircle(center, radius, trackPaint);
    final sweep = _twoPi * (0.44 + 0.10 * math.sin(phase));
    canvas.drawPath(
      _wavyArcPath(
        center: center,
        radius: radius,
        startAngle: _top + spin * _twoPi,
        sweepAngle: sweep,
        amplitude: amplitude,
        wavelength: wavelength,
        phase: phase * 2.2,
      ),
      activePaint,
    );
  }

  /// 沿圆弧采样出一条带正弦起伏的中心线。
  ///
  /// 波动按「弧长 / 波长」计算，所以不管进度多长，一个完整圆都会出现
  /// 同样密度的波峰。
  Path _wavyArcPath({
    required Offset center,
    required double radius,
    required double startAngle,
    required double sweepAngle,
    required double amplitude,
    required double wavelength,
    required double phase,
  }) {
    final path = Path();
    final arcLength = sweepAngle.abs() * radius;
    final steps = math.max(24, (arcLength / 1.6).ceil());
    final waves = wavelength <= 0 ? 0.0 : arcLength / wavelength;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final angle = startAngle + sweepAngle * t;
      final r =
          radius +
          (waves == 0 ? 0.0 : amplitude * math.sin(_twoPi * waves * t + phase));
      final point = Offset(
        center.dx + r * math.cos(angle),
        center.dy + r * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path;
  }

  @override
  bool shouldRepaint(_TbCircularProgressPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.spin != spin ||
      oldDelegate.phase != phase;
}

/// 线性进度条：胶囊轨道 + 胶囊进度段，轨道末端带一个小圆点（M3E 的
/// stop indicator）。
///
/// [value] 为空时是不确定进度：一段短胶囊在轨道里来回滑动。
class TbLinearProgress extends StatefulWidget {
  const TbLinearProgress({
    super.key,
    this.value,
    this.height = 6,
    this.color,
    this.trackColor,
    this.showStopIndicator = true,
  });

  /// 0..1 的确定进度；为空表示不确定进度。
  final double? value;

  /// 进度条高度，也决定圆角半径。
  final double height;

  /// 进度段颜色，默认 [ColorScheme.primary]。
  final Color? color;

  /// 轨道颜色，默认 [color] 的 18% 透明版本。
  final Color? trackColor;

  /// 是否在轨道末端画 stop indicator。
  final bool showStopIndicator;

  @override
  State<TbLinearProgress> createState() => _TbLinearProgressState();
}

class _TbLinearProgressState extends State<TbLinearProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant TbLinearProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _syncAnimation();
  }

  void _syncAnimation() {
    // 同圆形指示器：不确定进度保持滑动，给用户「任务还在进行」的反馈。
    if (widget.value == null) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = widget.color ?? scheme.primary;
    final trackColor = widget.trackColor ?? color.withValues(alpha: 0.18);
    final value = widget.value;
    final Widget bar;
    if (value == null) {
      bar = AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          size: Size(double.infinity, widget.height),
          painter: _TbLinearProgressPainter(
            value: null,
            color: color,
            trackColor: trackColor,
            height: widget.height,
            showStopIndicator: widget.showStopIndicator,
            position: _controller.value,
          ),
        ),
      );
    } else {
      bar = TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        builder: (context, animated, _) => CustomPaint(
          size: Size(double.infinity, widget.height),
          painter: _TbLinearProgressPainter(
            value: animated,
            color: color,
            trackColor: trackColor,
            height: widget.height,
            showStopIndicator: widget.showStopIndicator,
            position: 0,
          ),
        ),
      );
    }
    return Semantics(
      label: '加载中',
      value: value == null ? null : '${(value.clamp(0.0, 1.0) * 100).round()}%',
      child: RepaintBoundary(child: bar),
    );
  }
}

class _TbLinearProgressPainter extends CustomPainter {
  const _TbLinearProgressPainter({
    required this.value,
    required this.color,
    required this.trackColor,
    required this.height,
    required this.showStopIndicator,
    required this.position,
  });

  final double? value;
  final Color color;
  final Color trackColor;
  final double height;
  final bool showStopIndicator;
  final double position;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final radius = Radius.circular(size.height / 2);
    final track = RRect.fromRectAndRadius(Offset.zero & size, radius);
    final trackPaint = Paint()..color = trackColor;
    final activePaint = Paint()..color = color;

    final value = this.value;
    if (value == null) {
      canvas.drawRRect(track, trackPaint);
      final barWidth = size.width * 0.34;
      final left = (size.width + barWidth) * position - barWidth;
      canvas.save();
      canvas.clipRRect(track);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, 0, barWidth, size.height),
          radius,
        ),
        activePaint,
      );
      canvas.restore();
      return;
    }

    final progress = value.clamp(0.0, 1.0);
    final activeWidth = size.width * progress;
    // 和圆形指示器一样，进度段与轨道之间留一点空隙。
    final gap = size.height * 1.1;
    if (progress > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, activeWidth, size.height),
          radius,
        ),
        activePaint,
      );
    }
    if (progress < 1) {
      final trackLeft = math.min(size.width, activeWidth + gap);
      final trackWidth = size.width - trackLeft;
      if (trackWidth > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(trackLeft, 0, trackWidth, size.height),
            radius,
          ),
          trackPaint,
        );
      }
    }
    if (showStopIndicator &&
        progress > 0 &&
        progress < 1 &&
        size.width > size.height * 4) {
      canvas.drawCircle(
        Offset(size.width - size.height * 0.6, size.height / 2),
        math.max(1.1, size.height * 0.11),
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(_TbLinearProgressPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.height != height ||
      oldDelegate.showStopIndicator != showStopIndicator ||
      oldDelegate.position != position;
}

/// 下载 / 上传对话框里的统一内容：波形圆环 + 说明文字 + 可选细节。
///
/// 确定进度时百分比显示在圆环中心；不确定进度时只转圆环。
class TbProgressView extends StatelessWidget {
  const TbProgressView({
    super.key,
    required this.label,
    this.value,
    this.detail,
    this.size = 68,
    this.color,
  });

  /// 主说明，例如「正在上传图片…」。
  final String label;

  /// 0..1 的确定进度；为空表示不确定进度。
  final double? value;

  /// 次说明，例如「第 2/5 张」「1.2/3.4 MB」。
  final String? detail;

  /// 圆环尺寸。
  final double size;

  /// 圆环颜色，默认跟随主题。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TbCircularProgress(
          value: value,
          size: size,
          color: color,
          showPercentage: value != null,
          semanticsLabel: label,
        ),
        const SizedBox(height: 16),
        Text(
          label,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
        if (detail != null && detail!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            detail!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
