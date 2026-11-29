import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'mcp_protocol.dart';

/// 一次 MCP HTTP 请求的日志（管理页展示最近若干条）。
class McpRequestLog {
  McpRequestLog({
    required this.time,
    required this.httpMethod,
    required this.path,
    required this.status,
    required this.duration,
    this.rpcMethod = '',
    this.toolName = '',
    this.error = '',
    this.remote = '',
  });

  final DateTime time;
  final String httpMethod;
  final String path;
  final int status;
  final Duration duration;
  final String rpcMethod;
  final String toolName;
  final String error;
  final String remote;

  bool get isError => status >= 400 || error.isNotEmpty;

  Map<String, Object?> toJson() => {
    'time': time.toIso8601String(),
    'httpMethod': httpMethod,
    'path': path,
    'status': status,
    'durationMs': duration.inMilliseconds,
    'rpcMethod': rpcMethod,
    'toolName': toolName,
    'error': error,
    'remote': remote,
  };
}

/// 本地 MCP Streamable HTTP 服务。
///
/// - 只监听 `127.0.0.1`（回环地址），不对外网暴露；
/// - 每次请求校验 Bearer token / `X-MCP-Token` / `?token=`；
/// - POST `/mcp` 处理 JSON-RPC（支持批量），GET `/mcp` 按规范返回 405；
/// - `/` 与 `/health` 提供无敏感信息的自检页，方便用户用浏览器确认服务在跑。
class McpHttpServer {
  McpHttpServer({
    required this.protocol,
    required this.token,
    this.onLog,
    this.maxBodyBytes = 8 * 1024 * 1024,
  });

  final McpProtocol protocol;
  final String token;
  final void Function(McpRequestLog log)? onLog;
  final int maxBodyBytes;

  HttpServer? _server;
  int _port = 0;
  int _requestCount = 0;
  int _sessionSeq = 0;
  final Map<String, McpSession> _sessions = <String, McpSession>{};

  bool get isRunning => _server != null;
  int get port => _port;
  int get requestCount => _requestCount;
  String get endpoint => 'http://127.0.0.1:$_port/mcp';

  Future<int> start({required int port}) async {
    await stop();
    final candidates = <int>[
      if (port > 0) ...List<int>.generate(10, (index) => port + index),
      0,
    ];
    Object? lastError;
    for (final candidate in candidates) {
      try {
        final server = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          candidate,
          shared: false,
        );
        server.autoCompress = true;
        _server = server;
        _port = server.port;
        server.listen(_handleSafely);
        return _port;
      } on SocketException catch (error) {
        lastError = error;
        continue;
      }
    }
    throw StateError(
      'MCP 服务启动失败：端口 $port 及其后 9 个端口均不可用'
      '${lastError == null ? '' : '（$lastError）'}',
    );
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _port = 0;
    _sessions.clear();
    if (server != null) {
      await server.close(force: true);
    }
  }

  void _handleSafely(HttpRequest request) {
    unawaited(_handle(request));
  }

  Future<void> _handle(HttpRequest request) async {
    final stopwatch = Stopwatch()..start();
    var status = 0;
    var errorText = '';
    var rpcMethod = '';
    var toolName = '';
    try {
      final rawPath = request.uri.path;
      final path = rawPath.length > 1 && rawPath.endsWith('/')
          ? rawPath.substring(0, rawPath.length - 1)
          : rawPath;
      _applyCors(request.response);
      if (request.method == 'OPTIONS') {
        status = 204;
        request.response.statusCode = 204;
        await request.response.close();
        return;
      }
      if (path == '/' && request.method == 'GET') {
        status = 200;
        await _writeHtml(request.response, _statusPage());
        return;
      }
      if (path == '/health' && request.method == 'GET') {
        status = 200;
        await _writeJson(request.response, {
          'ok': true,
          'name': 'zhongyu-toolbox-mcp',
          'version': protocol.serverVersion,
          'protocolVersion': mcpLatestProtocolVersion,
          'tools': protocol.registry.length,
          'authRequired': true,
        });
        return;
      }
      if (path != '/mcp') {
        status = 404;
        await _writeJson(request.response, {
          'error': 'not_found',
          'message': 'MCP 端点为 /mcp',
        }, statusCode: 404);
        return;
      }
      if (!_isAuthorized(request)) {
        status = 401;
        errorText = 'unauthorized';
        request.response.headers.set(
          HttpHeaders.wwwAuthenticateHeader,
          'Bearer realm="zhongyu-toolbox-mcp"',
        );
        await _writeJson(request.response, {
          'error': 'unauthorized',
          'message': '缺少或错误的 MCP 令牌。请在 中育Toolbox → MCP 服务 页面复制完整地址与请求头。',
        }, statusCode: 401);
        return;
      }
      if (request.method == 'GET') {
        status = 405;
        request.response.headers.set(HttpHeaders.allowHeader, 'POST, DELETE');
        await _writeJson(request.response, {
          'error': 'method_not_allowed',
          'message': '本服务使用 Streamable HTTP（POST /mcp），不提供 SSE GET',
        }, statusCode: 405);
        return;
      }
      if (request.method == 'DELETE') {
        final sessionId = request.headers.value('mcp-session-id');
        if (sessionId != null) _sessions.remove(sessionId);
        status = 200;
        await _writeJson(request.response, {'ok': true});
        return;
      }
      if (request.method != 'POST') {
        status = 405;
        request.response.headers.set(HttpHeaders.allowHeader, 'POST, DELETE');
        await _writeJson(request.response, {
          'error': 'method_not_allowed',
        }, statusCode: 405);
        return;
      }

      final body = await _readBody(request);
      Object? decoded;
      try {
        decoded = body.trim().isEmpty ? null : jsonDecode(body);
      } on FormatException catch (error) {
        status = 400;
        errorText = 'parse_error';
        await _writeJson(
          request.response,
          _rpcError(null, -32700, 'Parse error：${error.message}'),
          statusCode: 400,
        );
        return;
      }
      if (decoded == null) {
        status = 400;
        errorText = 'empty_body';
        await _writeJson(
          request.response,
          _rpcError(null, -32600, 'Invalid Request：body 为空'),
          statusCode: 400,
        );
        return;
      }

      final messages = decoded is List ? decoded : <Object?>[decoded];
      if (messages.isEmpty) {
        status = 400;
        await _writeJson(
          request.response,
          _rpcError(null, -32600, 'Invalid Request：空批量请求'),
          statusCode: 400,
        );
        return;
      }
      final session = _sessionFor(request, messages);
      final responses = <Object?>[];
      for (final item in messages) {
        if (item is! Map) {
          responses.add(_rpcError(null, -32600, 'Invalid Request：消息必须是对象'));
          continue;
        }
        final message = item.map(
          (key, value) => MapEntry(key.toString(), value),
        );
        final method = (message['method'] ?? '').toString();
        if (method.isNotEmpty && rpcMethod.isEmpty) rpcMethod = method;
        if (method == 'tools/call') {
          final params = message['params'];
          if (params is Map && params['name'] != null) {
            toolName = params['name'].toString();
          }
        }
        final response = await protocol.handle(message, session);
        if (response != null) responses.add(response);
      }
      _requestCount++;
      _pruneSessions();
      request.response.headers.set('Mcp-Session-Id', session.id);
      request.response.headers.set(
        'MCP-Protocol-Version',
        session.protocolVersion,
      );
      status = responses.isEmpty ? 202 : 200;
      if (responses.isEmpty) {
        request.response.statusCode = 202;
        await request.response.close();
        return;
      }
      await _writeJson(
        request.response,
        responses.length == 1 ? responses.first : responses,
      );
    } catch (error, stackTrace) {
      errorText = '$error';
      final isTooLarge = error is McpToolHttpError;
      status = status == 0 ? (isTooLarge ? 413 : 500) : status;
      stderr.writeln('[MCP] 请求处理失败: $error\n$stackTrace');
      try {
        await _writeJson(request.response, {
          'error': isTooLarge ? 'payload_too_large' : 'internal_error',
          'message': isTooLarge
              ? '请求体超过 ${maxBodyBytes ~/ (1024 * 1024)} MB 限制'
              : 'MCP 服务内部错误：$error',
        }, statusCode: status);
      } catch (_) {
        // 响应可能已经关闭
      }
    } finally {
      stopwatch.stop();
      onLog?.call(
        McpRequestLog(
          time: DateTime.now(),
          httpMethod: request.method,
          path: request.uri.path,
          status: status,
          duration: stopwatch.elapsed,
          rpcMethod: rpcMethod,
          toolName: toolName,
          error: errorText,
          remote: request.connectionInfo?.remoteAddress.address ?? '',
        ),
      );
    }
  }

  McpSession _sessionFor(HttpRequest request, List<Object?> messages) {
    final headerId = request.headers.value('mcp-session-id');
    if (headerId != null && headerId.isNotEmpty) {
      final existing = _sessions[headerId];
      if (existing != null) return existing;
    }
    _sessionSeq++;
    final id =
        '${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}-'
        '$_sessionSeq';
    final session = McpSession(id: id);
    _sessions[id] = session;
    return session;
  }

  void _pruneSessions() {
    if (_sessions.length <= 64) return;
    final ordered = _sessions.values.toList()
      ..sort((a, b) => a.lastSeenAt.compareTo(b.lastSeenAt));
    for (final session in ordered.take(_sessions.length - 64)) {
      _sessions.remove(session.id);
    }
  }

  bool _isAuthorized(HttpRequest request) {
    if (token.isEmpty) return false;
    final header = request.headers.value('authorization');
    if (header != null && header.toLowerCase().startsWith('bearer ')) {
      final value = header.substring(7).trim();
      if (_secureEquals(value, token)) return true;
    }
    final tokenHeader = request.headers.value('x-mcp-token');
    if (tokenHeader != null && _secureEquals(tokenHeader.trim(), token)) {
      return true;
    }
    final queryToken = request.uri.queryParameters['token'];
    if (queryToken != null && _secureEquals(queryToken, token)) return true;
    return false;
  }

  bool _secureEquals(String left, String right) {
    if (left.length != right.length) return false;
    var diff = 0;
    for (var index = 0; index < left.length; index++) {
      diff |= left.codeUnitAt(index) ^ right.codeUnitAt(index);
    }
    return diff == 0;
  }

  Future<String> _readBody(HttpRequest request) async {
    final declared = request.contentLength;
    if (declared > maxBodyBytes) {
      throw McpToolHttpError('请求体过大（$declared 字节）');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request) {
      builder.add(chunk);
      if (builder.length > maxBodyBytes) {
        throw McpToolHttpError('请求体过大');
      }
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  void _applyCors(HttpResponse response) {
    response.headers.set('Access-Control-Allow-Origin', '*');
    response.headers.set(
      'Access-Control-Allow-Headers',
      'Content-Type, Authorization, X-MCP-Token, Mcp-Session-Id, '
          'MCP-Protocol-Version, Accept',
    );
    response.headers.set(
      'Access-Control-Allow-Methods',
      'GET, POST, DELETE, OPTIONS',
    );
    response.headers.set(
      'Access-Control-Expose-Headers',
      'Mcp-Session-Id, MCP-Protocol-Version',
    );
  }

  Future<void> _writeJson(
    HttpResponse response,
    Object? payload, {
    int statusCode = 200,
  }) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType(
      'application',
      'json',
      charset: 'utf-8',
    );
    response.write(jsonEncode(payload));
    await response.close();
  }

  Future<void> _writeHtml(HttpResponse response, String html) async {
    response.statusCode = 200;
    response.headers.contentType = ContentType.html;
    response.write(html);
    await response.close();
  }

  Map<String, Object?> _rpcError(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    'id': id ?? 0,
    'error': {'code': code, 'message': message},
  };

  String _statusPage() {
    final toolCount = protocol.registry.length;
    return '''<!DOCTYPE html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>中育Toolbox · MCP</title>
<style>
  body { font-family: -apple-system, "Segoe UI", "Microsoft YaHei", sans-serif;
         background:#f7f8fa; color:#1b1f24; margin:0; padding:32px; }
  .card { max-width:720px; margin:0 auto; background:#fff; border:1px solid #e3e6ea;
          border-radius:16px; padding:28px; }
  h1 { margin:0 0 6px; font-size:24px; }
  .ok { color:#18794e; font-weight:600; }
  code { background:#f1f3f5; padding:2px 6px; border-radius:6px;
         font-family: ui-monospace, Consolas, monospace; }
  .row { margin:14px 0; line-height:1.7; }
  .muted { color:#69707a; }
  ul { padding-left:20px; line-height:1.9; }
</style></head>
<body><div class="card">
  <h1>中育Toolbox · MCP 服务</h1>
  <div class="row ok">● 正在运行</div>
  <div class="row">端点：<code>http://127.0.0.1:$_port/mcp</code></div>
  <div class="row">工具：<b>$toolCount</b> 个　请求：<b>$_requestCount</b> 次</div>
  <div class="row muted">浏览器直接打开 /mcp 只会得到 405，这是 Streamable HTTP 的正常行为。
  请在 MCP 客户端里填写端点，并在请求头带上
  <code>Authorization: Bearer &lt;令牌&gt;</code>；完整地址与令牌请回到 App 的
  「主页 → MCP 服务」查看。</div>
  <div class="row muted">服务仅监听本机回环地址 127.0.0.1，不会暴露到局域网或公网。</div>
  <ul>
    <li>POST /mcp —— JSON-RPC 2.0（initialize / tools/list / tools/call / resources/read）</li>
    <li>GET /health —— 无敏感信息的健康检查</li>
    <li>DELETE /mcp —— 结束会话</li>
  </ul>
</div></body></html>''';
  }
}

class McpToolHttpError implements Exception {
  McpToolHttpError(this.message);

  final String message;

  @override
  String toString() => message;
}
