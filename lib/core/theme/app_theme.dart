import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme_prefs.dart';

/// 亮色 / 深色主题：以单一主题色作为 colorScheme 种子，整体派生配色。
///
/// 遵循 Material You（Material Design 3）：
/// - 层次只由色调表面（tonal surface）表达，全局不使用投影，也不给
///   卡片等容器加描边；
/// - 卡片使用 M3 默认的 elevated card 容器色 `surfaceContainerLow`，
///   对话框、菜单、底部面板等浮层分别使用对应的 `surfaceContainer*`
///   色阶区分层级。
///
/// 两套主题共用同一份构建逻辑，只有 [ColorScheme] 的亮度不同，因此新增
/// 组件时只需要维护一处，深色模式下不会出现「只有亮色被照顾到」的漏配。
class AppTheme {
  AppTheme._();

  static ThemeData light([Color? seed]) => _build(
    ColorScheme.fromSeed(seedColor: seed ?? ThemePrefs.defaultBlue),
  );

  static ThemeData dark([Color? seed]) => _build(
    ColorScheme.fromSeed(
      seedColor: seed ?? ThemePrefs.defaultBlue,
      brightness: Brightness.dark,
    ),
  );

  /// 固定语义色（成功绿 / 提醒橙 / 危险红等）在深色表面上的提亮版本。
  ///
  /// 这些颜色不来自 [ColorScheme]，深色背景上直接用原色会对比度不足，
  /// 统一按「向白色混合」的方式提亮，既保留色相又能看清。
  static Color semantic(Color base, ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? Color.lerp(base, Colors.white, 0.42)!
      : base;

  /// 状态栏 / 导航栏图标亮度，跟随当前亮暗模式。
  static SystemUiOverlayStyle overlayStyle(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarIconBrightness: dark
          ? Brightness.light
          : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
    );
  }

  static ThemeData _build(ColorScheme scheme) {
    final RoundedRectangleBorder cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final RoundedRectangleBorder menuShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(4),
    );
    final RoundedRectangleBorder dialogShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(28),
    );
    final RoundedRectangleBorder sheetShape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
    );
    final MenuStyle menuStyle = MenuStyle(
      elevation: const WidgetStatePropertyAll<double>(0),
      backgroundColor: WidgetStatePropertyAll<Color>(scheme.surfaceContainer),
      surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      shadowColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      shape: WidgetStatePropertyAll<OutlinedBorder>(menuShape),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // 兜底：任何仍按 elevation 计算的浮层都不会再渲染阴影。
      shadowColor: Colors.transparent,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        systemOverlayStyle: overlayStyle(scheme),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        shape: cardShape,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        disabledElevation: 0,
      ),
      dialogTheme: DialogThemeData(
        elevation: 0,
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        shape: dialogShape,
      ),
      popupMenuTheme: PopupMenuThemeData(
        elevation: 0,
        color: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        shape: menuShape,
      ),
      menuTheme: MenuThemeData(style: menuStyle),
      menuBarTheme: MenuBarThemeData(style: menuStyle),
      dropdownMenuTheme: DropdownMenuThemeData(menuStyle: menuStyle),
      bottomSheetTheme: BottomSheetThemeData(
        elevation: 0,
        modalElevation: 0,
        backgroundColor: scheme.surfaceContainerLow,
        modalBackgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        shape: sheetShape,
      ),
      snackBarTheme: SnackBarThemeData(
        elevation: 0,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      bottomAppBarTheme: BottomAppBarThemeData(
        elevation: 0,
        color: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        backgroundColor: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
      ),
      navigationRailTheme: NavigationRailThemeData(
        elevation: 0,
        backgroundColor: scheme.surface,
      ),
      drawerTheme: DrawerThemeData(
        elevation: 0,
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
      ),
      datePickerTheme: DatePickerThemeData(
        elevation: 0,
        rangePickerElevation: 0,
        backgroundColor: scheme.surfaceContainerHigh,
        rangePickerBackgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        rangePickerSurfaceTintColor: Colors.transparent,
        rangePickerShadowColor: Colors.transparent,
        shape: dialogShape,
      ),
      timePickerTheme: TimePickerThemeData(
        elevation: 0,
        backgroundColor: scheme.surfaceContainerHigh,
        shape: dialogShape,
      ),
      // M3 Expressive 屏幕过渡：fade forwards（Android 默认的
      // PredictiveBack 在无预测返回手势时同样回退到 FadeForwards）。
      // iOS/macOS 保留平台原生的 Cupertino 过渡。
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}
