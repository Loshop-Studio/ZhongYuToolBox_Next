import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Material 3 Expressive 弹簧运动令牌。
///
/// M3E 把运动分成两类：
/// - 空间（spatial）：位置、尺寸、旋转，允许轻微回弹（damping ratio < 1）；
/// - 效果（effects）：颜色、透明度，临界阻尼、不回弹。
///
/// 数值采用 M3E 公开的弹簧参数（mass = 1，damping ratio + stiffness）。
/// 对于只能接受 `duration + curve` 的 API（如 [AnimatedSize]、
/// [PageController]），使用 [spatialDefaultCurve] 这类“按弹簧采样出的
/// 曲线”替代：M3 规范允许在没有中断/手势的动效中用曲线模拟弹簧。
class AppMotion {
  AppMotion._();

  /// 空间弹簧：快。
  static final SpringDescription spatialFast =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 800, ratio: 0.6);

  /// 空间弹簧：默认。
  static final SpringDescription spatialDefault =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 380, ratio: 0.8);

  /// 空间弹簧：慢。
  static final SpringDescription spatialSlow =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 200, ratio: 0.8);

  /// 效果弹簧：快（临界阻尼）。
  static final SpringDescription effectsFast =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 3800);

  /// 效果弹簧：默认（临界阻尼）。
  static final SpringDescription effectsDefault =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 1600);

  /// 效果弹簧：慢（临界阻尼）。
  static final SpringDescription effectsSlow =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 800);

  static final _SpringCurve _spatialDefaultCurve = _SpringCurve(spatialDefault);
  static final _SpringCurve _spatialDefaultOvershootCurve = _SpringCurve(
    spatialDefault,
    clampOutput: false,
  );
  static final _SpringCurve _effectsDefaultCurve = _SpringCurve(effectsDefault);

  /// 默认空间弹簧的曲线版（输出钳制在 0..1，适合尺寸/滚动）。
  static final Curve spatialDefaultCurve = _spatialDefaultCurve;

  /// 默认空间弹簧的曲线版（允许回弹超过 1，适合旋转/位移）。
  static final Curve spatialDefaultOvershootCurve =
      _spatialDefaultOvershootCurve;

  /// 默认效果弹簧的曲线版（临界阻尼，适合透明度/颜色）。
  static final Curve effectsDefaultCurve = _effectsDefaultCurve;

  /// [spatialDefaultCurve] 对应的完整时长（弹簧收敛所需时间）。
  static final Duration spatialDefaultDuration = _spatialDefaultCurve.duration;

  /// [effectsDefaultCurve] 对应的完整时长。
  static final Duration effectsDefaultDuration = _effectsDefaultCurve.duration;

  /// 用弹簧把 [controller] 驱动到 [target]。
  ///
  /// 系统开启「移除动画」时直接跳到终点，避免无谓的动效。
  static void springTo(
    BuildContext context,
    AnimationController controller,
    double target, {
    SpringDescription? spring,
  }) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      controller.value = target;
      return;
    }
    controller.animateWith(
      SpringSimulation(
        spring ?? spatialDefault,
        controller.value,
        target,
        controller.velocity,
        snapToEnd: true,
      ),
    );
  }
}

/// 把 [SpringDescription] 采样成一条 [Curve]。
///
/// 曲线的总时长等于弹簧收敛到终点所需的时间，因此
/// `transform(1) == 1`，可以直接交给 `AnimatedSize`、
/// `PageController.animateToPage` 等只接受 duration+curve 的接口。
class _SpringCurve extends Curve {
  _SpringCurve(this.spring, {this.clampOutput = true})
    : _simulation = SpringSimulation(spring, 0, 1, 0, snapToEnd: true) {
    var seconds = 0.0;
    while (!_simulation.isDone(seconds) && seconds < 10) {
      seconds += 0.001;
    }
    duration = Duration(
      microseconds: (seconds * Duration.microsecondsPerSecond).ceil(),
    );
  }

  final SpringDescription spring;
  final bool clampOutput;
  final SpringSimulation _simulation;
  late final Duration duration;

  @override
  double transformInternal(double t) {
    final seconds =
        t * duration.inMicroseconds / Duration.microsecondsPerSecond;
    final value = _simulation.x(seconds);
    return clampOutput ? value.clamp(0.0, 1.0) : value;
  }
}
