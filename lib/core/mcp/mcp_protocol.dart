import 'dart:async';

import 'mcp_registry.dart';
import 'mcp_tool.dart';

const String mcpLatestProtocolVersion = '2025-06-18';

const List<String> mcpSupportedProtocolVersions = <String>[
  '2024-11-05',
  '2025-03-26',
  '2025-06-18',
];

/// 一次 MCP Streamable HTTP 会话。
class McpSession {
  McpSession({required this.id});

  final String id;
  String protocolVersion = mcpLatestProtocolVersion;
  bool initialized = false;
  DateTime createdAt = DateTime.now();
  DateTime lastSeenAt = DateTime.now();
}

class McpResourceContent {
  const McpResourceContent({
    required this.uri,
    required this.text,
    this.mimeType = 'text/plain',
  });

  final String uri;
  final String text;
  final String mimeType;

  Map<String, Object?> toJson() => {
    'uri': uri,
    'mimeType': mimeType,
    'text': text,
  };
}

typedef McpResourceListProvider = Future<List<Map<String, Object?>>> Function();
typedef McpResourceReadProvider =
    Future<McpResourceContent?> Function(String uri);

/// 纯 JSON-RPC 2.0 / MCP 协议分发，不依赖 Flutter、不依赖网络。
///
/// HTTP 层只负责鉴权、读取 body 和写回响应，便于做单元测试。
class McpProtocol {
  McpProtocol({
    required this.registry,
    this.serverName = 'zhongyu-toolbox',
    this.serverTitle = '中育Toolbox',
    this.serverVersion = '9.9.9',
    this.instructions = '',
    this.resourceList,
    this.resourceRead,
    this.toolTimeout = const Duration(seconds: 180),
  });

  final McpToolRegistry registry;
  final String serverName;
  final String serverTitle;
  final String serverVersion;
  final String instructions;
  final McpResourceListProvider? resourceList;
  final McpResourceReadProvider? resourceRead;
  final Duration toolTimeout;

  String negotiateProtocolVersion(Object? requested) {
    final value = requested?.toString() ?? '';
    if (mcpSupportedProtocolVersions.contains(value)) return value;
    return mcpLatestProtocolVersion;
  }

  /// 处理单条 JSON-RPC 消息。通知返回 `null`（HTTP 层回 202 无 body）。
  Future<Map<String, Object?>?> handle(
    Map<String, Object?> message,
    McpSession session,
  ) async {
    session.lastSeenAt = DateTime.now();
    final method = message['method'];
    final id = message['id'];
    final isNotification = !message.containsKey('id');

    if (method is! String || method.isEmpty) {
      if (isNotification) return null;
      return _error(id, -32600, 'Invalid Request：缺少 method');
    }

    if (method.startsWith('notifications/')) {
      // initialized / cancelled / progress 等通知不需要 response。
      return null;
    }

    switch (method) {
      case 'initialize':
        return _initialize(id, message, session);
      case 'ping':
        return _result(id, <String, Object?>{});
      case 'tools/list':
        return _result(id, {
          'tools': [for (final tool in registry.tools) tool.toJson()],
        });
      case 'tools/call':
        return _callTool(id, message);
      case 'resources/list':
        return _listResources(id);
      case 'resources/read':
        return _readResource(id, message);
      case 'resources/templates/list':
        return _result(id, {'resourceTemplates': <Object?>[]});
      case 'prompts/list':
        return _result(id, {'prompts': <Object?>[]});
      case 'logging/setLevel':
        return _result(id, <String, Object?>{});
      default:
        if (isNotification) return null;
        return _error(id, -32601, 'Method not found：$method');
    }
  }

  Map<String, Object?> _initialize(
    Object? id,
    Map<String, Object?> message,
    McpSession session,
  ) {
    final params = _paramsOf(message);
    session.protocolVersion = negotiateProtocolVersion(
      params['protocolVersion'],
    );
    session.initialized = true;
    return _result(id, {
      'protocolVersion': session.protocolVersion,
      'capabilities': {
        'tools': {'listChanged': false},
        'resources': {'subscribe': false, 'listChanged': false},
      },
      'serverInfo': {
        'name': serverName,
        'title': serverTitle,
        'version': serverVersion,
      },
      if (instructions.isNotEmpty) 'instructions': instructions,
    });
  }

  Future<Map<String, Object?>> _callTool(
    Object? id,
    Map<String, Object?> message,
  ) async {
    final params = _paramsOf(message);
    final name = (params['name'] ?? '').toString().trim();
    if (name.isEmpty) {
      return _error(id, -32602, 'Invalid params：缺少工具名 name');
    }
    final tool = registry.find(name);
    if (tool == null) {
      return _error(id, -32602, '未知工具：$name');
    }
    final rawArgs = params['arguments'];
    final arguments = rawArgs is Map
        ? rawArgs.map((key, value) => MapEntry(key.toString(), value))
        : <String, Object?>{};
    final call = McpToolCall(arguments);
    try {
      final result = await tool.handler(call).timeout(toolTimeout);
      return _result(id, result.toCallResult());
    } on McpToolException catch (error) {
      return _result(id, McpToolResult.error(error.message).toCallResult());
    } on TimeoutException {
      return _result(
        id,
        McpToolResult.error(
          '工具 $name 执行超时（${toolTimeout.inSeconds} 秒）',
        ).toCallResult(),
      );
    } catch (error) {
      return _result(
        id,
        McpToolResult.error('工具 $name 执行失败：$error').toCallResult(),
      );
    }
  }

  Future<Map<String, Object?>> _listResources(Object? id) async {
    final provider = resourceList;
    if (provider == null) {
      return _result(id, {'resources': <Object?>[]});
    }
    final resources = await provider();
    return _result(id, {
      'resources': [
        for (final resource in resources)
          if (resource['uri'] != null)
            {
              ...resource,
              'name': resource['name'] ?? resource['uri'].toString(),
            },
      ],
    });
  }

  Future<Map<String, Object?>> _readResource(
    Object? id,
    Map<String, Object?> message,
  ) async {
    final provider = resourceRead;
    if (provider == null) {
      return _error(id, -32601, '当前未启用 MCP resources');
    }
    final params = _paramsOf(message);
    final uri = (params['uri'] ?? '').toString().trim();
    if (uri.isEmpty) {
      return _error(id, -32602, 'Invalid params：缺少 uri');
    }
    final content = await provider(uri);
    if (content == null) {
      return _error(id, -32602, '资源不存在：$uri');
    }
    return _result(id, {
      'contents': [content.toJson()],
    });
  }

  Map<String, Object?> _paramsOf(Map<String, Object?> message) {
    final params = message['params'];
    if (params is Map) {
      return params.map((key, value) => MapEntry(key.toString(), value));
    }
    return <String, Object?>{};
  }

  Map<String, Object?> _result(Object? id, Map<String, Object?> result) {
    return {'jsonrpc': '2.0', 'id': id ?? 0, 'result': result};
  }

  Map<String, Object?> _error(
    Object? id,
    int code,
    String message, {
    Object? data,
  }) {
    return {
      'jsonrpc': '2.0',
      'id': id ?? 0,
      'error': {
        'code': code,
        'message': message,
        if (data != null) 'data': data,
      },
    };
  }
}
