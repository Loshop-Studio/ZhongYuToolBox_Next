import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android 后台保活桥：前台服务（常驻通知）+ 可选悬浮窗。
///
/// MCP HTTP 服务跑在 Flutter 引擎里，普通后台进程会被安卓回收；MCP 开启时
/// 通过这里启动原生前台服务提升进程优先级。悬浮窗需要用户授予
/// 「显示在其他应用上层」权限，未授权时只保留前台服务。
abstract final class McpAndroidForeground {
  static const MethodChannel _channel = MethodChannel(
    'cn.com.loshop.zhongyu_toolbox/mcp_foreground',
  );

  static bool get isSupported => Platform.isAndroid;

  static Future<bool> start({required int port, required bool overlay}) async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('start', {
            'port': port,
            'overlay': overlay,
          }) ??
          false;
    } on MissingPluginException {
      debugPrint('[MCP] Android 前台服务桥未注册（可能需要重新构建 APK）');
      return false;
    } on PlatformException catch (error) {
      debugPrint('[MCP] 启动 Android 前台服务失败：$error');
      return false;
    }
  }

  static Future<void> stop() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // 旧版本 APK 没有该桥
    } on PlatformException catch (error) {
      debugPrint('[MCP] 停止 Android 前台服务失败：$error');
    }
  }

  static Future<bool> isRunning() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('isRunning') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> setOverlayEnabled(bool enabled) async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('setOverlayEnabled', {
            'enabled': enabled,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error) {
      debugPrint('[MCP] 切换 Android 悬浮窗失败：$error');
      return false;
    }
  }

  static Future<bool> hasOverlayPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('hasOverlayPermission') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 打开系统「显示在其他应用上层」授权页。
  static Future<bool> requestOverlayPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('requestOverlayPermission') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error) {
      debugPrint('[MCP] 打开悬浮窗授权页失败：$error');
      return false;
    }
  }

  /// Android 13+ 通知权限；前台服务本身不依赖它，但没有通知会被系统弱化显示。
  static Future<bool> requestNotificationPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'requestNotificationPermission',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
