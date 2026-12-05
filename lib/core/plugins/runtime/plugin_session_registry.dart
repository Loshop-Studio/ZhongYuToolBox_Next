import 'dart:async';

import 'plugin_session.dart';

/// 每个插件只保留一个进程/会话；页面、declare、query、auth 共用。
class PluginSessionRegistry {
  PluginSessionRegistry._();

  static final PluginSessionRegistry instance = PluginSessionRegistry._();

  final Map<String, PluginSession> _sessions = <String, PluginSession>{};

  Future<PluginSession> acquire({
    required String pluginId,
    required String binaryPath,
    String? packagePath,
    required JsPluginHostInfo host,
    String? dataDirectory,
  }) async {
    final existing = _sessions[pluginId];
    if (existing != null) return existing;
    final session = await PluginSession.connect(
      pluginId: pluginId,
      binaryPath: binaryPath,
      packagePath: packagePath,
      host: host,
      dataDirectory: dataDirectory,
    );
    _sessions[pluginId] = session;
    return session;
  }

  PluginSession? peek(String pluginId) => _sessions[pluginId];

  Future<void> evict(String pluginId) async {
    final session = _sessions.remove(pluginId);
    await session?.dispose();
  }

  Future<void> closeAll() async {
    final sessions = _sessions.values.toList();
    _sessions.clear();
    for (final session in sessions) {
      await session.dispose();
    }
  }
}
