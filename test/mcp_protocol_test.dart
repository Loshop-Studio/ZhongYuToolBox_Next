import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:zhongyu_toolbox/core/mcp/mcp_protocol.dart';
import 'package:zhongyu_toolbox/core/mcp/mcp_registry.dart';
import 'package:zhongyu_toolbox/core/mcp/mcp_server.dart';
import 'package:zhongyu_toolbox/core/mcp/mcp_tool.dart';
import 'package:zhongyu_toolbox/core/mcp/mcp_tool_utils.dart';

void main() {
  late McpToolRegistry registry;

  setUp(() {
    registry = McpToolRegistry();
    registry.registerAll([
      mcpTool(
        name: 'echo',
        title: '回显',
        description: '回显参数',
        category: '测试',
        properties: {'text': strProp('要回显的文本')},
        required: ['text'],
        readOnly: true,
        run: (call) => {
          'text': call.requireString('text'),
          'length': call.requireString('text').length,
        },
      ),
      mcpTool(
        name: 'async_echo',
        title: '异步回显',
        description: '异步回显',
        category: '测试',
        run: (call) async => {'value': call.raw('value')},
      ),
      mcpTool(
        name: 'boom',
        title: '失败工具',
        description: '用于测试错误结果',
        category: '测试',
        run: (call) => throw McpToolException('故意失败'),
      ),
    ]);
  });

  McpProtocol buildProtocol() {
    return McpProtocol(
      registry: registry,
      instructions: '测试说明',
      resourceList: () async => [
        {'uri': 'webview://1/text', 'name': '页面文本', 'mimeType': 'text/plain'},
      ],
      resourceRead: (uri) async => McpResourceContent(
        uri: uri,
        text: uri.endsWith('/html') ? '<html>hi</html>' : 'hello',
        mimeType: uri.endsWith('/html') ? 'text/html' : 'text/plain',
      ),
    );
  }

  Map<String, Object?> request(
    String method, {
    Object? id = 1,
    Map<String, Object?>? params,
  }) {
    return {
      'jsonrpc': '2.0',
      if (id != null) 'id': id,
      'method': method,
      if (params != null) 'params': params,
    };
  }

  test('initialize 协商协议版本并声明能力', () async {
    final protocol = buildProtocol();
    final session = McpSession(id: 's1');
    final response = await protocol.handle(
      request(
        'initialize',
        params: {
          'protocolVersion': '2025-03-26',
          'capabilities': <String, Object?>{},
          'clientInfo': {'name': 'test'},
        },
      ),
      session,
    );
    final result = response!['result'] as Map<String, Object?>;
    expect(result['protocolVersion'], '2025-03-26');
    expect(result['instructions'], '测试说明');
    final capabilities = result['capabilities'] as Map<String, Object?>;
    expect(capabilities.containsKey('tools'), isTrue);
    expect(capabilities.containsKey('resources'), isTrue);
    expect(session.initialized, isTrue);
  });

  test('tools/list 返回工具与 inputSchema', () async {
    final protocol = buildProtocol();
    final session = McpSession(id: 's1');
    final response = await protocol.handle(request('tools/list'), session);
    final tools =
        (response!['result'] as Map<String, Object?>)['tools'] as List;
    expect(tools, hasLength(3));
    final echo = tools.cast<Map<String, Object?>>().firstWhere(
      (tool) => tool['name'] == 'echo',
    );
    final schema = echo['inputSchema'] as Map<String, Object?>;
    expect(schema['type'], 'object');
    expect((schema['properties'] as Map).containsKey('text'), isTrue);
    expect(schema['required'], contains('text'));
  });

  test('tools/call 支持同步工具并返回 structuredContent', () async {
    final protocol = buildProtocol();
    final session = McpSession(id: 's1');
    final response = await protocol.handle(
      request(
        'tools/call',
        params: {
          'name': 'echo',
          'arguments': {'text': '你好'},
        },
      ),
      session,
    );
    final result = response!['result'] as Map<String, Object?>;
    expect(result['isError'], isFalse);
    final content = (result['content'] as List).first as Map<String, Object?>;
    expect(content['type'], 'text');
    expect(content['text'], contains('你好'));
    final structured = result['structuredContent'] as Map<String, Object?>;
    expect(structured['length'], 2);
  });

  test('tools/call 支持异步工具', () async {
    final protocol = buildProtocol();
    final response = await protocol.handle(
      request(
        'tools/call',
        params: {
          'name': 'async_echo',
          'arguments': {'value': 42},
        },
      ),
      McpSession(id: 's1'),
    );
    final structured =
        (response!['result'] as Map<String, Object?>)['structuredContent']
            as Map<String, Object?>;
    expect(structured['value'], 42);
  });

  test('工具异常返回 isError 而不是协议错误', () async {
    final protocol = buildProtocol();
    final response = await protocol.handle(
      request('tools/call', params: {'name': 'boom', 'arguments': {}}),
      McpSession(id: 's1'),
    );
    final result = response!['result'] as Map<String, Object?>;
    expect(result['isError'], isTrue);
    final content = (result['content'] as List).first as Map<String, Object?>;
    expect(content['text'], contains('故意失败'));
  });

  test('未知工具与未知方法返回 JSON-RPC 错误', () async {
    final protocol = buildProtocol();
    final session = McpSession(id: 's1');
    final unknownTool = await protocol.handle(
      request('tools/call', params: {'name': 'nope', 'arguments': {}}),
      session,
    );
    expect(((unknownTool!['error'] as Map<String, Object?>)['code']), -32602);
    final unknownMethod = await protocol.handle(
      request('nope/method'),
      session,
    );
    expect(((unknownMethod!['error'] as Map<String, Object?>)['code']), -32601);
  });

  test('通知不返回响应', () async {
    final protocol = buildProtocol();
    final response = await protocol.handle(
      request('notifications/initialized', id: null),
      McpSession(id: 's1'),
    );
    expect(response, isNull);
  });

  test('resources/list 与 resources/read', () async {
    final protocol = buildProtocol();
    final session = McpSession(id: 's1');
    final list = await protocol.handle(request('resources/list'), session);
    final resources =
        (list!['result'] as Map<String, Object?>)['resources'] as List;
    expect(resources, hasLength(1));
    expect(
      (resources.first as Map<String, Object?>)['uri'],
      'webview://1/text',
    );

    final read = await protocol.handle(
      request('resources/read', params: {'uri': 'webview://1/html'}),
      session,
    );
    final contents =
        (read!['result'] as Map<String, Object?>)['contents'] as List;
    final content = contents.first as Map<String, Object?>;
    expect(content['mimeType'], 'text/html');
    expect(content['text'], '<html>hi</html>');
  });

  test('注册表拒绝非法或重复工具名', () {
    expect(
      () => registry.register(
        McpTool(
          name: 'bad name',
          title: 'bad',
          description: 'bad',
          inputSchema: const {'type': 'object'},
          handler: (call) async => McpToolResult.ok(),
        ),
      ),
      throwsArgumentError,
    );
    expect(
      () => registry.register(
        McpTool(
          name: 'echo',
          title: 'dup',
          description: 'dup',
          inputSchema: const {'type': 'object'},
          handler: (call) async => McpToolResult.ok(),
        ),
      ),
      throwsStateError,
    );
  });

  group('HTTP 传输', () {
    late McpHttpServer server;

    setUp(() async {
      server = McpHttpServer(protocol: buildProtocol(), token: 'test-token');
      await server.start(port: 0);
    });

    tearDown(() async {
      await server.stop();
    });

    Future<HttpClientResponse> send(
      String method,
      String path, {
      String? body,
      bool auth = true,
      Map<String, String>? headers,
    }) async {
      final client = HttpClient();
      try {
        final request = await client.openUrl(
          method,
          Uri.parse('http://127.0.0.1:${server.port}$path'),
        );
        if (auth) {
          request.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer test-token',
          );
        }
        headers?.forEach(request.headers.set);
        if (body != null) {
          request.headers.contentType = ContentType.json;
          request.write(body);
        }
        return await request.close();
      } finally {
        client.close(force: false);
      }
    }

    test('未授权返回 401', () async {
      final response = await send('POST', '/mcp', body: '{}', auth: false);
      expect(response.statusCode, 401);
      await response.drain<void>();
    });

    test('initialize → tools/list → tools/call', () async {
      final init = await send(
        'POST',
        '/mcp',
        body: jsonEncode(
          request(
            'initialize',
            params: {
              'protocolVersion': mcpLatestProtocolVersion,
              'capabilities': <String, Object?>{},
              'clientInfo': {'name': 'test'},
            },
          ),
        ),
      );
      expect(init.statusCode, 200);
      final session = init.headers.value('mcp-session-id');
      expect(session, isNotNull);
      final initBody =
          jsonDecode(await utf8.decodeStream(init)) as Map<String, Object?>;
      expect(initBody.containsKey('result'), isTrue);

      final list = await send(
        'POST',
        '/mcp',
        body: jsonEncode(request('tools/list', id: 2)),
        headers: {'Mcp-Session-Id': session!},
      );
      expect(list.statusCode, 200);
      final listBody =
          jsonDecode(await utf8.decodeStream(list)) as Map<String, Object?>;
      expect(
        ((listBody['result'] as Map<String, Object?>)['tools'] as List),
        hasLength(3),
      );

      final call = await send(
        'POST',
        '/mcp',
        body: jsonEncode(
          request(
            'tools/call',
            id: 3,
            params: {
              'name': 'echo',
              'arguments': {'text': 'http'},
            },
          ),
        ),
        headers: {'Mcp-Session-Id': session},
      );
      final callBody =
          jsonDecode(await utf8.decodeStream(call)) as Map<String, Object?>;
      final result = callBody['result'] as Map<String, Object?>;
      expect(result['isError'], isFalse);
    });

    test('批量请求逐个响应', () async {
      final response = await send(
        'POST',
        '/mcp',
        body: jsonEncode([
          request('ping', id: 1),
          request('tools/list', id: 2),
        ]),
      );
      expect(response.statusCode, 200);
      final body = jsonDecode(await utf8.decodeStream(response)) as List;
      expect(body, hasLength(2));
    });

    test('通知返回 202 且无 body', () async {
      final response = await send(
        'POST',
        '/mcp',
        body: jsonEncode(request('notifications/initialized', id: null)),
      );
      expect(response.statusCode, 202);
      final body = await utf8.decodeStream(response);
      expect(body, isEmpty);
    });

    test('GET /mcp 返回 405，GET /health 返回 200', () async {
      final mcp = await send('GET', '/mcp');
      expect(mcp.statusCode, 405);
      await mcp.drain<void>();

      final health = await send('GET', '/health');
      expect(health.statusCode, 200);
      final body =
          jsonDecode(await utf8.decodeStream(health)) as Map<String, Object?>;
      expect(body['ok'], isTrue);
      expect(body['tools'], 3);
    });

    test('支持查询串令牌与尾斜杠端点', () async {
      final client = HttpClient();
      final request = await client.postUrl(
        Uri.parse('http://127.0.0.1:${server.port}/mcp/?token=test-token'),
      );
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'jsonrpc': '2.0', 'id': 9, 'method': 'ping'}));
      final response = await request.close();
      expect(response.statusCode, 200);
      final body =
          jsonDecode(await utf8.decodeStream(response)) as Map<String, Object?>;
      expect(body['result'], isNotNull);
      client.close(force: true);
    });

    test('错误 JSON 返回 400 与 Parse error', () async {
      final response = await send('POST', '/mcp', body: '{oops');
      expect(response.statusCode, 400);
      final body =
          jsonDecode(await utf8.decodeStream(response)) as Map<String, Object?>;
      expect(((body['error'] as Map<String, Object?>)['code']), -32700);
    });
  });
}
