import 'mcp_tool.dart';

/// 工具注册表。业务模块在自己的 `register*Tools` 里注册，服务启动后只读。
class McpToolRegistry {
  McpToolRegistry();

  static final McpToolRegistry instance = McpToolRegistry();

  final Map<String, McpTool> _tools = <String, McpTool>{};
  bool _builtinsRegistered = false;

  List<McpTool> get tools {
    final list = _tools.values.toList();
    list.sort((a, b) {
      final byCategory = a.category.compareTo(b.category);
      if (byCategory != 0) return byCategory;
      return a.name.compareTo(b.name);
    });
    return list;
  }

  int get length => _tools.length;

  Iterable<String> get names => _tools.keys;

  McpTool? find(String name) => _tools[name];

  Map<String, List<McpTool>> get grouped {
    final result = <String, List<McpTool>>{};
    for (final tool in tools) {
      result.putIfAbsent(tool.category, () => <McpTool>[]).add(tool);
    }
    return result;
  }

  void register(McpTool tool) {
    final name = tool.name.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(name)) {
      throw ArgumentError.value(tool.name, 'name', 'MCP 工具名不合法');
    }
    if (_tools.containsKey(name)) {
      throw StateError('MCP 工具重复注册：$name');
    }
    _tools[name] = tool;
  }

  void registerAll(Iterable<McpTool> tools) {
    for (final tool in tools) {
      register(tool);
    }
  }

  /// 测试用：清空注册表。
  void clear() {
    _tools.clear();
    _builtinsRegistered = false;
  }

  bool get builtinsRegistered => _builtinsRegistered;

  void markBuiltinsRegistered() {
    _builtinsRegistered = true;
  }
}
