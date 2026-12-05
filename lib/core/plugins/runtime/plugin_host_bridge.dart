import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

/// Android 上主 App ↔ PluginHost APK 的 MethodChannel 封装。
class PluginHostBridge {
  static const MethodChannel _channel = MethodChannel('zytb/plugin_host');

  static Future<bool> isInstalled() async {
    try {
      return await _channel.invokeMethod<bool>('isInstalled') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 触发系统安装器，从主 App assets 安装 pluginhost.apk。
  static Future<void> install() async {
    await _channel.invokeMethod<void>('install');
  }

  static Future<PluginHostSession> open({
    required String zipPath,
    required List<String> args,
  }) async {
    final raw = await _channel.invokeMethod<String>('open', <String, Object?>{
      'zipPath': zipPath,
      'args': args,
    });
    if (raw == null) {
      throw const PluginHostException('插件主机没有返回会话');
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const PluginHostException('插件主机会话格式错误');
    }
    final map = Map<String, Object?>.from(decoded);
    final port = (map['port'] as num?)?.toInt() ?? 0;
    final token = (map['token'] ?? '').toString();
    final sessionId = (map['sessionId'] ?? '').toString();
    final dataDir = (map['dataDir'] ?? '').toString();
    if (port <= 0 || token.isEmpty || sessionId.isEmpty) {
      throw PluginHostException('插件主机会话字段不完整：$map');
    }
    return PluginHostSession(
      port: port,
      token: token,
      sessionId: sessionId,
      dataDir: dataDir,
    );
  }

  static Future<void> close(String sessionId) async {
    try {
      await _channel.invokeMethod<void>('close', <String, Object?>{
        'sessionId': sessionId,
      });
    } catch (_) {
      // 主机已退出时忽略。
    }
  }
}

class PluginHostSession {
  const PluginHostSession({
    required this.port,
    required this.token,
    required this.sessionId,
    this.dataDir = '',
  });

  final int port;
  final String token;
  final String sessionId;
  final String dataDir;
}

class PluginHostException implements Exception {
  const PluginHostException(this.message);

  final String message;

  @override
  String toString() => message;
}
