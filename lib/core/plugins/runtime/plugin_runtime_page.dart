import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/storage/session_manager.dart';
import '../../../shared/widgets/common.dart';
import '../plugin_feature.dart';
import '../plugin_manager.dart';
import '../plugin_models.dart';
import 'js_plugin_page.dart';
import 'plugin_host_bridge.dart';
import 'plugin_session.dart';

/// 正式插件路由的入口：查插件 → 校验会话 → 交给 [JsPluginPage]。
class PluginRuntimePage extends StatefulWidget {
  const PluginRuntimePage({
    super.key,
    required this.pluginId,
    required this.pageId,
    this.pageContext = const <String, Object?>{},
  });

  final String pluginId;
  final String pageId;
  final Map<String, Object?> pageContext;

  @override
  State<PluginRuntimePage> createState() => _PluginRuntimePageState();
}

class _PluginRuntimePageState extends State<PluginRuntimePage> {
  final SessionManager _session = SessionManager.instance;
  late Future<bool> _sessionReady;

  @override
  void initState() {
    super.initState();
    _sessionReady = _prepare();
  }

  Future<bool> _prepare() async {
    if (Platform.isAndroid) {
      if (!await PluginHostBridge.isInstalled()) {
        final installed = await _promptInstallHost();
        if (!installed) {
          throw const PluginHostException('未安装插件主机，无法运行插件');
        }
      }
    }
    return _session.ensureValidSession();
  }

  Future<bool> _promptInstallHost() {
    final completer = Completer<bool>();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        completer.complete(false);
        return;
      }
      completer.complete(await _installFlow());
    });
    return completer.future;
  }

  Future<bool> _installFlow() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('需要安装插件主机'),
        content: const Text(
          '运行 Go 插件需要先安装“中育插件主机”。\n\n'
          '它只负责解压并启动插件进程，和主 App 使用同一签名。'
          '安装包已随 App 打包，点“安装”后按系统提示确认即可。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('安装'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    try {
      await PluginHostBridge.install();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('安装失败：$error')));
      }
      return false;
    }
    for (var i = 0; i < 60; i += 1) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (await PluginHostBridge.isInstalled()) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (!PluginFeature.enabled) {
      return const Scaffold(
        body: EmptyView(icon: Icons.extension_off_outlined, text: '插件功能暂未开放'),
      );
    }
    final manager = PluginManager.instance;
    final plugin = manager.findPlugin(widget.pluginId);
    final page = plugin == null
        ? null
        : manager.findPage(plugin, widget.pageId);
    if (plugin == null || page == null) {
      return const Scaffold(
        body: EmptyView(
          icon: Icons.extension_off_outlined,
          text: '插件或页面不存在/已停用',
        ),
      );
    }

    return FutureBuilder<bool>(
      future: _sessionReady,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Scaffold(
            appBar: AppBar(title: Text(page.title)),
            body: const LoadingView(text: '正在准备插件运行环境…'),
          );
        }
        if (snapshot.hasError || snapshot.data != true) {
          return Scaffold(
            appBar: AppBar(title: Text(page.title)),
            body: ErrorView(
              message: snapshot.hasError
                  ? '会话准备失败：${snapshot.error}'
                  : '当前没有有效登录会话',
              onRetry: () {
                setState(() {
                  _sessionReady = _session.ensureValidSession();
                });
              },
            ),
          );
        }

        final session = _session.session;
        final binaryPath = plugin.binaryPath;
        if (binaryPath == null) {
          return Scaffold(
            appBar: AppBar(title: Text(page.title)),
            body: ErrorView(
              message: '插件不包含当前平台（$currentPluginPlatform）的二进制',
              onRetry: () => setState(() {
                _sessionReady = _session.ensureValidSession();
              }),
            ),
          );
        }
        return TbPluginPage(
          pluginId: plugin.manifest.id,
          binaryPath: binaryPath,
          packagePath: plugin.packagePath,
          pageId: page.id,
          pageContext: widget.pageContext,
          host: JsPluginHostInfo(
            pluginId: plugin.manifest.id,
            username: session.userName,
            displayName: _session.displayName,
            userId: session.userId,
            schoolCode: session.schoolCode,
            schoolName: session.schoolName,
            apiBaseUrl: session.apiBaseUrl,
            workerApiBaseUrl: AppConfig.workerApiBaseUrl,
            token: session.token,
          ),
          dataDirectory:
              '${plugin.directoryPath}${Platform.pathSeparator}.zytb-data',
          onOpenPage: (pageId, pageContext) async {
            if (!context.mounted) return;
            context.push(
              '/plugin/${Uri.encodeComponent(plugin.manifest.id)}/'
              '${Uri.encodeComponent(pageId)}',
              extra: pageContext,
            );
          },
          onNavigate: (route, extra) async {
            if (!context.mounted) return;
            context.push(route, extra: extra);
          },
          onPop: () async {
            if (!context.mounted) return;
            context.pop();
          },
        );
      },
    );
  }
}
