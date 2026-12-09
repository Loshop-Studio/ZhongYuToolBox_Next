import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/widgets/md3e_shapes.dart';

/// OOBE 里的 M3E 形状零件：全部建立在 [md3eScallopedPath] 的「曲奇 / 花」
/// 形状族上，靠缓慢旋转 + 轻微呼吸体现出 M3E 的「形状会动」。
///
/// 系统开启「移除动画」时一律停在静止帧（和 [Md3eExpressiveBackdrop] 一致）。

/// 步骤指示器：走过的步骤是小圆点，当前步骤是一枚缓慢旋转的扇贝花形。
class OobeShapeProgress extends StatefulWidget {
  const OobeShapeProgress({
    super.key,
    required this.index,
    required this.count,
  });

  final int index;
  final int count;

  @override
  State<OobeShapeProgress> createState() => _OobeShapeProgressState();
}

class _OobeShapeProgressState extends State<OobeShapeProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void initState() {
    super.initState();
    _controller.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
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
    return RepaintBoundary(
      child: SizedBox(
        height: 34,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _ProgressPainter(
              scheme: scheme,
              index: widget.index,
              count: widget.count,
              progress: _controller.value,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _ProgressPainter extends CustomPainter {
  const _ProgressPainter({
    required this.scheme,
    required this.index,
    required this.count,
    required this.progress,
  });

  final ColorScheme scheme;
  final int index;
  final int count;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final cycle = progress * math.pi * 2;
    final slot = size.width / count;
    final midY = size.height / 2;

    for (var i = 0; i < count; i++) {
      final center = Offset(slot * (i + 0.5), midY);
      if (i == index) {
        // 当前步骤：扇贝花形，缓慢旋转 + 呼吸。
        final breath = 1 + 0.08 * math.sin(cycle * 2);
        canvas.drawPath(
          md3eScallopedPath(
            center: center,
            radius: 9 * breath,
            lobes: 7,
            amplitude: 0.2,
            rotation: cycle * 0.5,
          ),
          Paint()
            ..style = PaintingStyle.fill
            ..color = scheme.primary,
        );
      } else if (i < index) {
        canvas.drawCircle(
          center,
          3.6,
          Paint()
            ..style = PaintingStyle.fill
            ..color = scheme.primary.withValues(alpha: 0.75),
        );
      } else {
        canvas.drawCircle(
          center,
          3.6,
          Paint()
            ..style = PaintingStyle.fill
            ..color = scheme.surfaceContainerHighest,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ProgressPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.index != index ||
      oldDelegate.scheme != scheme;
}

/// 步骤小徽标：一枚缓慢旋转的扇贝花形 + 居中图标。
class OobeShapeBadge extends StatefulWidget {
  const OobeShapeBadge({super.key, required this.icon, this.size = 52});

  final IconData icon;
  final double size;

  @override
  State<OobeShapeBadge> createState() => _OobeShapeBadgeState();
}

class _OobeShapeBadgeState extends State<OobeShapeBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 20),
  );

  @override
  void initState() {
    super.initState();
    _controller.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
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
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) => Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.square(widget.size),
                painter: _BadgePainter(
                  scheme: scheme,
                  progress: _controller.value,
                ),
              ),
              Icon(
                widget.icon,
                size: widget.size * 0.42,
                color: scheme.onPrimaryContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgePainter extends CustomPainter {
  const _BadgePainter({required this.scheme, required this.progress});

  final ColorScheme scheme;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final cycle = progress * math.pi * 2;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 * 0.94;
    final breath = 1 + 0.035 * math.sin(cycle * 2);

    canvas.drawPath(
      md3eScallopedPath(
        center: center,
        radius: radius * breath,
        lobes: 11,
        amplitude: 0.085,
        rotation: cycle * 0.25,
      ),
      Paint()
        ..style = PaintingStyle.fill
        ..color = scheme.primaryContainer,
    );


  }

  @override
  bool shouldRepaint(_BadgePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.scheme != scheme;
}

/// 页面角落的氛围形状：一片大扇贝形从画面外探进来，缓慢旋转。
class OobeAmbientShape extends StatefulWidget {
  const OobeAmbientShape({
    super.key,
    required this.diameter,
    this.opacity = 0.5,
  });

  final double diameter;
  final double opacity;

  @override
  State<OobeAmbientShape> createState() => _OobeAmbientShapeState();
}

class _OobeAmbientShapeState extends State<OobeAmbientShape>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 48),
  );

  @override
  void initState() {
    super.initState();
    _controller.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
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
    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.diameter,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              painter: _AmbientPainter(
                scheme: scheme,
                progress: _controller.value,
                opacity: widget.opacity,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  const _AmbientPainter({
    required this.scheme,
    required this.progress,
    required this.opacity,
  });

  final ColorScheme scheme;
  final double progress;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final cycle = progress * math.pi * 2;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 * 0.98;
    canvas.drawPath(
      md3eScallopedPath(
        center: center,
        radius: radius,
        lobes: 12,
        amplitude: 0.07,
        rotation: cycle * 0.15,
      ),
      Paint()
        ..style = PaintingStyle.fill
        ..color = scheme.primaryContainer.withValues(alpha: opacity),
    );
  }

  @override
  bool shouldRepaint(_AmbientPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.opacity != opacity ||
      oldDelegate.scheme != scheme;
}
