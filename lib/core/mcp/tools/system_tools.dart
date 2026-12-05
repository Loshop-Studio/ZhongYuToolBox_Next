import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../config/app_config.dart';
import '../../crypto/zy_aes.dart';
import '../../network/api_client.dart';
import '../../storage/session_manager.dart';
import '../../../data/api/tb_api.dart';
import '../../mcp/mcp_navigation.dart';
import '../../mcp/mcp_protocol.dart';
import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_runtime.dart';
import '../../mcp/mcp_settings.dart';
import '../../mcp/mcp_tool.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../mcp/mcp_webview_registry.dart';
import '../../mcp/mcp_android_foreground.dart';

/// 系统 / 账号 / 调试类工具。
void registerSystemTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_app_status',
      title: 'App 与登录状态',
      description:
          '查看中育Toolbox 当前登录账号、学校、服务器、版本、MCP 运行状态、'
          '工具数量与已注册 WebView 数量。不会返回密码或 token。',
      category: '系统',
      readOnly: true,
      run: (call) => _appStatus(),
    ),
    mcpTool(
      name: 'tb_app_mcp_info',
      title: 'MCP 服务信息',
      description: '查看 MCP 端点、协议版本、工具分类数量与 WebView 读取方式。',
      category: '系统',
      readOnly: true,
      run: (call) => _mcpInfo(),
    ),
    mcpTool(
      name: 'tb_app_navigate',
      title: '打开 App 页面',
      description:
          '在 App 内导航到指定路由（会切换界面，用户可见）。适合打开只有 UI 的功能，'
          '例如 /mcp、/settings、/note-editor、/pdf-import、/resources、/study、/qa、'
          '/screenshot-assistant、/dev、/downloads、/linspirer、/questionnaire、/net-read。',
      category: '系统',
      properties: {
        'route': strProp('App 内路由，必须以 / 开头，例如 /resources 或 /study'),
        'query': objectProp('查询参数，例如 {"tab": "gallery"}'),
        'replace': boolProp('是否替换当前页面（默认 push，保留返回栈）'),
      },
      required: ['route'],
      run: (call) {
        final raw = call.requireString('route', example: '/resources');
        if (!raw.startsWith('/')) {
          throw McpToolException('route 必须以 / 开头');
        }
        final parsed = Uri.tryParse(raw);
        if (parsed == null) throw McpToolException('route 不是合法路径');
        final query = <String, String>{
          ...parsed.queryParameters,
          for (final entry in call.mapOr('query', const {}).entries)
            if (entry.value != null) entry.key: '${entry.value}',
        };
        final location = Uri(
          path: parsed.path,
          queryParameters: query.isEmpty ? null : query,
          fragment: parsed.fragment.isEmpty ? null : parsed.fragment,
        ).toString();
        McpNavigation.open(location, replace: call.boolOr('replace'));
        return {'ok': true, 'route': location};
      },
    ),
    mcpTool(
      name: 'tb_app_back',
      title: '返回上一页',
      description: '关闭 App 当前页面/弹层，等同于系统返回。',
      category: '系统',
      run: (call) {
        final ok = McpNavigation.goBack();
        return {'ok': ok};
      },
    ),
    mcpTool(
      name: 'tb_api_request',
      title: '调用中育接口',
      description:
          '直接以当前登录身份调用学校接口（自动带 Bearer、401 自动恢复）。'
          '这是未建模功能的兜底通道：path 可以是 /api/... 相对路径，也可以是完整 URL。',
      category: '系统',
      properties: {
        'path': strProp('接口路径，例如 /api/services/app/User/GetInfoAsync'),
        'method': strProp(
          'HTTP 方法',
          enumValues: ['GET', 'POST', 'PUT', 'DELETE', 'PATCH'],
          defaultValue: 'GET',
        ),
        'body': objectProp('请求体；传对象会自动 JSON 序列化，传字符串则原样发送'),
        'query': objectProp('查询参数'),
        'baseUrl': strProp('可选的接口根地址，默认当前学校 apiBaseUrl'),
        'skipAuth': boolProp('不携带登录令牌（公开接口）'),
        'headers': objectProp('额外请求头'),
        'maxChars': intProp('响应文本最大长度（仅字符串响应）', defaultValue: 100000),
      },
      required: ['path'],
      run: (call) async {
        final method = call.stringOr('method', 'GET').toUpperCase();
        final body = call.raw('body');
        final data = await ApiClient.instance.request(
          call.requireString('path'),
          method: method,
          baseUrl: call.optString('baseUrl'),
          skipAuth: call.boolOr('skipAuth'),
          query: call.optMap('query'),
          headers: call
              .mapOr('headers', const {})
              .map((key, value) => MapEntry(key, '$value')),
          data: body is Map || body is List ? jsonEncode(body) : body,
        );
        final maxChars = call.intOr('maxChars', 100000);
        if (data is String && maxChars > 0 && data.length > maxChars) {
          return {
            'truncated': true,
            'length': data.length,
            'text': data.substring(0, maxChars),
          };
        }
        return data;
      },
    ),
    mcpTool(
      name: 'tb_api_get_text',
      title: '获取接口原始文本',
      description:
          '以当前登录身份 GET 一个地址并返回原始文本/HTML，不经过 JSON 解析。'
          '适合官方题目页 /Question/View/{id}?showAnalysis=true。',
      category: '系统',
      properties: {
        'path': strProp('接口路径或完整 URL'),
        'baseUrl': strProp('可选接口根地址'),
        'skipAuth': boolProp('不携带登录令牌'),
        'maxChars': intProp('返回的最大字符数，0 表示不截断', defaultValue: 200000),
      },
      required: ['path'],
      run: (call) async {
        final text = await ApiClient.instance.getText(
          call.requireString('path'),
          baseUrl: call.optString('baseUrl'),
          skipAuth: call.boolOr('skipAuth'),
        );
        final maxChars = call.intOr('maxChars', 200000);
        final truncated = maxChars > 0 && text.length > maxChars;
        return McpToolResult(
          data: {
            'length': text.length,
            'truncated': truncated,
            'text': truncated ? text.substring(0, maxChars) : text,
          },
          text: truncated ? text.substring(0, maxChars) : text,
        );
      },
    ),
    mcpTool(
      name: 'tb_dev_aes_key',
      title: '生成云笔记 AES 密钥',
      description: '按日期生成中育云笔记 AES-ECB 密钥（默认今天），用于调试密文。',
      category: '开发者',
      properties: {'date': strProp('日期，格式 yyyy-MM-dd；省略表示今天')},
      readOnly: true,
      run: (call) {
        final date = _parseDate(call.optString('date'));
        final key = generateZyAesKeyFor(date);
        return {'date': _formatDate(date), 'key': key};
      },
    ),
    mcpTool(
      name: 'tb_dev_decrypt',
      title: '解密云笔记密文',
      description:
          '解密中育 AES-ECB/PKCS7 + Base64 密文。默认自动探测前后 7 天的密钥，'
          '跨天或历史抓包都能解。',
      category: '开发者',
      properties: {
        'cipher': strProp('Base64 密文'),
        'date': strProp('指定日期 yyyy-MM-dd；省略则自动探测'),
        'key': strProp('直接指定 16 字节密钥（优先于 date）'),
        'probeDays': intProp('自动探测前后天数', defaultValue: 7, minimum: 0),
      },
      required: ['cipher'],
      run: (call) {
        final cipher = call.requireString('cipher');
        final explicitKey = call.optString('key');
        final date = _parseDate(call.optString('date'));
        final probeDays = call.intOr('probeDays', 7);
        final tried = <String>[];
        final keys = <String>[
          if (explicitKey != null) explicitKey,
          if (explicitKey == null) generateZyAesKeyFor(date),
          if (explicitKey == null)
            for (var offset = 1; offset <= probeDays; offset++) ...[
              generateZyAesKeyFor(date.add(Duration(days: offset))),
              generateZyAesKeyFor(date.subtract(Duration(days: offset))),
            ],
        ];
        for (final key in keys) {
          tried.add(_formatDate(date));
          try {
            final plain = ZyAes.decryptWithKey(cipher, key);
            Object? parsed = plain;
            try {
              parsed = jsonDecode(plain);
            } catch (_) {
              // 非 JSON 明文原样返回
            }
            return {
              'ok': true,
              'key': key,
              'plain': plain,
              if (parsed is Map || parsed is List) 'json': parsed,
            };
          } catch (_) {
            continue;
          }
        }
        throw McpToolException('解密失败：${tried.length} 个候选密钥均不匹配');
      },
    ),
    mcpTool(
      name: 'tb_dev_encrypt',
      title: '加密为云笔记密文',
      description: '用今天（或指定日期）的密钥把明文加密成中育接口使用的 Base64 密文。',
      category: '开发者',
      properties: {
        'plain': strProp('明文内容'),
        'date': strProp('指定日期 yyyy-MM-dd；省略表示今天'),
      },
      required: ['plain'],
      run: (call) {
        final plain = call.requireString('plain');
        final date = _parseDate(call.optString('date'));
        final key = generateZyAesKeyFor(date);
        return {
          'date': _formatDate(date),
          'key': key,
          'cipher': ZyAes.encryptWithKey(plain, key),
        };
      },
    ),
    mcpTool(
      name: 'tb_app_update_check',
      title: '检查客户端版本',
      description: '调用 v2 更新接口，返回服务端最新版本、是否强制与更新说明。',
      category: '系统',
      readOnly: true,
      run: (call) async {
        final result = await TbApi.checkUpdate(current: AppConfig.effectiveVersion);
        return {
          'currentVersion': AppConfig.appVersion,
          'channel': result.channel,
          'latest': result.latest.version,
          'hasUpdate': result.latest.hasUpdate,
          'force': result.latest.force,
          'changelog': result.latest.changelog,
        };
      },
    ),
  ]);
}

Future<Object?> _appStatus() async {
  final session = SessionManager.instance;
  final settings = McpSettings.instance;
  final tools = McpToolRegistry.instance.tools;
  final categories = <String, int>{};
  for (final tool in tools) {
    categories.update(tool.category, (value) => value + 1, ifAbsent: () => 1);
  }
  return {
    'app': {
      'name': AppConfig.appName,
      'version': AppConfig.appVersion,
      'platform': Platform.operatingSystem,
      'isDebug': kDebugMode,
    },
    'login': {
      'loggedIn': session.isLoggedIn,
      'displayName': session.displayName,
      'schoolCode': session.session.schoolCode,
      'schoolName': session.schoolLabel,
      'userName': session.session.userName,
      'userId': session.session.userId,
      'apiBaseUrl': session.session.apiBaseUrl,
      'webServer': session.session.webServer,
      'tokenExpire': session.session.tokenExpire?.toIso8601String(),
      'accounts': session.accounts.length,
    },
    'mcp': {
      'enabled': settings.enabled,
      'running': McpRuntime.running,
      'endpoint': McpRuntime.endpoint,
      'port': McpRuntime.port,
      'requestCount': McpRuntime.requestCount,
      'tools': tools.length,
      'categories': categories,
      if (Platform.isAndroid) ...{
        'androidForegroundRunning': await McpAndroidForeground.isRunning(),
        'androidOverlayEnabled': settings.androidOverlay,
        'androidOverlayPermission':
            await McpAndroidForeground.hasOverlayPermission(),
      },
    },
    'webviews': {
      'count': McpWebViewRegistry.instance.length,
      'entries': [
        for (final entry in McpWebViewRegistry.instance.entries.take(20))
          entry.toJson(),
      ],
    },
  };
}

Map<String, Object?> _mcpInfo() {
  final tools = McpToolRegistry.instance.tools;
  final groups = <String, int>{};
  for (final tool in tools) {
    groups.update(tool.category, (value) => value + 1, ifAbsent: () => 1);
  }
  return {
    'enabled': McpSettings.instance.enabled,
    'running': McpRuntime.running,
    'endpoint': McpRuntime.endpoint,
    'protocolVersions': mcpSupportedProtocolVersions,
    'latestProtocolVersion': mcpLatestProtocolVersion,
    'transport': 'Streamable HTTP（POST /mcp；GET /mcp 按规范返回 405）',
    'auth': '请求头 Authorization: Bearer <令牌>，令牌在 App「主页 → MCP 服务」查看',
    'tools': tools.length,
    'categories': groups,
    'webviewResources': ['webview://{id}/text', 'webview://{id}/html'],
    'webviews': McpWebViewRegistry.instance.length,
  };
}

DateTime _parseDate(String? raw) {
  if (raw == null || raw.isEmpty) return DateTime.now();
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    throw McpToolException('日期格式应为 yyyy-MM-dd：$raw');
  }
  return parsed;
}

String _formatDate(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)}';
}
