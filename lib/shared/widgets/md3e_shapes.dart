import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Material 3 Expressive 的形状语言：形状本身是可变的「动画主体」。
///
/// M3E 的形状库里最有辨识度的一族是「曲奇 / 花」——把所有角都做成圆润的
/// 扇贝（scallop），再让形状缓慢旋转、轻微呼吸。这里用极坐标
/// `r(θ) = R · (1 + a·cos(nθ))` 直接把这一族画出来：
/// - `n`（[lobes]）控制有几瓣，12 瓣最接近官方那枚「曲奇」；
/// - `a`（[amplitude]）控制扇贝起伏，0.05~0.09 之间最像 M3E，再大就变成
///   星形了。

/// 计算扇贝形路径。
///
/// [rotation] 转的是整个形状（花瓣相对形状不变），单位弧度。
Path md3eScallopedPath({
  required Offset center,
  required double radius,
  int lobes = 12,
  double amplitude = 0.06,
  double rotation = 0,
  int steps = 220,
}) {
  final path = Path();
  for (var i = 0; i <= steps; i++) {
    final angle = i / steps * math.pi * 2;
    final r = radius * (1 + amplitude * math.cos(lobes * angle));
    final point = Offset(
      center.dx + r * math.cos(angle + rotation),
      center.dy + r * math.sin(angle + rotation),
    );
    if (i == 0) {
      path.moveTo(point.dx, point.dy);
    } else {
      path.lineTo(point.dx, point.dy);
    }
  }
  path.close();
  return path;
}

/// 关于页顶部的 M3E 形状家族底纹：大扇贝花形 + 叠层扇贝 + 圆形 / 胶囊。
///
/// 颜色全部取自当前 [ColorScheme] 的容器色阶，所以换主题色时整块底纹跟着走；
/// 动效只有一个常驻的低速旋转 + 呼吸，系统开启「移除动画」时停在静止帧。
class Md3eExpressiveBackdrop extends StatefulWidget {
  const Md3eExpressiveBackdrop({
    super.key,
    this.diameter = 250,
    this.animate = true,
  });

  final double diameter;
  final bool animate;

  @override
  State<Md3eExpressiveBackdrop> createState() => _Md3eExpressiveBackdropState();
}

class _Md3eExpressiveBackdropState extends State<Md3eExpressiveBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 36),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 系统开启「移除动画」时停住，避免无意义的常驻动画。
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.stop();
      _controller.value = 0;
    } else if (widget.animate && !_controller.isAnimating) {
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
        dimension: widget.diameter,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _Md3eBackdropPainter(
              scheme: scheme,
              progress: _controller.value,
            ),
          ),
        ),
      ),
    );
  }
}

class _Md3eBackdropPainter extends CustomPainter {
  const _Md3eBackdropPainter({required this.scheme, required this.progress});

  final ColorScheme scheme;

  /// 0..1 的循环进度，一个循环 36 秒。
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final cycle = progress * math.pi * 2;

    // 外层：12 瓣大曲奇，缓慢正向旋转并轻微呼吸。
    final breath = 1 + 0.018 * math.sin(cycle * 2);
    final outerRadius = radius * 0.96 * breath;
    final outer = Paint()
      ..style = PaintingStyle.fill
      ..color = scheme.primaryContainer;
    canvas.drawPath(
      md3eScallopedPath(
        center: center,
        radius: outerRadius,
        lobes: 12,
        amplitude: 0.055,
        rotation: cycle * 0.25,
      ),
      outer,
    );

    // 中层：9 瓣小曲奇，反向旋转，偏左上露出一圈扇贝边。
    final mid = Paint()
      ..style = PaintingStyle.fill
      ..color = scheme.secondaryContainer.withValues(alpha: 0.9);
    canvas.drawPath(
      md3eScallopedPath(
        center: center.translate(-radius * 0.26, -radius * 0.22),
        radius: radius * 0.4,
        lobes: 9,
        amplitude: 0.09,
        rotation: -cycle * 0.4,
      ),
      mid,
    );

    // 右下：一枚胶囊，跟着循环轻微摆动。
    final pillColor = scheme.tertiaryContainer.withValues(alpha: 0.92);
    canvas.save();
    canvas.translate(center.dx + radius * 0.34, center.dy + radius * 0.34);
    canvas.rotate(-0.55 + 0.1 * math.sin(cycle));
    final pillRect = Rect.fromCenter(
      center: Offset.zero,
      width: radius * 0.62,
      height: radius * 0.3,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pillRect, Radius.circular(radius * 0.15)),
      Paint()
        ..style = PaintingStyle.fill
        ..color = pillColor,
    );
    canvas.restore();

    // 右上：一枚实心圆，给画面一个视觉重量。
    canvas.drawCircle(
      center.translate(radius * 0.34, -radius * 0.3),
      radius * 0.15,
      Paint()
        ..style = PaintingStyle.fill
        ..color = scheme.primary.withValues(alpha: 0.28),
    );

    // 左下：一枚小圆，和右上呼应。
    canvas.drawCircle(
      center.translate(-radius * 0.32, radius * 0.32),
      radius * 0.1,
      Paint()
        ..style = PaintingStyle.fill
        ..color = scheme.onPrimaryContainer.withValues(alpha: 0.18),
    );
  }

  @override
  bool shouldRepaint(_Md3eBackdropPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.scheme != scheme;
}

/// TB 的 logo 徽标：primary 色圆角方块 + 白色字形，外圈一圈 surface 描边，
/// 让它在彩色底纹上像一张贴纸那样浮起来。
///
/// 字形来自 `assets/icon/logo_mark.png`（从正式图标里抠出的透明字形），
/// 因此可以直接用任意前景色着色，跟着主题走。
class Md3eLogoBadge extends StatelessWidget {
  const Md3eLogoBadge({super.key, this.size = 112});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = size * 0.29;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: scheme.surface, width: size * 0.055),
      ),
      child: Center(
        child: SizedBox(
          width: size * 0.58,
          height: size * 0.58,
          child: Image.asset(
            'assets/icon/logo_mark.png',
            fit: BoxFit.contain,
            color: scheme.onPrimary,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ),
    );
  }
}
