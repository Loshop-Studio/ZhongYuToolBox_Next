/// 插件会话层错误（启动失败、协议超时、进程崩溃、RPC 失败等）。
class PluginRuntimeException implements Exception {
  const PluginRuntimeException(this.message, [this.stack]);

  final String message;
  final String? stack;

  @override
  String toString() => message;
}
