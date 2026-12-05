import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path_provider/path_provider.dart';

/// Shared Windows WebView2 environment.
///
/// WebView2 otherwise creates its user data next to the executable. That path
/// is not writable after the app is installed under Program Files.
abstract final class AppWebViewEnvironment {
  static WebViewEnvironment? instance;
  static String? initializationError;

  /// 平台线程 COM 初始化兜底通道。
  ///
  /// WebView2 的 environment 创建要求调用线程已 CoInitialize；热重启或个别
  /// 插件反初始化 COM 后，插件会报 CO_E_NOTINITIALIZED。这里让 runner 在
  /// 当前平台线程上重新 CoInitialize 一次。
  static const MethodChannel _comChannel = MethodChannel('zhongyu_toolbox/com');

  static Future<void> _ensureComInitialized() async {
    try {
      await _comChannel.invokeMethod<void>('ensureInitialized');
    } catch (_) {
      // 旧版 runner 没有这个通道，忽略，继续尝试正常初始化。
    }
  }

  static Future<WebViewEnvironment> _createEnvironment(String path) {
    return WebViewEnvironment.create(
      settings: WebViewEnvironmentSettings(userDataFolder: path),
    ).timeout(const Duration(seconds: 15));
  }

  static Future<void> initialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return;

    try {
      final runtimeVersion = await WebViewEnvironment.getAvailableVersion();
      if (runtimeVersion == null) {
        initializationError = '未检测到 Microsoft Edge WebView2 Runtime，请安装后重启应用';
        return;
      }

      final cacheDirectory = await getApplicationCacheDirectory();
      final userDataDirectory = Directory(
        '${cacheDirectory.path}${Platform.pathSeparator}webview2',
      );
      await userDataDirectory.create(recursive: true);

      await _ensureComInitialized();
      try {
        instance = await _createEnvironment(userDataDirectory.path);
      } on PlatformException catch (error) {
        // 极少数情况下 ensure 之后到 create 之间平台线程又被反初始化，
        // 针对性重试一次。
        if (error.message?.contains('CoInitialize') != true) rethrow;
        await _ensureComInitialized();
        instance = await _createEnvironment(userDataDirectory.path);
      }
    } catch (error, stackTrace) {
      initializationError =
          'WebView2 初始化失败，请重启应用或重新安装 WebView2 Runtime。\n$error';
      debugPrint('$initializationError\n$stackTrace');
    }
  }
}
