import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/mcp/mcp_webview_registry.dart';
import '../../core/network/api_exception.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/util/urls.dart';
import '../../core/web/app_webview_environment.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/plugin_actions.dart';
import 'attachment_opener.dart';
import 'pptx_preview_server.dart';

/// 原生 PPT 预览：把 pptx 下载到缓存后交给 WebView 里的渲染引擎。
///
/// 渲染引擎是随包内置的 `@vue-office/pptx`（内部为 pptx-preview），
/// 支持文字、图片、表格、组合、图表等常见课件元素，不需要 Office 或
/// 外网预览服务。文件通过 [PptxPreviewServer] 以同源方式提供，
/// 避免 OSS 没有 CORS 导致 WebView 拉不到文件。
class PptxDocumentView extends StatefulWidget {
  const PptxDocumentView({super.key, required this.url});

  final String url;

  @override
  State<PptxDocumentView> createState() => _PptxDocumentViewState();
}

class _PptxDocumentViewState extends State<PptxDocumentView> {
  PptxPreviewServer? _server;
  bool _preparing = true;
  double _progress = 0;
  String? _error;
  bool _rendered = false;
  String? _renderError;
  int _slides = 0;
  int _page = 1;
  int _reloadKey = 0;
  Timer? _parseTimer;

  String get _displayUrl => imageDisplayUrl(absoluteOssUrl(widget.url));

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  @override
  void dispose() {
    _parseTimer?.cancel();
    final server = _server;
    _server = null;
    unawaited(server?.close() ?? Future<void>.value());
    super.dispose();
  }

  Future<void> _prepare() async {
    if (AppWebViewEnvironment.initializationError != null) {
      setState(() => _preparing = false);
      return;
    }
    setState(() {
      _preparing = true;
      _progress = 0;
      _error = null;
      _rendered = false;
      _renderError = null;
      _slides = 0;
      _page = 1;
    });

    final oldServer = _server;
    _server = null;
    unawaited(oldServer?.close() ?? Future<void>.value());

    try {
      final file = await _localFile();
      final server = await PptxPreviewServer.start(file);
      if (!mounted) {
        await server.close();
        return;
      }
      setState(() {
        _server = server;
        _preparing = false;
      });
      _armParseTimer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _preparing = false;
        _error = errorText(e);
      });
    }
  }

  /// 下载 + 临时目录缓存，重复进入同一份课件不用重新拉。
  Future<File> _localFile() async {
    final dir = await getTemporaryDirectory();
    final cacheDir = Directory('${dir.path}/zy_pptx');
    if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
    final key = _displayUrl.hashCode.toRadixString(16);
    final file = File('${cacheDir.path}/$key.pptx');
    if (await file.exists() && await file.length() > 1024) return file;

    final temp = File('${file.path}.part');
    if (await temp.exists()) await temp.delete();
    await Dio().download(
      _displayUrl,
      temp.path,
      onReceiveProgress: (received, total) {
        if (!mounted || total <= 0) return;
        final value = received / total;
        if (value < 1 && (value - _progress).abs() < 0.01) return;
        setState(() => _progress = value);
      },
    );
    if (await temp.exists()) await temp.rename(file.path);
    return file;
  }

  void _armParseTimer() {
    _parseTimer?.cancel();
    _parseTimer = Timer(const Duration(seconds: 60), () {
      if (!mounted || _rendered || _renderError != null) return;
      setState(() => _renderError = 'PPT 解析超时，可下载后用其它应用打开');
    });
  }

  Object? _onState(List<dynamic> args) {
    if (args.isEmpty) return null;
    Map<String, dynamic> data;
    try {
      final raw = args.first;
      if (raw is String) {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) return null;
        data = decoded.cast<String, dynamic>();
      } else if (raw is Map) {
        data = raw.cast<String, dynamic>();
      } else {
        return null;
      }
    } catch (_) {
      return null;
    }

    final type = data['type'];
    if (type == 'rendered') {
      _parseTimer?.cancel();
      if (!mounted) return null;
      setState(() {
        _rendered = true;
        _renderError = null;
        _slides = _intOf(data['slides']);
      });
      return null;
    }
    if (type == 'page') {
      if (!mounted || !_rendered) return null;
      final page = _intOf(data['page']);
      final total = _intOf(data['total']);
      setState(() {
        _page = page > 0 ? page : 1;
        if (total > 0) _slides = total;
      });
      return null;
    }
    if (type == 'error') {
      _parseTimer?.cancel();
      if (!mounted) return null;
      final message = data['message']?.toString() ?? '';
      debugPrint('[Pptx] render failed: $message');
      setState(() {
        _rendered = false;
        _renderError = '该 PPT 无法预览，可点右上角下载后用其它应用打开';
      });
    }
    return null;
  }

  void _retryRender() {
    setState(() {
      _renderError = null;
      _rendered = false;
      _slides = 0;
      _page = 1;
      _reloadKey++;
    });
    _armParseTimer();
  }

  void _failRender(String message) {
    _parseTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _rendered = false;
      _renderError = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final webViewError = AppWebViewEnvironment.initializationError;
    if (webViewError != null) return ErrorView(message: webViewError);
    if (_error != null) return ErrorView(message: _error!, onRetry: _prepare);

    final server = _server;
    if (server == null || _preparing) return _buildPreparing();

    return Stack(
      children: [
        Positioned.fill(child: _buildWebView(server)),
        if (!_rendered && _renderError == null)
          const Positioned.fill(
            child: ColoredBox(
              color: Colors.white,
              child: LoadingView(text: '正在解析 PPT…'),
            ),
          ),
        if (_renderError != null)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.white,
              child: ErrorView(message: _renderError!, onRetry: _retryRender),
            ),
          ),
        if (_rendered && _slides > 0)
          Positioned(left: 12, bottom: 12, child: _pageBadge()),
      ],
    );
  }

  Widget _buildPreparing() {
    final progress = _progress > 0 && _progress < 1 ? _progress : null;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 200, child: LinearProgressIndicator(value: progress)),
          const SizedBox(height: 12),
          Text(
            _progress > 0
                ? '正在加载 PPT ${(_progress * 100).toStringAsFixed(0)}%'
                : '正在加载 PPT…',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildWebView(PptxPreviewServer server) {
    return InAppWebView(
      key: ValueKey<int>(_reloadKey),
      webViewEnvironment: AppWebViewEnvironment.instance,
      initialUrlRequest: URLRequest(url: WebUri('${server.origin}/')),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        supportZoom: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        disableContextMenu: true,
      ),
      onWebViewCreated: (controller) {
        McpWebViewRegistry.instance.attach(
          controller,
          kind: 'pptx',
          title: _pptTitle(widget.url),
          url: '${server.origin}/',
        );
        controller.addJavaScriptHandler(
          handlerName: 'pptx_state',
          callback: _onState,
        );
      },
      onLoadStop: (controller, url) {
        McpWebViewRegistry.instance.markLoaded(controller, url: url);
      },
      onConsoleMessage: (controller, message) {
        if (!message.message.contains('[pptx]')) return;
        debugPrint('[Pptx][js] ${message.message}');
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame != true) return;
        _failRender('PPT 页面加载失败：${error.description}');
      },
      onReceivedHttpError: (controller, request, response) {
        if (request.isForMainFrame != true) return;
        final status = response.statusCode ?? 0;
        if (status < 400) return;
        _failRender('PPT 页面加载失败（HTTP $status）');
      },
    );
  }

  Widget _pageBadge() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          '$_page / $_slides',
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
      ),
    );
  }

  static int _intOf(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }
}

/// 独立的 PPT 预览页（网页 `open_file` / 附件查看器共用）
String _pptTitle(String url) {
  final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
  if (segments.isEmpty) return 'PPT 预览';
  final last = segments.last.trim();
  return last.isEmpty ? 'PPT 预览' : last;
}

class PptxViewerPage extends StatefulWidget {
  const PptxViewerPage({super.key, required this.url, this.name = ''});

  final String url;
  final String name;

  @override
  State<PptxViewerPage> createState() => _PptxViewerPageState();
}

class _PptxViewerPageState extends State<PptxViewerPage> {
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final path = await downloadAttachment(widget.url, widget.name);
      if (!mounted) return;
      showToast(context, path == null ? '已取消保存' : '已保存：$path');
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(
          widget.name.isEmpty ? 'PPT 预览' : widget.name,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '下载',
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
          PluginActionButton(
            posId: PluginPositions.columnAttachmentDetail,
            pageContext: {
              'posId': PluginPositions.columnAttachmentDetail,
              'kind': 'pptx',
              'url': widget.url,
              'displayUrl': imageDisplayUrl(absoluteOssUrl(widget.url)),
              'name': widget.name,
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: PptxDocumentView(url: widget.url),
    );
  }
}
