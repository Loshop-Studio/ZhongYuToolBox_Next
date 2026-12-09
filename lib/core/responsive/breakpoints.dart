import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class Breakpoints {
  Breakpoints._();

  /// 桌面布局断点
  static const double desktop = 900;

  /// 平板断点
  static const double tablet = 600;
}

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  bool get isDesktopLayout => screenWidth >= Breakpoints.desktop;

  bool get isTabletLayout =>
      screenWidth >= Breakpoints.tablet && screenWidth < Breakpoints.desktop;

  bool get isPhoneLayout => screenWidth < Breakpoints.tablet;

  /// 触摸优先的平台（手机 / 平板），和窗口宽度无关。
  ///
  /// 设备形态不能用 [isDesktopLayout] 推断：平板横屏的宽度会超过桌面断点，
  /// 但输入方式依旧只有触摸——右键菜单永远不会触发。所以长按必须保留，
  /// 操作菜单也应该继续用底部抽屉，而不是桌面端的锚点浮层。
  bool get isTouchPlatform => switch (defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => true,
    // 其余平台（macOS / Windows / Linux）按桌面处理。这里用兜底分支而不是
    // 逐个罗列，避免换 OHOS 分支（会多出 TargetPlatform.ohos）时编译失败。
    _ => false,
  };
}
