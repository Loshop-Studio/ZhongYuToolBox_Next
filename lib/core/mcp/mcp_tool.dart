import 'dart:convert';

/// MCP 工具执行失败（业务错误会以 `isError: true` 的 tool result 返回，
/// 而不是 JSON-RPC 协议错误）。
class McpToolException implements Exception {
  McpToolException(this.message, {this.details});

  final String message;
  final Object? details;

  @override
  String toString() => message;
}

/// 一次工具调用的入参封装。
///
/// 手写校验而不是引入 JSON Schema 运行时：工具描述里仍然给出完整的
/// `inputSchema`，这里只负责把模型/客户端传来的松散 JSON 转成强类型值，
/// 并在缺参时给出可直接展示给用户的中文错误。
class McpToolCall {
  McpToolCall(Map<String, Object?> arguments) : args = arguments;

  final Map<String, Object?> args;

  bool has(String key) => args.containsKey(key) && args[key] != null;

  Object? raw(String key) => args[key];

  String? optString(String key) {
    final value = args[key];
    if (value == null) return null;
    final text = value is String ? value : '$value';
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String requireString(String key, {String? example}) {
    final value = optString(key);
    if (value == null) {
      throw McpToolException(
        '缺少参数 `$key`${example == null ? '' : '（例如 $example）'}',
      );
    }
    return value;
  }

  String stringOr(String key, String fallback) => optString(key) ?? fallback;

  int? optInt(String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }

  int intOr(String key, int fallback) {
    final value = optInt(key);
    if (value == null) return fallback;
    return value;
  }

  int requireInt(String key, {String? example}) {
    final value = optInt(key);
    if (value == null) {
      throw McpToolException(
        '缺少参数 `$key`${example == null ? '' : '（例如 $example）'}',
      );
    }
    return value;
  }

  bool boolOr(String key, {bool fallback = false}) {
    final value = args[key];
    if (value == null) return fallback;
    if (value is bool) return value;
    final text = value.toString().trim().toLowerCase();
    if (text == 'true' || text == '1' || text == 'yes' || text == 'on') {
      return true;
    }
    if (text == 'false' || text == '0' || text == 'no' || text == 'off') {
      return false;
    }
    return fallback;
  }

  List<String> stringList(String key) {
    final value = args[key];
    if (value == null) return const <String>[];
    if (value is String) {
      return value
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (value is Iterable) {
      return value
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return <String>[value.toString().trim()];
  }

  List<String> requireStringList(String key, {String? example}) {
    final list = stringList(key);
    if (list.isEmpty) {
      throw McpToolException(
        '缺少参数 `$key`${example == null ? '' : '（例如 $example）'}',
      );
    }
    return list;
  }

  List<int> intList(String key) {
    final value = args[key];
    if (value == null) return const <int>[];
    final raw = value is Iterable ? value : <Object?>[value];
    return raw
        .map((e) => e is int ? e : int.tryParse('$e'))
        .whereType<int>()
        .toList();
  }

  Map<String, Object?> mapOr(String key, Map<String, Object?> fallback) {
    final value = args[key];
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), v));
    }
    return fallback;
  }

  /// 读取一个 JSON 对象参数（允许客户端把对象序列化成字符串）。
  Map<String, Object?>? optMap(String key) {
    final value = args[key];
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), v));
    }
    if (value is String && value.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {
        // 交给调用方按缺省处理
      }
    }
    return null;
  }
}

/// 工具返回值。`data` 会同时写入 MCP 的 `structuredContent`，
/// `text` 用于人类/模型直接阅读；不传 `text` 时把 data 格式化成 JSON。
class McpToolResult {
  const McpToolResult({this.data, this.text, this.isError = false});

  final Object? data;
  final String? text;
  final bool isError;

  factory McpToolResult.ok([Object? data, String? text]) =>
      McpToolResult(data: data, text: text);

  factory McpToolResult.error(String message, {Object? data}) =>
      McpToolResult(data: data, text: message, isError: true);

  /// MCP `tools/call` 的 result 体。
  Map<String, Object?> toCallResult() {
    final safeData = _sanitize(data);
    final output = <String, Object?>{
      'content': [
        {'type': 'text', 'text': _displayText(safeData)},
      ],
      'isError': isError,
    };
    if (safeData is Map) {
      output['structuredContent'] = safeData;
    } else if (safeData is List) {
      output['structuredContent'] = {'items': safeData};
    }
    return output;
  }

  String _displayText(Object? safeData) {
    final custom = text;
    if (custom != null && custom.isNotEmpty) return custom;
    if (safeData == null) return isError ? '工具执行失败' : '完成';
    if (safeData is String) return safeData;
    try {
      return const JsonEncoder.withIndent('  ').convert(safeData);
    } catch (_) {
      return safeData.toString();
    }
  }
}

/// 把任意值递归转换成可 JSON 编码的 Map/List/标量。
Object? _sanitize(Object? value) {
  if (value == null || value is String || value is num || value is bool) {
    return value;
  }
  if (value is DateTime) return value.toIso8601String();
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), _sanitize(item)));
  }
  if (value is Iterable) {
    return value.map(_sanitize).toList();
  }
  return value.toString();
}

/// 一个可被 MCP 客户端发现的工具。
class McpTool {
  const McpTool({
    required this.name,
    required this.title,
    required this.description,
    required this.inputSchema,
    required this.handler,
    this.category = '其他',
    this.readOnly = false,
    this.destructive = false,
  });

  final String name;
  final String title;
  final String description;
  final String category;
  final Map<String, Object?> inputSchema;
  final Future<McpToolResult> Function(McpToolCall call) handler;
  final bool readOnly;
  final bool destructive;

  Map<String, Object?> toJson() {
    return {
      'name': name,
      'title': title,
      'description': description,
      'inputSchema': inputSchema,
      'annotations': {
        'title': title,
        'readOnlyHint': readOnly,
        'destructiveHint': destructive,
        'idempotentHint': readOnly,
        'openWorldHint': true,
      },
    };
  }
}
