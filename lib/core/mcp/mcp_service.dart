import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import 'mcp_android_foreground.dart';
import 'mcp_builtin_tools.dart';
import 'mcp_protocol.dart';
import 'mcp_registry.dart';
import 'mcp_runtime.dart';
import 'mcp_server.dart';
import 'mcp_settings.dart';
import 'mcp_webview_registry.dart';

/// MCP 服务的唯一入口：读取设置、注册工具、启停 HTTP 服务、维护日志。
class McpService extends ChangeNotifier {
  McpService._();

  static final McpService instance = McpService._();

  final McpSettings settings = McpSettings.instance;
  final McpToolRegistry registry = McpToolRegistry.instance;

  McpHttpServer? _server;
  bool _initializing = false;
  bool _initialized = false;

  bool get initialized => _initialized;
  bool get running => _server?.isRunning ?? false;
  int get port => _server?.port ?? McpRuntime.port;
  String get endpoint => running ? _server!.endpoint : '';
  String get token => settings.token;
  List<McpRequestLog> get logs => List.unmodifiable(McpRuntime.logs);
  String? get lastError => McpRuntime.lastError;

  Future<void> init() async {
    if (_initialized || _initializing) return;
    _initializing = true;
    try {
      await settings.init();
      registerBuiltinMcpTools(registry);
      // WebView 注册/加载变化时刷新管理页和主页卡片。
      McpWebViewRegistry.instance.addListener(notifyListeners);
      McpRuntime.reset();
      if (settings.enabled) {
        try {
          await start();
        } catch (error) {
          McpRuntime.lastError = '自动启动失败：$error';
          debugPrint('[MCP] ${McpRuntime.lastError}');
        }
      }
      _initialized = true;
      notifyListeners();
    } finally {
      _initializing = false;
    }
  }

  Future<void> start() async {
    await settings.init();
    registerBuiltinMcpTools(registry);
    if (running) return;
    await _server?.stop();
    final protocol = McpProtocol(
      registry: registry,
      serverName: 'zhongyu-toolbox',
      serverTitle: '${AppConfig.appName} MCP',
      serverVersion: AppConfig.appVersion,
      instructions:
          '这是中育Toolbox 的本地 MCP 服务。工具前缀 tb_，覆盖账号、云笔记、图库、'
          '测评、错题本、专栏、优客畅学、随身答、消息、应用、插件与网页。\n'
          '读取 App 内 WebView 加载的页面：先 tb_webview_list 拿 id，'
          '再 tb_webview_read（format=text 取可见文本，format=html 取原始 HTML），'
          '也可以用 tb_webview_eval 执行 JS、tb_webview_open 打开新网址。\n'
          '写操作会真实修改当前账号的数据，请先向用户确认。',
      resourceList: _listResources,
      resourceRead: _readResource,
    );
    final server = McpHttpServer(
      protocol: protocol,
      token: settings.token,
      onLog: (log) {
        McpRuntime.addLog(log);
        notifyListeners();
      },
    );
    final boundPort = await server.start(port: settings.port);
    _server = server;
    McpRuntime.running = true;
    McpRuntime.port = boundPort;
    McpRuntime.startedAt = DateTime.now();
    McpRuntime.lastError = null;
    await ensureAndroidForeground();
    notifyListeners();
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    await server?.stop();
    if (Platform.isAndroid) {
      await McpAndroidForeground.stop();
    }
    McpRuntime.running = false;
    McpRuntime.port = 0;
    McpRuntime.startedAt = null;
    notifyListeners();
  }

  /// 安卓：确保前台保活服务在跑。
  ///
  /// App 启动时 Flutter 引擎可能还没进入前台，`startForegroundService` 会被
  /// Android 12+ 拒绝；首帧渲染后再调用一次，管理页的「重试前台服务」也走这里。
  Future<void> ensureAndroidForeground() async {
    if (!Platform.isAndroid || !running) return;
    final foreground = await McpAndroidForeground.start(
      port: port,
      overlay: settings.androidOverlay,
    );
    if (!foreground) {
      debugPrint('[MCP] Android 前台保活服务未启动');
    }
  }

  Future<void> restart() async {
    await stop();
    await start();
  }

  Future<void> setEnabled(bool value) async {
    await settings.setEnabled(value);
    if (value) {
      await start();
    } else {
      await stop();
    }
    notifyListeners();
  }

  Future<void> setPort(int port) async {
    await settings.setPort(port);
    if (running) await restart();
    notifyListeners();
  }

  /// 只在 Android 生效：切换运行中的悬浮窗；未运行则只保存偏好。
  Future<void> setAndroidOverlay(bool value) async {
    await settings.setAndroidOverlay(value);
    if (Platform.isAndroid && running) {
      await McpAndroidForeground.setOverlayEnabled(value);
    }
    notifyListeners();
  }

  Future<String> regenerateToken() async {
    final token = await settings.regenerateToken();
    if (running) await restart();
    notifyListeners();
    return token;
  }

  void clearLogs() {
    McpRuntime.logs.clear();
    notifyListeners();
  }

  Future<List<Map<String, Object?>>> _listResources() async {
    final entries = McpWebViewRegistry.instance.entries
        .where((entry) => entry.alive)
        .toList();
    return [
      for (final entry in entries) ...[
        {
          'uri': 'webview://${entry.id}/text',
          'name': 'WebView #${entry.id} ${entry.title}（文本）',
          'description': entry.url,
          'mimeType': 'text/plain',
        },
        {
          'uri': 'webview://${entry.id}/html',
          'name': 'WebView #${entry.id} ${entry.title}（HTML）',
          'description': entry.url,
          'mimeType': 'text/html',
        },
      ],
    ];
  }

  Future<McpResourceContent?> _readResource(String uri) async {
    final parsed = Uri.tryParse(uri);
    if (parsed == null || parsed.scheme != 'webview') return null;
    final id = int.tryParse(parsed.host);
    if (id == null) return null;
    final entry = McpWebViewRegistry.instance.findById(id);
    if (entry == null) return null;
    final format = parsed.pathSegments.isEmpty
        ? 'text'
        : parsed.pathSegments.first.toLowerCase();
    final content = await McpWebViewRegistry.instance.read(entry);
    if (format == 'html') {
      return McpResourceContent(
        uri: uri,
        text: content.html,
        mimeType: 'text/html',
      );
    }
    if (format == 'text') {
      return McpResourceContent(
        uri: uri,
        text: content.text,
        mimeType: 'text/plain',
      );
    }
    return null;
  }
}
