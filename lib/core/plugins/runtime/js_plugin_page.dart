import 'dart:async';

import 'package:flutter/material.dart';

import 'js_node_spec.dart';
import 'js_widget_builder.dart';
import 'plugin_error.dart';
import 'plugin_session.dart';
import 'plugin_session_registry.dart';

/// 承载一个 Go 插件页面的宿主 Widget。
class TbPluginPage extends StatefulWidget {
  const TbPluginPage({
    super.key,
    required this.pluginId,
    required this.binaryPath,
    this.packagePath,
    required this.pageId,
    this.pageContext = const <String, Object?>{},
    required this.host,
    this.dataDirectory,
    this.onOpenPage,
    this.onNavigate,
    this.onPop,
  });

  final String pluginId;
  final String binaryPath;
  final String? packagePath;
  final String pageId;
  final Map<String, Object?> pageContext;
  final JsPluginHostInfo host;
  final String? dataDirectory;
  final Future<void> Function(String pageId, Map<String, Object?> context)?
  onOpenPage;
  final Future<void> Function(String route, Map<String, Object?> extra)?
  onNavigate;
  final Future<void> Function()? onPop;

  @override
  State<TbPluginPage> createState() => _TbPluginPageState();
}

class _TbPluginPageState extends State<TbPluginPage> {
  PluginSession? _session;
  JsRenderContext? _renderContext;
  StreamSubscription<JsNodeSpec>? _treeSubscription;
  StreamSubscription<PluginRuntimeException>? _errorSubscription;
  StreamSubscription<TbOverlay?>? _overlaySubscription;
  final ValueNotifier<TbOverlay?> _overlay = ValueNotifier<TbOverlay?>(null);
  bool _overlayOpen = false;
  bool _routeCurrent = false;
  bool _needsRestore = false;
  JsNodeSpec? _tree;
  PluginRuntimeException? _error;
  bool _starting = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_start());
    });
  }

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    final generation = ++_generation;
    await _teardownSession();
    if (!mounted || generation != _generation) return;

    setState(() {
      _tree = null;
      _error = null;
    });
    _renderContext = JsRenderContext(
      onEvent: (node, event, args) => _session?.sendEvent(node, event, args),
    );

    try {
      final session = await PluginSessionRegistry.instance.acquire(
        pluginId: widget.pluginId,
        binaryPath: widget.binaryPath,
        packagePath: widget.packagePath,
        host: widget.host,
        dataDirectory: widget.dataDirectory,
      );
      session.updateHost(widget.host);
      session.configure(
        onOpenPage: widget.onOpenPage,
        onNavigate: widget.onNavigate,
        onPop: widget.onPop,
        onLog: (message, {bool error = false}) {
          debugPrint('[TbPlugin:${widget.pluginId}] $message');
        },
        onToast: _showToast,
      );
      await session.openPage(widget.pageId, widget.pageContext);
      if (!mounted || generation != _generation) return;
      _session = session;
      _treeSubscription = session.trees.listen((tree) {
        if (!mounted) return;
        setState(() => _tree = tree);
      });
      _errorSubscription = session.errors.listen((error) {
        if (!mounted) return;
        setState(() => _error = error);
      });
      _overlaySubscription = session.overlays.listen(_onOverlay);
      setState(() => _tree = session.latestTree);
    } catch (error, stackTrace) {
      debugPrint('[TbPlugin:${widget.pluginId}] 启动失败：$error\n$stackTrace');
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error is PluginRuntimeException
            ? error
            : PluginRuntimeException(error.toString(), stackTrace.toString());
      });
    } finally {
      _starting = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (current && !_routeCurrent) {
      _routeCurrent = true;
      if (_needsRestore && _session != null) {
        _needsRestore = false;
        final session = _session!;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(session.openPage(widget.pageId, widget.pageContext));
        });
      }
    } else if (!current) {
      _routeCurrent = false;
      _needsRestore = true;
    }
  }

  void _onOverlay(TbOverlay? overlay) {
    if (overlay == null) {
      // 不要先清空内容：否则关闭动画会收缩成一个空白小圆角。
      if (_overlayOpen && mounted) {
        Navigator.of(context, rootNavigator: true).maybePop();
      }
      return;
    }
    _overlay.value = overlay;
    if (_overlayOpen) return;
    _overlayOpen = true;
    unawaited(_showOverlay(overlay));
  }

  Future<void> _showOverlay(TbOverlay overlay) async {
    if (!mounted) return;
    final content = ValueListenableBuilder<TbOverlay?>(
      valueListenable: _overlay,
      builder: (context, value, _) {
        if (value == null) return const SizedBox.shrink();
        return buildJsNode(
          value.tree,
          _renderContext!,
          theme: Theme.of(context),
        );
      },
    );
    try {
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        builder: (context) => ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: content,
          ),
        ),
      );
    } finally {
      _overlayOpen = false;
      // 保留最后一帧内容，避免关闭动画期间变成空白框。
    }
  }

  Future<void> _teardownSession() async {
    await _treeSubscription?.cancel();
    await _errorSubscription?.cancel();
    await _overlaySubscription?.cancel();
    _treeSubscription = null;
    _errorSubscription = null;
    _session = null;
    _renderContext?.dispose();
    _renderContext = null;
  }

  void _showToast(String message) {
    if (!mounted || message.isEmpty) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _generation += 1;
    _overlay.dispose();
    unawaited(_teardownSession());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) {
      return _PluginErrorView(error: error, onRetry: () => unawaited(_start()));
    }
    final tree = _tree;
    final renderContext = _renderContext;
    if (tree == null || renderContext == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return buildJsNode(tree, renderContext, theme: Theme.of(context));
  }
}

class _PluginErrorView extends StatelessWidget {
  const _PluginErrorView({required this.error, required this.onRetry});

  final PluginRuntimeException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('插件运行失败')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: <Widget>[
            Text(error.message, style: Theme.of(context).textTheme.titleMedium),
            if (error.stack != null && error.stack!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              SelectableText(
                error.stack!,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}
