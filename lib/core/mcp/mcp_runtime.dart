import 'mcp_server.dart';

/// 进程内 MCP 运行状态快照。
///
/// 单独放在一个小文件里，避免工具模块和 `McpService` 相互 import。
class McpRuntime {
  McpRuntime._();

  static bool running = false;
  static int port = 0;
  static DateTime? startedAt;
  static String? lastError;
  static int requestCount = 0;
  static final List<McpRequestLog> logs = <McpRequestLog>[];

  static String get endpoint => port > 0 ? 'http://127.0.0.1:$port/mcp' : '';

  static void addLog(McpRequestLog log) {
    logs.insert(0, log);
    if (logs.length > 80) logs.removeRange(80, logs.length);
    requestCount++;
  }

  static void reset() {
    running = false;
    port = 0;
    startedAt = null;
    lastError = null;
    requestCount = 0;
    logs.clear();
  }
}
