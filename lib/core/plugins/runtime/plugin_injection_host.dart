import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../plugin_feature.dart';
import '../plugin_manager.dart';
import '../plugin_models.dart';
import 'js_node_spec.dart';
import 'js_widget_builder.dart';
import 'plugin_session.dart';
import 'plugin_session_registry.dart';
import '../../storage/session_manager.dart';
import '../../../router.dart';

/// 把插件注册的 injection 渲染到宿主每个页面的锚点上。
///
/// 插件在 `Static` 里用 `r.Inject(id, anchor, route, pageID)` 声明；
/// 宿主只保留每个插件一个进程，进入插件自己的页面时隐藏 injection。
class PluginInjectionHost extends StatefulWidget {
  const PluginInjectionHost({super.key, required this.child});

  final Widget child;

  @override
  State<PluginInjectionHost> createState() => _PluginInjectionHostState();
}

class _InjectionEntry {
  _InjectionEntry({required this.plugin, required this.definition});

  final InstalledPlugin plugin;
  final PluginInjectionDefinition definition;
  PluginSession? session;
  JsNodeSpec? tree;
  bool hidden = false;
  StreamSubscription<JsNodeSpec>? subscription;
}

class _PluginInjectionHostState extends State<PluginInjectionHost> {
  final List<_InjectionEntry> _entries = <_InjectionEntry>[];
  bool _visible = true;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    if (!PluginFeature.enabled) return;
    PluginManager.instance.addListener(_scheduleSync);
    appRouter.routerDelegate.addListener(_onRouteChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onRouteChanged();
      _scheduleSync();
    });
  }

  @override
  void dispose() {
    PluginManager.instance.removeListener(_scheduleSync);
    appRouter.routerDelegate.removeListener(_onRouteChanged);
    for (final entry in _entries) {
      unawaited(entry.subscription?.cancel());
    }
    super.dispose();
  }

  void _scheduleSync() {
    if (_syncing) return;
    _syncing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _syncing = false;
      await _sync();
    });
  }

  void _onRouteChanged() {
    final path = appRouter.routerDelegate.currentConfiguration.uri.path;
    final visible = !path.startsWith('/plugin/');
    if (visible == _visible) return;
    _visible = visible;
    if (mounted) setState(() {});
    if (visible) {
      // 从插件页返回：重新打开 injection 页面。
      for (final entry in _entries) {
        unawaited(_openEntry(entry));
      }
    }
  }

  Future<void> _sync() async {
    if (!mounted) return;
    final manager = PluginManager.instance;
    final wanted = <String, _InjectionEntry>{};
    for (final plugin in manager.plugins) {
      if (!plugin.enabled || plugin.manifest.injections.isEmpty) continue;
      final definition = plugin.manifest.injections.first;
      wanted[plugin.manifest.id] = _InjectionEntry(
        plugin: plugin,
        definition: definition,
      );
    }

    // 删除失效项。
    for (final entry in List<_InjectionEntry>.from(_entries)) {
      if (!wanted.containsKey(entry.plugin.manifest.id)) {
        await entry.subscription?.cancel();
        _entries.remove(entry);
      }
    }

    // 新增项。
    for (final entry in wanted.values) {
      if (_entries.any(
        (e) => e.plugin.manifest.id == entry.plugin.manifest.id,
      )) {
        continue;
      }
      _entries.add(entry);
      await _openEntry(entry);
    }
    if (mounted) setState(() {});
  }

  Future<void> _openEntry(_InjectionEntry entry) async {
    if (!_visible) return;
    final session = SessionManager.instance.session;
    if (session.token.isEmpty) return;
    try {
      final pluginSession = await PluginSessionRegistry.instance.acquire(
        pluginId: entry.plugin.manifest.id,
        binaryPath: entry.plugin.binaryPath!,
        packagePath: entry.plugin.packagePath,
        host: JsPluginHostInfo(
          pluginId: entry.plugin.manifest.id,
          username: session.userName,
          displayName: session.displayName,
          userId: session.userId,
          schoolCode: session.schoolCode,
          schoolName: session.schoolName,
          apiBaseUrl: session.apiBaseUrl,
        ),
        dataDirectory:
            '${entry.plugin.directoryPath}${Platform.pathSeparator}.zytb-data',
      );
      entry.session = pluginSession;
      pluginSession.configure(
        onHideInjection: () async {
          entry.hidden = true;
          if (mounted) setState(() {});
        },
      );
      await entry.subscription?.cancel();
      entry.subscription = pluginSession.trees.listen((tree) {
        if (!mounted) return;
        entry.tree = tree;
        setState(() {});
      });
      await pluginSession.openPage(entry.definition.pageId, const {});
      entry.tree = pluginSession.latestTree;
      if (mounted) setState(() {});
    } catch (error) {
      debugPrint('[PluginInjection] ${entry.plugin.manifest.id} 失败：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!PluginFeature.enabled) return widget.child;
    final visibleEntries = _visible
        ? _entries
              .where((entry) => entry.tree != null && !entry.hidden)
              .toList()
        : const <_InjectionEntry>[];
    if (visibleEntries.isEmpty) return widget.child;

    return Stack(
      children: [
        widget.child,
        for (final entry in visibleEntries)
          _positioned(context, entry, entry.tree!),
      ],
    );
  }

  Widget _positioned(
    BuildContext context,
    _InjectionEntry entry,
    JsNodeSpec tree,
  ) {
    final content = _InjectionContent(
      tree: tree,
      session: entry.session,
      pluginId: entry.plugin.manifest.id,
    );
    final anchor = entry.definition.anchor;
    switch (anchor) {
      case 'bottom':
        return Positioned(left: 12, right: 12, bottom: 16, child: content);
      case 'left':
        return Positioned(
          left: 0,
          top: 96,
          bottom: 96,
          width: 320,
          child: content,
        );
      case 'right':
        return Positioned(
          right: 0,
          top: 96,
          bottom: 96,
          width: 320,
          child: content,
        );
      case 'center':
        return Center(child: content);
      default:
        return Positioned(left: 12, right: 12, top: 72, child: content);
    }
  }
}

class _InjectionContent extends StatefulWidget {
  const _InjectionContent({
    required this.tree,
    required this.session,
    required this.pluginId,
  });

  final JsNodeSpec tree;
  final PluginSession? session;
  final String pluginId;

  @override
  State<_InjectionContent> createState() => _InjectionContentState();
}

class _InjectionContentState extends State<_InjectionContent> {
  late JsRenderContext _context;

  @override
  void initState() {
    super.initState();
    _context = JsRenderContext(
      onEvent: (node, event, args) =>
          widget.session?.sendEvent(node, event, args),
    );
  }

  @override
  void dispose() {
    _context.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: buildJsNode(widget.tree, _context, theme: Theme.of(context)),
    );
  }
}
