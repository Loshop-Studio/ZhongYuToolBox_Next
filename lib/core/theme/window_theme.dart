import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 把 App 内的亮暗选择同步给原生窗口。
///
/// Flutter 只负责窗口内容，标题栏由 runner 绘制；Windows 默认按系统主题
/// 决定标题栏颜色，用户把 App 单独切成深色时两者会不一致，所以这里通过
/// `zhongyu_toolbox/app` 通道把当前的亮暗传过去。
///
/// 其他平台（Android / iOS / macOS / Web）没有对应实现，直接跳过。
class WindowTheme {
  WindowTheme._();

  static const MethodChannel _channel = MethodChannel('zhongyu_toolbox/app');

  static Future<void> apply(Brightness brightness) async {
    if (kIsWeb || !Platform.isWindows) return;
    try {
      await _channel.invokeMethod<void>(
        'setDarkMode',
        brightness == Brightness.dark,
      );
    } catch (error) {
      // 老版本 runner 没有这个方法，忽略即可，不影响 App 内部主题。
      debugPrint('[WindowTheme] 同步标题栏失败: $error');
    }
  }
}
