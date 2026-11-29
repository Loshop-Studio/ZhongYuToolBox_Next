import 'package:flutter/material.dart';

import 'theme_prefs.dart';

/// 亮色主题：以单一主题色作为 colorScheme 种子，整体派生配色。
///
/// 遵循 Material You（Material Design 3）：
/// - 层次只由色调表面（tonal surface）表达，全局不使用投影，也不给
///   卡片等容器加描边；
/// - 卡片使用 M3 默认的 elevated card 容器色 `surfaceContainerLow`，
///   对话框、菜单、底部面板等浮层分别使用对应的 `surfaceContainer*`
///   色阶区分层级。
class AppTheme {
  AppTheme._();

  static ThemeData light([Color? seed]) {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: seed ?? ThemePrefs.defaultBlue,
    );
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
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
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

/// Material 3 默认亮色配色（baseline purple）的语义别名。
///
/// 仅在少数无法直接拿到 BuildContext 的常量位置使用；组件内一律优先
/// 用 Theme.of(context).colorScheme。
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF6750A4);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFFEADDFF);
  static const Color onPrimaryContainer = Color(0xFF21005D);
  static const Color secondaryContainer = Color(0xFFE8DEF8);
  static const Color tertiary = Color(0xFF7D5260);
  static const Color tertiaryContainer = Color(0xFFFFD8E4);
  static const Color onTertiaryContainer = Color(0xFF31111D);
  static const Color background = Color(0xFFFFFBFE);
  static const Color card = Color(0xFFFFFBFE);
  static const Color surface = Color(0xFFFFFBFE);
  static const Color field = Color(0xFFE6E0E9);
  static const Color surfaceContainerHighest = Color(0xFFE6E0E9);
  static const Color border = Color(0xFFCAC4D0);
  static const Color outline = Color(0xFF79747E);
  static const Color textPrimary = Color(0xFF1D1B20);
  static const Color textSecondary = Color(0xFF49454F);
  static const Color danger = Color(0xFFB3261E);
  static const Color success = Color(0xFF2E7D32);
}
