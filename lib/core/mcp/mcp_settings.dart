import 'dart:math';

import 'package:flutter/foundation.dart';

import '../storage/local_store.dart';

/// MCP 服务设置：开关 / 端口 / 访问令牌。
///
/// 默认关闭：MCP 能读写当前账号几乎全部数据，必须由用户显式开启；
/// 开启后也只监听 `127.0.0.1`，并用随机令牌鉴权。
class McpSettings extends ChangeNotifier {
  McpSettings._();

  static final McpSettings instance = McpSettings._();

  static const String keyEnabled = 'zy_mcp_enabled';
  static const String keyPort = 'zy_mcp_port';
  static const String keyToken = 'zy_mcp_token';
  static const String keyAndroidOverlay = 'zy_mcp_android_overlay';

  static const int defaultPort = 17345;
  static const int minPort = 1024;
  static const int maxPort = 65535;

  bool _enabled = false;
  int _port = defaultPort;
  String _token = '';
  bool _androidOverlay = true;
  bool _initialized = false;

  bool get enabled => _enabled;
  int get port => _port;
  String get token => _token;

  /// Android 悬浮窗开关；未授予悬浮窗权限时前台服务仍会运行。
  bool get androidOverlay => _androidOverlay;
  bool get initialized => _initialized;

  Future<void> init() async {
    if (_initialized) return;
    final store = LocalStore.instance;
    _enabled = store.getString(keyEnabled) == 'true';
    final portValue = int.tryParse(store.getString(keyPort) ?? '');
    if (portValue != null && _isValidPort(portValue)) {
      _port = portValue;
    }
    _token = store.getString(keyToken) ?? '';
    _androidOverlay = store.getString(keyAndroidOverlay) != 'false';
    if (_token.isEmpty) {
      _token = _generateToken();
      await store.setString(keyToken, _token);
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    await init();
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    await LocalStore.instance.setString(keyEnabled, value ? 'true' : 'false');
  }

  Future<void> setPort(int value) async {
    await init();
    if (!_isValidPort(value)) {
      throw ArgumentError.value(value, 'port', '端口需在 $minPort-$maxPort 之间');
    }
    if (_port == value) return;
    _port = value;
    notifyListeners();
    await LocalStore.instance.setString(keyPort, '$value');
  }

  Future<void> setAndroidOverlay(bool value) async {
    await init();
    if (_androidOverlay == value) return;
    _androidOverlay = value;
    notifyListeners();
    await LocalStore.instance.setString(
      keyAndroidOverlay,
      value ? 'true' : 'false',
    );
  }

  Future<String> regenerateToken() async {
    await init();
    _token = _generateToken();
    notifyListeners();
    await LocalStore.instance.setString(keyToken, _token);
    return _token;
  }

  bool _isValidPort(int value) => value >= minPort && value <= maxPort;

  String _generateToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(24, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}
