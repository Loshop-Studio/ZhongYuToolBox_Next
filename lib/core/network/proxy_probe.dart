import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 代理连通性检测：先建立 TCP 连接，再用 CONNECT 握手确认对端确实是
/// HTTP 代理（而不只是某个碰巧开着的端口）。
abstract final class ProxyProbe {
  static const Duration _timeout = Duration(seconds: 6);

  /// 握手用的目标站点；只用来确认代理可以建立隧道。
  static const String _probeTarget = 'www.baidu.com:443';

  /// 返回 null 表示代理可用，否则返回失败原因。
  static Future<String?> check({
    required String host,
    required int port,
    String username = '',
    String password = '',
  }) async {
    Socket? socket;
    try {
      socket = await Socket.connect(host, port, timeout: _timeout);
      final request = StringBuffer()
        ..write('CONNECT $_probeTarget HTTP/1.1\r\n')
        ..write('Host: $_probeTarget\r\n');
      if (username.isNotEmpty) {
        final token = base64Encode(utf8.encode('$username:$password'));
        request.write('Proxy-Authorization: Basic $token\r\n');
      }
      request.write('Connection: keep-alive\r\n\r\n');
      socket.write(request);
      await socket.flush();

      final header = await _readHeader(socket);
      final statusLine = header.split('\r\n').first.trim();
      final match = RegExp(
        r'^HTTP/\d(?:\.\d)?\s+(\d{3})',
      ).firstMatch(statusLine);
      if (match == null) return '代理返回了无法识别的响应';
      final code = int.parse(match.group(1)!);
      if (code == 200) return null;
      if (code == 407) return '代理要求认证，请检查用户名和密码';
      return '代理拒绝连接（HTTP $code）';
    } on SocketException catch (error) {
      final message = error.message;
      return '无法连接代理：${message.isEmpty ? '网络不可达' : message}';
    } on TimeoutException {
      return '连接代理超时';
    } catch (error) {
      return '检测失败：$error';
    } finally {
      socket?.destroy();
    }
  }

  static Future<String> _readHeader(Socket socket) async {
    final iterator = StreamIterator<String>(
      socket.cast<List<int>>().transform(
        const Utf8Decoder(allowMalformed: true),
      ),
    );
    final buffer = StringBuffer();
    try {
      while (await iterator.moveNext().timeout(_timeout)) {
        buffer.write(iterator.current);
        final text = buffer.toString();
        if (text.contains('\r\n\r\n') || text.length > 8192) return text;
      }
    } finally {
      await iterator.cancel();
    }
    return buffer.toString();
  }
}
