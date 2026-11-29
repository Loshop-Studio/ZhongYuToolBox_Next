import '../../mcp/mcp_navigation.dart';
import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_tool.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../mcp/mcp_webview_registry.dart';

/// WebView 读取与控制工具。
///
/// 这是 MCP 接入 App 内「网页加载的内容」的关键：App 里由
/// `flutter_inappwebview` 打开的专栏文章、课程章节、题目页、公告、问卷、
/// 网阅联考、PPT 预览等，都会注册到 [McpWebViewRegistry]。
/// MCP 可以按需执行 JS，读取页面可见文本和 `document.documentElement.outerHTML`
/// 的原始 HTML，而不是只拿到 URL。
void registerWebViewTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_webview_list',
      title: '列出 App 内 WebView',
      description:
          '列出当前 App 仍注册的 WebView 页面（id / 类型 / 标题 / URL / 是否加载完成）。'
          '读取内容前先用它拿 id。',
      category: '网页',
      readOnly: true,
      properties: {'includeDead': boolProp('是否包含读取失败/已失效的页面')},
      run: (call) async {
        final includeDead = call.boolOr('includeDead');
        final entries = McpWebViewRegistry.instance.entries
            .where((entry) => includeDead || entry.alive)
            .toList();
        return {
          'count': entries.length,
          'items': [for (final entry in entries) entry.toJson()],
          'hint': entries.isEmpty
              ? '当前没有 WebView。可以先用 tb_webview_open 打开一个网址，'
                    '或在 App 内进入专栏文章 / 课程章节 / 题目页。'
              : '用 tb_webview_read 读取文本或原始 HTML。',
        };
      },
    ),
    mcpTool(
      name: 'tb_webview_read',
      title: '读取 WebView 文本/原始 HTML',
      description:
          '读取 App 内当前 WebView 的可见文本（innerText）和/或原始 HTML'
          '（document.documentElement.outerHTML）。默认读取最新页面；传 id 指定页面。',
      category: '网页',
      readOnly: true,
      properties: {
        'id': intProp('WebView id；省略读取最新一个'),
        'format': strProp(
          '返回格式：text 可见文本 / html 原始 HTML / both 两者',
          enumValues: ['text', 'html', 'both'],
          defaultValue: 'text',
        ),
        'maxChars': intProp(
          '每项最大字符数，0 表示不截断',
          defaultValue: 500000,
          minimum: 0,
        ),
      },
      run: (call) async {
        final entry = _resolveEntry(call.optInt('id'));
        final format = call.stringOr('format', 'text').toLowerCase();
        final maxChars = call.intOr('maxChars', 500000);
        final content = await McpWebViewRegistry.instance.read(
          entry,
          maxText: maxChars,
          maxHtml: maxChars,
        );
        final meta = _meta(content);
        if (format == 'html') {
          return McpToolResult(data: meta, text: content.html);
        }
        if (format == 'both') {
          return McpToolResult(
            data: content.toJson(),
            text:
                'URL: ${content.url}\nTITLE: ${content.title}\n\n'
                '[TEXT]\n${content.text}\n\n[HTML]\n${content.html}',
          );
        }
        return McpToolResult(data: content.toJson(), text: content.text);
      },
    ),
    mcpTool(
      name: 'tb_webview_eval',
      title: '在 WebView 执行 JS',
      description:
          '在指定 WebView 里执行 JavaScript，返回执行结果。'
          '适合精确提取 DOM 节点、点击按钮、滚动、读取 localStorage 等。',
      category: '网页',
      properties: {
        'id': intProp('WebView id；省略使用最新一个'),
        'script': strProp(
          '要执行的 JS。可以是表达式（返回字符串/对象），也可以是 '
          '`(function(){ ... return ...; })()` 这样的 IIFE。',
        ),
      },
      required: ['script'],
      run: (call) async {
        final entry = _resolveEntry(call.optInt('id'));
        final result = await McpWebViewRegistry.instance.evaluate(
          entry,
          call.requireString('script'),
        );
        return {
          'id': entry.id,
          'result': toJsonSafe(result),
          'type': result?.runtimeType.toString() ?? 'null',
        };
      },
    ),
    mcpTool(
      name: 'tb_webview_open',
      title: '在 App 打开网址并读取',
      description:
          '在 App 内置浏览器中打开一个网址（用户可见），等待加载后返回页面文本。'
          '随后可继续用 tb_webview_read 取原始 HTML 或 tb_webview_eval 操作页面。',
      category: '网页',
      properties: {
        'url': strProp('要打开的 http/https 地址'),
        'name': strProp('页面标题（可选）'),
        'format': strProp(
          '返回格式：text / html / both',
          enumValues: ['text', 'html', 'both'],
          defaultValue: 'text',
        ),
        'waitMs': intProp(
          '等待加载的最长毫秒数',
          defaultValue: 12000,
          minimum: 500,
          maximum: 30000,
        ),
      },
      required: ['url'],
      run: (call) async {
        final url = call.requireString('url');
        final uri = Uri.tryParse(url);
        if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
          throw McpToolException('url 必须是 http/https 地址');
        }
        final since = DateTime.now();
        final route = Uri(
          path: '/file/web',
          queryParameters: {
            'url': url,
            if (call.optString('name') != null) 'name': call.optString('name')!,
          },
        ).toString();
        McpNavigation.open(route);
        final entry = await McpWebViewRegistry.instance.waitForEntry(
          since: since,
          timeout: Duration(milliseconds: call.intOr('waitMs', 12000)),
        );
        if (entry == null) {
          return {
            'ok': false,
            'route': route,
            'message':
                '已在 App 打开页面，但未在等待时间内注册 WebView；'
                '可稍后调用 tb_webview_list 再读取。',
          };
        }
        return _readEntry(entry, call);
      },
    ),
    mcpTool(
      name: 'tb_webview_navigate',
      title: 'WebView 跳转网址',
      description: '让指定 WebView 跳转到新地址，等待加载后返回页面文本。',
      category: '网页',
      properties: {
        'id': intProp('WebView id；省略使用最新一个'),
        'url': strProp('目标 http/https 地址'),
        'format': strProp(
          '返回格式：text / html / both',
          enumValues: ['text', 'html', 'both'],
          defaultValue: 'text',
        ),
        'waitMs': intProp(
          '等待加载的最长毫秒数',
          defaultValue: 12000,
          minimum: 500,
          maximum: 30000,
        ),
      },
      required: ['url'],
      run: (call) async {
        final entry = _resolveEntry(call.optInt('id'));
        final url = call.requireString('url');
        final uri = Uri.tryParse(url);
        if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
          throw McpToolException('url 必须是 http/https 地址');
        }
        await McpWebViewRegistry.instance.navigate(entry, url);
        final loaded = await McpWebViewRegistry.instance.waitForEntryId(
          entry.id,
          timeout: Duration(milliseconds: call.intOr('waitMs', 12000)),
        );
        if (loaded == null) {
          return {'ok': false, 'id': entry.id, 'message': '已发起跳转，但等待时间内未加载完成'};
        }
        return _readEntry(loaded, call);
      },
    ),
    mcpTool(
      name: 'tb_webview_reload',
      title: '刷新 WebView',
      description: '刷新指定 WebView 页面。',
      category: '网页',
      properties: {'id': intProp('WebView id；省略使用最新一个')},
      run: (call) async {
        final entry = _resolveEntry(call.optInt('id'));
        await McpWebViewRegistry.instance.reload(entry);
        return {'ok': true, 'id': entry.id};
      },
    ),
    mcpTool(
      name: 'tb_webview_back',
      title: 'WebView 后退',
      description: '让指定 WebView 后退一页。',
      category: '网页',
      properties: {'id': intProp('WebView id；省略使用最新一个')},
      run: (call) async {
        final entry = _resolveEntry(call.optInt('id'));
        final ok = await McpWebViewRegistry.instance.goBack(entry);
        return {'ok': ok, 'id': entry.id};
      },
    ),
    mcpTool(
      name: 'tb_webview_forward',
      title: 'WebView 前进',
      description: '让指定 WebView 前进一页。',
      category: '网页',
      properties: {'id': intProp('WebView id；省略使用最新一个')},
      run: (call) async {
        final entry = _resolveEntry(call.optInt('id'));
        final ok = await McpWebViewRegistry.instance.goForward(entry);
        return {'ok': ok, 'id': entry.id};
      },
    ),
    mcpTool(
      name: 'tb_webview_prune',
      title: '清理失效 WebView 记录',
      description: '移除已读取失败/已关闭的 WebView 记录。',
      category: '网页',
      run: (call) {
        final before = McpWebViewRegistry.instance.length;
        McpWebViewRegistry.instance.clearDead();
        return {
          'ok': true,
          'before': before,
          'after': McpWebViewRegistry.instance.length,
        };
      },
    ),
  ]);
}

McpWebViewEntry _resolveEntry(int? id) {
  final registry = McpWebViewRegistry.instance;
  if (id != null) {
    final entry = registry.findById(id);
    if (entry == null) {
      final ids = registry.entries.map((item) => item.id).toList();
      throw McpToolException(
        'WebView #$id 不存在。${ids.isEmpty ? '当前没有 WebView。' : '现有 id：$ids'}',
      );
    }
    return entry;
  }
  final entries = registry.entries.where((entry) => entry.alive).toList();
  if (entries.isEmpty) {
    throw McpToolException(
      '当前没有可读取的 WebView。请先在 App 打开专栏文章/课程章节/题目页，'
      '或调用 tb_webview_open 打开一个网址。',
    );
  }
  return entries.first;
}

Future<Object?> _readEntry(McpWebViewEntry entry, McpToolCall call) async {
  final format = call.stringOr('format', 'text').toLowerCase();
  final maxChars = call.intOr('maxChars', 500000);
  final content = await McpWebViewRegistry.instance.read(
    entry,
    maxText: maxChars,
    maxHtml: maxChars,
  );
  final meta = _meta(content);
  if (format == 'html') {
    return McpToolResult(data: meta, text: content.html);
  }
  if (format == 'both') {
    return McpToolResult(
      data: content.toJson(),
      text:
          'URL: ${content.url}\nTITLE: ${content.title}\n\n'
          '[TEXT]\n${content.text}\n\n[HTML]\n${content.html}',
    );
  }
  return McpToolResult(data: content.toJson(), text: content.text);
}

Map<String, Object?> _meta(McpWebViewContent content) => {
  'id': content.entry.id,
  'kind': content.entry.kind,
  'title': content.title,
  'url': content.url,
  'readyState': content.readyState,
  'textLength': content.text.length,
  'htmlLength': content.html.length,
  'textTruncated': content.textTruncated,
  'htmlTruncated': content.htmlTruncated,
  'cached': content.cached,
  'capturedAt': content.capturedAt.toIso8601String(),
};
