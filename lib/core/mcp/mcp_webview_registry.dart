import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// App 内一个仍可访问的 WebView 页面。
class McpWebViewEntry {
  McpWebViewEntry({
    required this.id,
    required this.controller,
    required this.kind,
    required this.title,
    required this.url,
  }) : attachedAt = DateTime.now();

  final int id;
  final InAppWebViewController controller;
  final String kind;
  String title;
  String url;
  final DateTime attachedAt;
  DateTime? loadedAt;
  DateTime? lastReadAt;
  String lastTextPreview = '';
  bool alive = true;

  /// 最近一次成功读取的内容。页面被关闭后仍可作为只读快照返回。
  String? cachedText;
  String? cachedHtml;
  String? cachedTitle;
  String? cachedUrl;
  DateTime? cachedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind,
    'title': title,
    'url': url,
    'attachedAt': attachedAt.toIso8601String(),
    'loadedAt': loadedAt?.toIso8601String(),
    'lastReadAt': lastReadAt?.toIso8601String(),
    'alive': alive,
    'hasCachedContent': cachedText != null,
    'cachedAt': cachedAt?.toIso8601String(),
    if (lastTextPreview.isNotEmpty) 'preview': lastTextPreview,
  };
}

class McpWebViewContent {
  McpWebViewContent({
    required this.entry,
    required this.title,
    required this.url,
    required this.text,
    required this.html,
    required this.readyState,
    required this.textTruncated,
    required this.htmlTruncated,
    this.cached = false,
  });

  final McpWebViewEntry entry;
  final String title;
  final String url;
  final String text;
  final String html;
  final String readyState;
  final bool textTruncated;
  final bool htmlTruncated;

  /// true 表示页面已不可访问，内容来自最后一次成功读取的缓存。
  final bool cached;
  final DateTime capturedAt = DateTime.now();

  Map<String, Object?> toJson({
    bool includeText = true,
    bool includeHtml = true,
  }) {
    return {
      'id': entry.id,
      'kind': entry.kind,
      'title': title,
      'url': url,
      'readyState': readyState,
      'textLength': text.length,
      'htmlLength': html.length,
      'textTruncated': textTruncated,
      'htmlTruncated': htmlTruncated,
      'cached': cached,
      'capturedAt': capturedAt.toIso8601String(),
      if (includeText) 'text': text,
      if (includeHtml) 'html': html,
    };
  }
}

/// 全局 WebView 注册表。
///
/// 各业务 WebView 在 `onWebViewCreated` 里 [attach]、在 `onLoadStop` 里
/// [markLoaded]，MCP 的 `webview_*` 工具即可通过 `evaluateJavascript`
/// 拿到当前页面文本与原始 HTML，而不是只读取加载前的 URL。
class McpWebViewRegistry extends ChangeNotifier {
  McpWebViewRegistry._();

  static final McpWebViewRegistry instance = McpWebViewRegistry._();

  final Map<int, McpWebViewEntry> _entries = <int, McpWebViewEntry>{};
  int _seq = 0;

  /// 最多保留的 WebView 记录数，避免长时间浏览后无限增长。
  static const int maxEntries = 120;

  List<McpWebViewEntry> get entries {
    final list = _entries.values.toList()..sort((a, b) => b.id.compareTo(a.id));
    return list;
  }

  int get length => _entries.length;

  McpWebViewEntry? findById(int id) => _entries[id];

  McpWebViewEntry attach(
    InAppWebViewController controller, {
    required String kind,
    String title = '',
    String url = '',
  }) {
    final key = identityHashCode(controller);
    final existing = _entries[key];
    if (existing != null) {
      existing.alive = true;
      if (title.isNotEmpty) existing.title = title;
      if (url.isNotEmpty) existing.url = url;
      return existing;
    }
    _seq++;
    final entry = McpWebViewEntry(
      id: _seq,
      controller: controller,
      kind: kind,
      title: title.isEmpty ? kind : title,
      url: url,
    );
    _entries[key] = entry;
    if (_entries.length > maxEntries) {
      final oldest = entries.last;
      _entries.remove(identityHashCode(oldest.controller));
    }
    notifyListeners();
    return entry;
  }

  void markLoaded(
    InAppWebViewController controller, {
    WebUri? url,
    String? title,
  }) {
    final entry = _entries[identityHashCode(controller)];
    if (entry == null) return;
    entry.alive = true;
    entry.loadedAt = DateTime.now();
    if (url != null && url.toString().isNotEmpty) {
      entry.url = url.toString();
    }
    if (title != null && title.trim().isNotEmpty) {
      entry.title = title.trim();
    }
    notifyListeners();
  }

  void forget(int id) {
    final entry = _entries.remove(id);
    if (entry != null) notifyListeners();
  }

  void clearDead() {
    _entries.removeWhere((_, entry) => !entry.alive);
    notifyListeners();
  }

  /// 读取页面文本与原始 HTML。
  ///
  /// [maxText] / [maxHtml] 为 0 表示不截断；默认值足以覆盖常见 HTML 内容，
  /// 同时避免一次返回几十 MB 把 MCP 客户端撑爆。
  Future<McpWebViewContent> read(
    McpWebViewEntry entry, {
    int maxText = 200000,
    int maxHtml = 2000000,
  }) async {
    final source = _readScript(maxText: maxText, maxHtml: maxHtml);
    Map<String, Object?> payload;
    try {
      payload = await _evaluatePayload(entry, source);
    } catch (error) {
      entry.alive = false;
      notifyListeners();
      final cached = _cachedContent(entry);
      if (cached != null) return cached;
      if (error is McpWebViewException) rethrow;
      throw McpWebViewException('读取 WebView #${entry.id} 失败：$error');
    }
    if (payload['ok'] != true) {
      entry.alive = false;
      notifyListeners();
      final cached = _cachedContent(entry);
      if (cached != null) return cached;
      throw McpWebViewException(
        '读取 WebView #${entry.id} 失败：${payload['error'] ?? '页面不可访问'}',
      );
    }
    final text = (payload['text'] ?? '').toString();
    final html = (payload['html'] ?? '').toString();
    final title = (payload['title'] ?? '').toString().trim();
    final url = (payload['url'] ?? '').toString();
    entry
      ..alive = true
      ..lastReadAt = DateTime.now()
      ..lastTextPreview = text.length > 600 ? text.substring(0, 600) : text
      ..cachedText = text
      ..cachedHtml = html
      ..cachedTitle = title
      ..cachedUrl = url
      ..cachedAt = DateTime.now();
    if (title.isNotEmpty) entry.title = title;
    if (url.isNotEmpty) entry.url = url;
    notifyListeners();
    return McpWebViewContent(
      entry: entry,
      title: title,
      url: url,
      text: text,
      html: html,
      readyState: (payload['readyState'] ?? '').toString(),
      textTruncated: payload['textTruncated'] == true,
      htmlTruncated: payload['htmlTruncated'] == true,
    );
  }

  /// 页面已经不可访问时，返回最后一次成功读取的快照。
  McpWebViewContent? _cachedContent(McpWebViewEntry entry) {
    final text = entry.cachedText;
    if (text == null) return null;
    return McpWebViewContent(
      entry: entry,
      title: entry.cachedTitle ?? entry.title,
      url: entry.cachedUrl ?? entry.url,
      text: text,
      html: entry.cachedHtml ?? '',
      readyState: 'cached',
      textTruncated: false,
      htmlTruncated: false,
      cached: true,
    );
  }

  /// 在页面里执行任意 JS 表达式（已包在函数里，支持 return）。
  Future<Object?> evaluate(McpWebViewEntry entry, String script) async {
    try {
      final result = await entry.controller.evaluateJavascript(source: script);
      entry.alive = true;
      return _normalizeJsResult(result);
    } catch (error) {
      entry.alive = false;
      notifyListeners();
      throw McpWebViewException('执行 JS 失败：$error');
    }
  }

  Future<void> navigate(McpWebViewEntry entry, String url) async {
    if (!url.startsWith('http://') &&
        !url.startsWith('https://') &&
        !url.startsWith('file://') &&
        !url.startsWith('data:')) {
      throw McpWebViewException('仅支持 http/https/file/data 地址');
    }
    try {
      await entry.controller.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
      entry
        ..alive = true
        ..loadedAt = null
        ..url = url
        ..cachedText = null
        ..cachedHtml = null
        ..cachedTitle = null
        ..cachedUrl = null
        ..cachedAt = null;
      notifyListeners();
    } catch (error) {
      throw McpWebViewException('页面跳转失败：$error');
    }
  }

  Future<void> reload(McpWebViewEntry entry) async {
    try {
      await entry.controller.reload();
      entry.loadedAt = null;
      notifyListeners();
    } catch (error) {
      throw McpWebViewException('刷新失败：$error');
    }
  }

  Future<bool> goBack(McpWebViewEntry entry) async {
    try {
      if (!await entry.controller.canGoBack()) return false;
      await entry.controller.goBack();
      return true;
    } catch (error) {
      throw McpWebViewException('后退失败：$error');
    }
  }

  Future<bool> goForward(McpWebViewEntry entry) async {
    try {
      if (!await entry.controller.canGoForward()) return false;
      await entry.controller.goForward();
      return true;
    } catch (error) {
      throw McpWebViewException('前进失败：$error');
    }
  }

  /// 等待指定 id 的 WebView 完成一次加载。
  Future<McpWebViewEntry?> waitForEntryId(
    int id, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final entry = findById(id);
    if (entry == null) return null;
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (entry.loadedAt != null && entry.alive) return entry;
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    return entry.loadedAt != null ? entry : null;
  }

  /// 等待一个新打开/跳转完成的页面。供 `webview_open` 使用。
  Future<McpWebViewEntry?> waitForEntry({
    String urlContains = '',
    DateTime? since,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final deadline = DateTime.now().add(timeout);
    final needle = urlContains.trim().toLowerCase();
    while (DateTime.now().isBefore(deadline)) {
      final candidates = entries.where((entry) {
        if (since != null && entry.attachedAt.isBefore(since)) return false;
        if (needle.isNotEmpty &&
            !entry.url.toLowerCase().contains(needle) &&
            !entry.title.toLowerCase().contains(needle)) {
          return false;
        }
        return true;
      }).toList();
      if (candidates.isNotEmpty) {
        final loaded = candidates.where((entry) => entry.loadedAt != null);
        if (loaded.isNotEmpty) return loaded.first;
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    return null;
  }

  Future<Map<String, Object?>> _evaluatePayload(
    McpWebViewEntry entry,
    String source,
  ) async {
    final result = await entry.controller.evaluateJavascript(source: source);
    final normalized = _normalizeJsResult(result);
    if (normalized is Map) {
      return normalized.map((key, value) => MapEntry(key.toString(), value));
    }
    if (normalized is String && normalized.trim().isNotEmpty) {
      Object? decoded;
      try {
        decoded = jsonDecode(normalized);
        if (decoded is String) decoded = jsonDecode(decoded);
      } catch (_) {
        throw McpWebViewException(
          '页面返回了无法解析的内容：${normalized.length > 200 ? '${normalized.substring(0, 200)}…' : normalized}',
        );
      }
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    }
    throw McpWebViewException('页面返回了空内容（可能尚未加载完成）');
  }

  Object? _normalizeJsResult(Object? result) {
    if (result == null) return null;
    if (result is String) {
      final trimmed = result.trim();
      if (trimmed.length >= 2 &&
          trimmed.startsWith('"') &&
          trimmed.endsWith('"')) {
        try {
          return jsonDecode(trimmed);
        } catch (_) {
          return result;
        }
      }
      return result;
    }
    return result;
  }

  String _readScript({required int maxText, required int maxHtml}) {
    final textLimit = maxText < 0 ? 0 : maxText;
    final htmlLimit = maxHtml < 0 ? 0 : maxHtml;
    return '''
(function () {
  try {
    var doc = document;
    var root = doc.body || doc.documentElement;
    var text = root ? (root.innerText || root.textContent || '') : '';
    var html = doc.documentElement ? doc.documentElement.outerHTML : '';
    var textTruncated = false;
    var htmlTruncated = false;
    if ($textLimit > 0 && text.length > $textLimit) {
      text = text.substring(0, $textLimit);
      textTruncated = true;
    }
    if ($htmlLimit > 0 && html.length > $htmlLimit) {
      html = html.substring(0, $htmlLimit);
      htmlTruncated = true;
    }
    return JSON.stringify({
      ok: true,
      title: doc.title || '',
      url: location.href || '',
      readyState: doc.readyState || '',
      text: text,
      html: html,
      textLength: text.length,
      htmlLength: html.length,
      textTruncated: textTruncated,
      htmlTruncated: htmlTruncated
    });
  } catch (error) {
    return JSON.stringify({ ok: false, error: String(error) });
  }
})();
''';
  }
}

class McpWebViewException implements Exception {
  McpWebViewException(this.message);

  final String message;

  @override
  String toString() => message;
}
