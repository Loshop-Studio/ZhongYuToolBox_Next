import 'package:flutter/foundation.dart';

import '../storage/local_store.dart';

/// HTTP 代理配置（持久化在应用数据目录）。
///
/// 代理只作用于业务 API 请求（见 `ApiProxy`）；图片、附件、安装包等资源
/// 请求使用各自的直连客户端，不会经过代理。
class ProxySettings extends ChangeNotifier {
  ProxySettings._() : _persist = true;

  /// 测试用：只读写内存，不落盘。
  @visibleForTesting
  ProxySettings.inMemory() : _persist = false;

  static final ProxySettings instance = ProxySettings._();

  static const String keyEnabled = 'zy_proxy_enabled';
  static const String keyHost = 'zy_proxy_host';
  static const String keyPort = 'zy_proxy_port';
  static const String keyUsername = 'zy_proxy_username';

  /// 密码单独存 secret 文件，不写进 settings.json。
  static const String keyPassword = 'zy_proxy_password';

  static const int defaultPort = 7890;

  final bool _persist;

  bool _enabled = false;
  String _host = '';
  int _port = defaultPort;
  String _username = '';
  String _password = '';

  bool get enabled => _enabled;
  String get host => _host;
  int get port => _port;
  String get username => _username;
  String get password => _password;

  /// 已启用且地址有效时才真正生效。
  bool get isActive =>
      _enabled && _host.isNotEmpty && _port >= 1 && _port <= 65535;

  /// 交给 dart:io `HttpClient.findProxy` 的规则；未生效时为 null。
  String? get findProxyRule {
    if (!isActive) return null;
    final name = _formatHost(_host);
    return 'PROXY $name:$_port';
  }

  /// 展示用地址，例如 `127.0.0.1:7890`、`[::1]:1080`。
  String get endpointText {
    if (_host.isEmpty) return '';
    return '${_formatHost(_host)}:$_port';
  }

  /// 设置列表里的副标题。
  String get summaryText {
    if (isActive) return 'HTTP $endpointText · 业务接口走代理';
    if (_enabled) return '已启用，但代理地址不完整';
    return '未启用，业务接口直连';
  }

  Future<void> init() async {
    if (!_persist) return;
    final store = LocalStore.instance;
    await store.init();
    _enabled = store.getString(keyEnabled) == 'true';
    _host = store.getString(keyHost) ?? '';
    _port = int.tryParse(store.getString(keyPort) ?? '') ?? defaultPort;
    _username = store.getString(keyUsername) ?? '';
    _password = await store.readSecret(keyPassword) ?? '';
    notifyListeners();
  }

  /// 保存配置；写入后已绑定的 API 客户端会立即换用新代理。
  ///
  /// [host] 必须是已经解析过的主机名（可传 [parseEndpoint] 的结果），
  /// 只在 [enabled] 为 true 时校验非空与端口范围。
  Future<void> save({
    required bool enabled,
    required String host,
    required int port,
    String username = '',
    String password = '',
  }) async {
    final nextHost = host.trim();
    if (enabled && (nextHost.isEmpty || port < 1 || port > 65535)) {
      throw ArgumentError('代理地址或端口无效');
    }
    final changed =
        _enabled != enabled ||
        _host != nextHost ||
        _port != port ||
        _username != username ||
        _password != password;
    if (!changed) return;

    _enabled = enabled;
    _host = nextHost;
    _port = port;
    _username = username;
    _password = password;
    notifyListeners();

    if (!_persist) return;
    final store = LocalStore.instance;
    await store.setString(keyEnabled, enabled ? 'true' : 'false');
    await store.setString(keyHost, nextHost);
    await store.setString(keyPort, '$port');
    await store.setString(keyUsername, username);
    if (password.isEmpty) {
      await store.deleteSecret(keyPassword);
    } else {
      await store.writeSecret(keyPassword, password);
    }
  }

  /// 解析用户输入的代理地址，支持：
  ///
  /// - `127.0.0.1:7890`
  /// - `http://127.0.0.1:7890/`（允许粘贴完整地址）
  /// - `proxy.example.com`（未写端口时用 [fallbackPort]）
  /// - `[::1]:1080`（IPv6 需要方括号）
  ///
  /// 只接受 HTTP(S) 代理写法，解析失败返回 null。
  static ({String host, int port})? parseEndpoint(
    String raw, {
    int fallbackPort = defaultPort,
  }) {
    var text = raw.trim();
    if (text.isEmpty) return null;

    final scheme = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.-]*)://').firstMatch(text);
    if (scheme != null) {
      final name = scheme.group(1)!.toLowerCase();
      if (name != 'http' && name != 'https') return null;
      text = text.substring(scheme.end);
    }
    while (text.endsWith('/')) {
      text = text.substring(0, text.length - 1);
    }
    if (text.isEmpty || text.contains('/') || text.contains(RegExp(r'\s'))) {
      return null;
    }
    // 用户名密码请填到输入框里，地址中不支持 userinfo。
    if (text.contains('@')) return null;

    String host;
    String? portText;
    if (text.startsWith('[')) {
      final end = text.indexOf(']');
      if (end < 0) return null;
      host = text.substring(1, end);
      final rest = text.substring(end + 1);
      if (rest.isNotEmpty) {
        if (!rest.startsWith(':')) return null;
        portText = rest.substring(1);
      }
    } else {
      final firstColon = text.indexOf(':');
      if (firstColon >= 0) {
        // 裸写 IPv6（多个冒号）无法区分端口，要求加方括号。
        if (text.indexOf(':', firstColon + 1) >= 0) return null;
        host = text.substring(0, firstColon);
        portText = text.substring(firstColon + 1);
      } else {
        host = text;
      }
    }

    host = host.trim();
    if (host.isEmpty || host.contains(RegExp(r'[\s/?#]'))) return null;

    var port = fallbackPort;
    if (portText != null) {
      final parsed = int.tryParse(portText);
      if (parsed == null) return null;
      port = parsed;
    }
    if (port < 1 || port > 65535) return null;
    return (host: host, port: port);
  }

  /// 校验输入，返回给用户看的错误文案；通过时返回 null。
  static String? endpointError(String raw) {
    if (raw.trim().isEmpty) return '请填写代理地址';
    if (parseEndpoint(raw) == null) {
      return '地址格式无效，应形如 127.0.0.1:7890（仅支持 HTTP 代理）';
    }
    return null;
  }

  /// IPv6 字面量在展示时需要方括号，保存的主机名不带括号。
  static String _formatHost(String host) =>
      host.contains(':') ? '[$host]' : host;
}
