import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/mcp/mcp_android_foreground.dart';
import '../../core/mcp/mcp_runtime.dart';
import '../../core/mcp/mcp_service.dart';
import '../../core/mcp/mcp_settings.dart';
import '../../core/mcp/mcp_tool.dart';
import '../../core/mcp/mcp_tool_utils.dart';
import '../../core/mcp/mcp_webview_registry.dart';
import '../../core/network/api_exception.dart';
import '../../shared/widgets/common.dart';

/// MCP 服务管理页：开关、地址、令牌、客户端配置、工具目录、WebView 读取、日志。
class McpPage extends StatefulWidget {
  const McpPage({super.key});

  @override
  State<McpPage> createState() => _McpPageState();
}

class _McpPageState extends State<McpPage> with WidgetsBindingObserver {
  final McpService _service = McpService.instance;
  final McpSettings _settings = McpSettings.instance;
  final TextEditingController _search = TextEditingController();

  bool _busy = false;
  bool _showToken = false;
  bool _androidForegroundRunning = false;
  bool _overlayPermission = false;
  bool _androidBusy = false;
  String _keyword = '';
  String _category = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!_service.initialized) {
      unawaited(
        _service.init().then((_) => _refreshAndroidState()),
      );
    } else {
      unawaited(_refreshAndroidState());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshAndroidState(applyOverlay: true));
    }
  }

  Future<void> _refreshAndroidState({bool applyOverlay = false}) async {
    if (!Platform.isAndroid) return;
    final running = await McpAndroidForeground.isRunning();
    final permission = await McpAndroidForeground.hasOverlayPermission();
    if (applyOverlay && running && permission && _settings.androidOverlay) {
      await McpAndroidForeground.setOverlayEnabled(true);
    }
    if (applyOverlay && running && !permission) {
      // 权限被撤销时收掉残留悬浮窗；重新授权后上面的分支会恢复。
      await McpAndroidForeground.setOverlayEnabled(false);
    }
    if (!mounted) return;
    setState(() {
      _androidForegroundRunning = running;
      _overlayPermission = permission;
    });
  }

  Future<void> _toggleAndroidOverlay(bool value) async {
    if (_androidBusy) return;
    setState(() => _androidBusy = true);
    try {
      if (value && !_overlayPermission) {
        // 先记住开关，用户从系统设置返回时 didChangeAppLifecycleState 会自动应用。
        await _service.setAndroidOverlay(true);
        final opened = await McpAndroidForeground.requestOverlayPermission();
        if (mounted) {
          showToast(context, opened ? '请允许「显示在其他应用上层」，返回后自动生效' : '无法打开悬浮窗授权页');
        }
      } else {
        await _service.setAndroidOverlay(value);
      }
    } catch (error) {
      if (mounted) showToast(context, '悬浮窗设置失败：${errorText(error)}');
    } finally {
      await _refreshAndroidState(applyOverlay: true);
      if (mounted) setState(() => _androidBusy = false);
    }
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.setEnabled(value);
    } catch (error) {
      if (mounted) {
        showToast(context, 'MCP 服务操作失败：${errorText(error)}');
      }
    } finally {
      await _refreshAndroidState(applyOverlay: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restart() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.restart();
      if (mounted) showToast(context, 'MCP 服务已重启');
    } catch (error) {
      if (mounted) showToast(context, '重启失败：${errorText(error)}');
    } finally {
      await _refreshAndroidState(applyOverlay: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editPort() async {
    final controller = TextEditingController(text: '${_settings.port}');
    final port = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('修改 MCP 端口'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: '端口',
            helperText: '1024-65535；若被占用会自动顺延最多 9 个端口',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(int.tryParse(controller.text.trim())),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (port == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.setPort(port);
      if (mounted) showToast(context, '端口已更新');
    } catch (error) {
      if (mounted) showToast(context, '端口修改失败：${errorText(error)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _regenerateToken() async {
    final confirmed = await confirmDialog(
      context,
      title: '重新生成访问令牌？',
      content: '已在使用的 MCP 客户端需要更新请求头里的令牌，否则会收到 401。',
      confirmText: '重新生成',
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await _service.regenerateToken();
      if (!mounted) return;
      setState(() => _showToken = true);
      showToast(context, '访问令牌已更新');
    } catch (error) {
      if (mounted) showToast(context, '生成失败：${errorText(error)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _copy(String text, [String label = '已复制']) {
    Clipboard.setData(ClipboardData(text: text));
    showToast(context, label);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('MCP 服务'),
        actions: [
          IconButton(
            tooltip: '重启服务',
            onPressed: _busy || !_service.running ? null : _restart,
            icon: const Icon(Icons.restart_alt),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: AnimatedBuilder(
        animation: _service,
        builder: (context, _) {
          final tools = _service.registry.tools;
          final webviews = McpWebViewRegistry.instance.entries;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  _statusCard(tools.length, webviews.length),
                  const SizedBox(height: 12),
                  _securityNote(),
                  if (Platform.isAndroid) ...[
                    const SizedBox(height: 12),
                    _androidKeepAliveCard(),
                  ],
                  const SizedBox(height: 20),
                  _sectionTitle('客户端接入'),
                  const SizedBox(height: 8),
                  _clientConfig(),
                  const SizedBox(height: 24),
                  _sectionTitle(
                    '工具',
                    trailing: Text(
                      '${tools.length} 个',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _toolFilter(tools),
                  const SizedBox(height: 8),
                  _toolList(tools),
                  const SizedBox(height: 24),
                  _sectionTitle(
                    'App 内 WebView',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${webviews.length} 个',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () {
                            McpWebViewRegistry.instance.clearDead();
                          },
                          icon: const Icon(Icons.cleaning_services, size: 16),
                          label: const Text('清理失效'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '这里的页面由 App 内 WebView 实时提供。MCP 读取的是当前 DOM 的 '
                    '可见文本与 outerHTML，不只是地址。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  _webViewList(webviews),
                  const SizedBox(height: 24),
                  _logSection(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _statusCard(int toolCount, int webViewCount) {
    final running = _service.running;
    final scheme = Theme.of(context).colorScheme;
    final endpoint = running
        ? _service.endpoint
        : 'http://127.0.0.1:${_settings.port}/mcp';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              scheme.primaryContainer.withValues(alpha: 0.55),
              scheme.surface,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  running ? Icons.hub : Icons.hub_outlined,
                  color: running ? scheme.primary : scheme.outline,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        running ? 'MCP 服务运行中' : 'MCP 服务已停止',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        running
                            ? '仅监听本机回环地址，AI 客户端可直接调用工具'
                            : '开启后，AI 客户端可通过本机 HTTP 使用工具箱全部能力',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (_busy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Switch(value: _settings.enabled, onChanged: _toggle),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    endpoint,
                    style: Theme.of(
                      context,
                    ).textTheme.titleSmall?.copyWith(fontFamily: 'monospace'),
                  ),
                ),
                IconButton(
                  tooltip: '复制端点',
                  onPressed: () => _copy(endpoint, 'MCP 端点已复制'),
                  icon: const Icon(Icons.copy, size: 18),
                ),
                IconButton(
                  tooltip: '修改端口',
                  onPressed: _busy ? null : _editPort,
                  icon: const Icon(Icons.settings_ethernet, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.key_outlined,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: SelectableText(
                    _showToken ? _settings.token : '•' * 28,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                  ),
                ),
                IconButton(
                  tooltip: _showToken ? '隐藏令牌' : '显示令牌',
                  onPressed: () => setState(() => _showToken = !_showToken),
                  icon: Icon(
                    _showToken ? Icons.visibility_off : Icons.visibility,
                    size: 18,
                  ),
                ),
                IconButton(
                  tooltip: '复制令牌',
                  onPressed: () => _copy(_settings.token, '访问令牌已复制'),
                  icon: const Icon(Icons.copy_all, size: 18),
                ),
                IconButton(
                  tooltip: '重新生成令牌',
                  onPressed: _busy ? null : _regenerateToken,
                  icon: const Icon(Icons.autorenew, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _stat('工具', '$toolCount'),
                _stat('WebView', '$webViewCount'),
                _stat('请求', '${McpRuntime.requestCount}'),
                _stat('协议', '2025-06-18'),
              ],
            ),
            if (_service.lastError != null) ...[
              const SizedBox(height: 12),
              Text(_service.lastError!, style: TextStyle(color: scheme.error)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(width: 6),
          Text(value, style: Theme.of(context).textTheme.labelLarge),
        ],
      ),
    );
  }

  Widget _securityNote() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, size: 20, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '服务只绑定 127.0.0.1，不会暴露到局域网；所有请求必须携带 Bearer 令牌。'
              '关闭开关会立即停止监听。令牌等同于当前账号的数据权限，请勿发给他人。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _retryAndroidForeground() async {
    if (_androidBusy || !_service.running) return;
    setState(() => _androidBusy = true);
    try {
      final ok = await McpAndroidForeground.start(
        port: _service.port,
        overlay: _settings.androidOverlay,
      );
      if (mounted) {
        showToast(context, ok ? '前台服务已启动' : '启动失败，请检查通知/后台权限');
      }
    } finally {
      await _refreshAndroidState(applyOverlay: true);
      if (mounted) setState(() => _androidBusy = false);
    }
  }

  Widget _androidKeepAliveCard() {
    final scheme = Theme.of(context).colorScheme;
    final overlaySwitchOn = _settings.androidOverlay && _overlayPermission;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.phone_android, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '安卓后台常驻',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _androidForegroundRunning
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _androidForegroundRunning ? '前台服务运行中' : '未运行',
                    style: TextStyle(
                      fontSize: 10,
                      color: _androidForegroundRunning
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '刷新状态',
                  onPressed: _androidBusy
                      ? null
                      : () => _refreshAndroidState(applyOverlay: true),
                  icon: const Icon(Icons.refresh, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '开启 MCP 时会启动前台服务与常驻通知，切到后台后 MCP 仍可被 AI 客户端访问；'
              '关闭 MCP 后服务自动停止。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            if (_service.running && !_androidForegroundRunning)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _androidBusy ? null : _retryAndroidForeground,
                  icon: const Icon(Icons.restart_alt, size: 16),
                  label: const Text('重试前台服务'),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.picture_in_picture_alt_outlined),
              title: const Text('悬浮窗'),
              subtitle: Text(
                _overlayPermission
                    ? '显示一个可拖动的 MCP 状态小窗，点击回到 App'
                    : '需要「显示在其他应用上层」权限；未授权时只保留前台服务',
              ),
              value: overlaySwitchOn,
              onChanged: _androidBusy ? null : _toggleAndroidOverlay,
            ),
            if (!_overlayPermission)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _androidBusy
                      ? null
                      : () => _toggleAndroidOverlay(true),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('授予悬浮窗权限'),
                ),
              ),
            const SizedBox(height: 4),
            Text(
              '部分手机（小米/华为/OPPO 等）还需要在系统设置里允许「自启动」'
              '或「后台运行」，否则仍可能被厂商省电策略清理。',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _clientConfig() {
    final endpoint = _service.running
        ? _service.endpoint
        : 'http://127.0.0.1:${_settings.port}/mcp';
    final token = _settings.token;
    final cursorConfig =
        '{\n'
        '  "mcpServers": {\n'
        '    "zhongyu-toolbox": {\n'
        '      "url": "$endpoint",\n'
        '      "headers": { "Authorization": "Bearer $token" }\n'
        '    }\n'
        '  }\n'
        '}';
    final claudeConfig =
        '{\n'
        '  "mcpServers": {\n'
        '    "zhongyu-toolbox": {\n'
        '      "command": "npx",\n'
        '      "args": [\n'
        '        "-y", "mcp-remote", "$endpoint",\n'
        '        "--header", "Authorization: Bearer $token"\n'
        '      ]\n'
        '    }\n'
        '  }\n'
        '}';
    return Card(
      child: ExpansionTile(
        title: const Text('复制配置到 AI 客户端'),
        subtitle: const Text(
          '支持 Streamable HTTP 的客户端直接填 URL + Authorization 头',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          _configBlock(
            '通用（Streamable HTTP）',
            '端点：$endpoint\n请求头：Authorization: Bearer $token',
          ),
          const SizedBox(height: 12),
          _configBlock('Cursor / VS Code 等（mcp.json）', cursorConfig),
          const SizedBox(height: 12),
          _configBlock('Claude Desktop（mcp-remote 桥接）', claudeConfig),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                _copy('端点：$endpoint\nAuthorization: Bearer $token', '连接信息已复制');
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('复制端点 + 令牌'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _configBlock(String title, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.labelLarge),
            ),
            IconButton(
              tooltip: '复制',
              onPressed: () => _copy(content),
              icon: const Icon(Icons.copy, size: 16),
            ),
          ],
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
          ),
          child: SelectableText(
            content,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(String title, {Widget? trailing}) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _toolFilter(List<McpTool> tools) {
    final categories = <String>{};
    for (final tool in tools) {
      categories.add(tool.category);
    }
    final ordered = categories.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _search,
          onChanged: (value) => setState(() => _keyword = value.trim()),
          decoration: InputDecoration(
            isDense: true,
            hintText: '搜索工具名或说明',
            prefixIcon: const Icon(Icons.search, size: 20),
            border: const OutlineInputBorder(),
            suffixIcon: _keyword.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      _search.clear();
                      setState(() => _keyword = '');
                    },
                    icon: const Icon(Icons.close, size: 18),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('全部'),
                selected: _category.isEmpty,
                onSelected: (_) => setState(() => _category = ''),
              ),
              for (final category in ordered) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(category),
                  selected: _category == category,
                  onSelected: (_) => setState(() => _category = category),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _toolList(List<McpTool> tools) {
    final keyword = _keyword.toLowerCase();
    final filtered = tools.where((tool) {
      if (_category.isNotEmpty && tool.category != _category) return false;
      if (keyword.isEmpty) return true;
      return tool.name.toLowerCase().contains(keyword) ||
          tool.title.toLowerCase().contains(keyword) ||
          tool.description.toLowerCase().contains(keyword);
    }).toList();
    if (filtered.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: Text('没有匹配的工具')),
      );
    }
    final grouped = <String, List<McpTool>>{};
    for (final tool in filtered) {
      grouped.putIfAbsent(tool.category, () => []).add(tool);
    }
    return Column(
      children: [
        for (final entry in grouped.entries)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(
              title: Text(entry.key),
              subtitle: Text('${entry.value.length} 个工具'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              children: [for (final tool in entry.value) _toolTile(tool)],
            ),
          ),
      ],
    );
  }

  Widget _toolTile(McpTool tool) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 0, vertical: 2),
      title: Row(
        children: [
          Flexible(child: Text(tool.title)),
          const SizedBox(width: 8),
          if (tool.readOnly)
            _tag('只读', scheme.secondaryContainer, scheme.onSecondaryContainer),
          if (tool.destructive)
            _tag('写', scheme.errorContainer, scheme.onErrorContainer),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tool.name, style: const TextStyle(fontFamily: 'monospace')),
          const SizedBox(height: 2),
          Text(tool.description),
        ],
      ),
      trailing: const Icon(Icons.chevron_right, size: 18),
      onTap: () {
        showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(tool.title),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: SelectableText(
                  '${tool.name}\n\n${tool.description}\n\n参数 Schema：\n'
                  '${prettyJson(tool.inputSchema)}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('关闭'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _tag(String label, Color background, Color foreground) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label, style: TextStyle(fontSize: 10, color: foreground)),
    );
  }

  Widget _webViewList(List<McpWebViewEntry> entries) {
    if (entries.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(
                Icons.web_asset_off,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  '还没有 WebView 页面。进入专栏文章、课程章节、题目页、公告，'
                  '或让 MCP 调用 tb_webview_open 打开网址后会出现在这里。',
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        for (final entry in entries.reversed)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(
                entry.alive ? Icons.web_asset : Icons.web_asset_off,
                color: entry.alive
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
              ),
              title: Text(
                '#${entry.id} ${entry.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.url.isEmpty ? '（未加载地址）' : entry.url,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (entry.lastTextPreview.isNotEmpty)
                    Text(
                      entry.lastTextPreview.replaceAll(RegExp(r'\s+'), ' '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: '读取文本',
                    onPressed: () => _readWebView(entry, html: false),
                    icon: const Icon(Icons.notes, size: 20),
                  ),
                  IconButton(
                    tooltip: '读取原始 HTML',
                    onPressed: () => _readWebView(entry, html: true),
                    icon: const Icon(Icons.code, size: 20),
                  ),
                ],
              ),
              isThreeLine: entry.lastTextPreview.isNotEmpty,
            ),
          ),
      ],
    );
  }

  Future<void> _readWebView(McpWebViewEntry entry, {required bool html}) async {
    showToast(context, html ? '正在读取原始 HTML…' : '正在读取页面文本…');
    try {
      final content = await McpWebViewRegistry.instance.read(entry);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(html ? '原始 HTML · #${entry.id}' : '页面文本 · #${entry.id}'),
          content: SizedBox(
            width: 720,
            height: 520,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  content.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        html ? content.html : content.text,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                _copy(html ? content.html : content.text, '内容已复制');
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('复制全部'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) showToast(context, '读取失败：${errorText(error)}');
    }
  }

  Widget _logSection() {
    final logs = _service.logs;
    return Card(
      child: ExpansionTile(
        title: const Text('请求日志'),
        subtitle: Text('最近 ${logs.length} 条'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (logs.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Text('还没有请求'))
          else
            SizedBox(
              height: 280,
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: logs.length,
                itemBuilder: (context, index) {
                  final log = logs[index];
                  final time =
                      '${log.time.hour.toString().padLeft(2, '0')}:'
                      '${log.time.minute.toString().padLeft(2, '0')}:'
                      '${log.time.second.toString().padLeft(2, '0')}';
                  final label = log.toolName.isNotEmpty
                      ? log.toolName
                      : log.rpcMethod;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Text(
                      time,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                    ),
                    title: Text(
                      '$label  ${log.duration.inMilliseconds}ms',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: log.error.isEmpty
                        ? null
                        : Text(
                            log.error,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                    trailing: Text(
                      '${log.status}',
                      style: TextStyle(
                        color: log.isError
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                },
              ),
            ),
          if (logs.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _service.clearLogs(),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('清空日志'),
              ),
            ),
        ],
      ),
    );
  }
}
