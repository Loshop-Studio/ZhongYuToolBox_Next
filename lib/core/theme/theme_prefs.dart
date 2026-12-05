import 'dart:io';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:win32_registry/win32_registry.dart';

import '../storage/local_store.dart';

/// 主题色模式：跟随系统 / 自定义。
enum ThemeColorMode {
  system,
  custom,
}

/// 明暗模式：跟随系统 / 亮色 / 深色。
enum ThemeBrightnessMode {
  system,
  light,
  dark,
}

/// 主题偏好（持久化到 LocalStore.settings.json）。
///
/// 分两部分：
/// - 明暗模式：跟随系统时由 [MaterialApp.themeMode] 实时跟随系统切换；
/// - 主题色：跟随系统时 Android 读取 Material You 取色、Windows 读取系统
///   强调色，都读不到时回退默认蓝色；自定义时使用用户选定的颜色。
class ThemePrefs extends ChangeNotifier {
  ThemePrefs._({bool persist = true}) : _persist = persist;

  /// 测试用：不读写本地文件，也不去读系统强调色。
  @visibleForTesting
  ThemePrefs.inMemory() : _persist = false;

  static final ThemePrefs instance = ThemePrefs._();

  static const String _kMode = 'zy_theme_color_mode';
  static const String _kColor = 'zy_theme_color';
  static const String _kBrightness = 'zy_theme_brightness';

  /// 读不到系统色时的默认蓝。
  static const Color defaultBlue = Color(0xFF1565C0);

  /// 是否把偏好落到 settings.json；测试实例为 false。
  final bool _persist;

  ThemeColorMode _mode = ThemeColorMode.system;
  ThemeBrightnessMode _brightness = ThemeBrightnessMode.system;
  Color _customColor = defaultBlue;
  Color _seedColor = defaultBlue;

  ThemeColorMode get mode => _mode;
  ThemeBrightnessMode get brightnessMode => _brightness;
  Color get customColor => _customColor;

  /// 当前生效的主题色（已解析系统色或用户自定义色）。
  Color get seedColor => _seedColor;

  /// 交给 [MaterialApp.themeMode]；跟随系统由框架处理系统切换。
  ThemeMode get themeMode => switch (_brightness) {
    ThemeBrightnessMode.system => ThemeMode.system,
    ThemeBrightnessMode.light => ThemeMode.light,
    ThemeBrightnessMode.dark => ThemeMode.dark,
  };

  /// 设置页里展示用的短标签。
  String get brightnessLabel => switch (_brightness) {
    ThemeBrightnessMode.system => '跟随系统',
    ThemeBrightnessMode.light => '亮色',
    ThemeBrightnessMode.dark => '深色',
  };

  String get colorLabel =>
      _mode == ThemeColorMode.custom ? '自定义' : '跟随系统';

  Future<void> init() async {
    if (!_persist) return;
    final modeStr = LocalStore.instance.getString(_kMode);
    _mode =
        modeStr == 'custom' ? ThemeColorMode.custom : ThemeColorMode.system;
    _brightness = switch (LocalStore.instance.getString(_kBrightness)) {
      'light' => ThemeBrightnessMode.light,
      'dark' => ThemeBrightnessMode.dark,
      _ => ThemeBrightnessMode.system,
    };
    final c = LocalStore.instance.getString(_kColor);
    final parsed = c == null ? null : int.tryParse(c);
    if (parsed != null) _customColor = Color(parsed);
    await _resolve();
  }

  Future<void> _resolve() async {
    if (_mode == ThemeColorMode.custom) {
      _seedColor = _customColor;
    } else if (!_persist) {
      _seedColor = defaultBlue;
    } else {
      _seedColor = await _systemColor() ?? defaultBlue;
    }
    notifyListeners();
  }

  Future<void> setMode(ThemeColorMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    if (_persist) {
      await LocalStore.instance.setString(
        _kMode,
        mode == ThemeColorMode.custom ? 'custom' : 'system',
      );
    }
    await _resolve();
  }

  Future<void> setBrightnessMode(ThemeBrightnessMode mode) async {
    if (_brightness == mode) return;
    _brightness = mode;
    if (_persist) {
      await LocalStore.instance.setString(_kBrightness, switch (mode) {
        ThemeBrightnessMode.system => 'system',
        ThemeBrightnessMode.light => 'light',
        ThemeBrightnessMode.dark => 'dark',
      });
    }
    // 明暗切换不需要重新解析系统主题色，直接广播即可。
    notifyListeners();
  }

  Future<void> setCustomColor(Color color) async {
    _customColor = color;
    if (_persist) {
      await LocalStore.instance.setString(_kColor, color.toARGB32().toString());
    }
    if (_mode == ThemeColorMode.custom) {
      _seedColor = color;
      notifyListeners();
    }
  }

  /// 读取平台系统强调色；不支持或失败返回 null。
  static Future<Color?> _systemColor() async {
    if (kIsWeb) return null;
    if (Platform.isAndroid) return _androidColor();
    if (Platform.isWindows) return _windowsAccent();
    return null;
  }

  static Future<Color?> _androidColor() async {
    try {
      final palette = await DynamicColorPlugin.getCorePalette();
      final value = palette?.primary.get(40);
      if (value != null) return Color(value);
    } catch (_) {
      // Android < 12 或取色失败，回退默认蓝。
    }
    return null;
  }

  /// 读取 Windows 标题栏/强调色（DWM ColorizationColor，REG_DWORD）。
  static Color? _windowsAccent() {
    try {
      final key = Registry.openPath(
        RegistryHive.currentUser,
        path: r'Software\Microsoft\Windows\DWM',
      );
      final value = key.getValue('ColorizationColor');
      key.close();
      if (value != null && value.type == RegistryValueType.int32) {
        final raw = value.data as int;
        // ColorizationColor 以 0x00BBGGRR 形式存储。
        final r = raw & 0xFF;
        final g = (raw >> 8) & 0xFF;
        final b = (raw >> 16) & 0xFF;
        return Color.fromRGBO(r, g, b, 1);
      }
    } catch (_) {
      // 注册表不可读时回退默认蓝。
    }
    return null;
  }
}
