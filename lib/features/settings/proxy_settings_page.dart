import 'package:flutter/material.dart';

import '../../core/network/proxy_probe.dart';
import '../../core/network/proxy_settings.dart';
import '../../shared/widgets/common.dart';

/// 二级设置页：配置业务接口使用的 HTTP 代理。
///
/// 代理只作用于业务 API（登录、账号、测评、资源列表等）；图片、附件、
/// 安装包等资源始终直连，不占用代理带宽。
class ProxySettingsPage extends StatefulWidget {
  const ProxySettingsPage({super.key, this.settings});

  /// 测试用；默认使用全局 [ProxySettings.instance]。
  final ProxySettings? settings;

  @override
  State<ProxySettingsPage> createState() => _ProxySettingsPageState();
}

class _ProxySettingsPageState extends State<ProxySettingsPage> {
  late final ProxySettings _settings =
      widget.settings ?? ProxySettings.instance;

  late final TextEditingController _endpoint;
  late final TextEditingController _username;
  late final TextEditingController _password;

  late bool _enabled;
  bool _obscurePassword = true;
  bool _saving = false;
  bool _testing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _enabled = _settings.enabled;
    _endpoint = TextEditingController(text: _settings.endpointText);
    _username = TextEditingController(text: _settings.username);
    _password = TextEditingController(text: _settings.password);
  }

  @override
  void dispose() {
    _endpoint.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  ({String host, int port})? _parsed() =>
      ProxySettings.parseEndpoint(_endpoint.text);

  Future<void> _save() async {
    final raw = _endpoint.text.trim();
    // 只有填了地址或正要启用时才校验；关闭代理时允许留空。
    if (_enabled || raw.isNotEmpty) {
      final error = ProxySettings.endpointError(raw);
      if (error != null) {
        setState(() => _error = error);
        return;
      }
    }
    final parsed = raw.isEmpty ? null : _parsed();
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await _settings.save(
        enabled: _enabled,
        host: parsed?.host ?? '',
        port: parsed?.port ?? ProxySettings.defaultPort,
        username: _username.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      // 保存后回填规范化地址（例如粘贴的 http:// 前缀会被去掉）。
      if (_settings.endpointText.isNotEmpty) {
        _endpoint.text = _settings.endpointText;
      }
      showToast(
        context,
        _enabled ? '已启用代理：${_settings.endpointText}（资源仍直连）' : '已关闭代理，业务接口恢复直连',
      );
    } catch (error) {
      if (mounted) showToast(context, '保存失败：$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _test() async {
    final error = ProxySettings.endpointError(_endpoint.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final parsed = _parsed()!;
    setState(() {
      _error = null;
      _testing = true;
    });
    final result = await ProxyProbe.check(
      host: parsed.host,
      port: parsed.port,
      username: _username.text.trim(),
      password: _password.text,
    );
    if (!mounted) return;
    setState(() => _testing = false);
    showToast(context, result ?? '代理可用：${parsed.host}:${parsed.port}');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('代理设置'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.power_settings_new_outlined),
                title: const Text('启用代理'),
                subtitle: const Text('业务接口走代理；修改后点「保存」生效'),
                value: _enabled,
                onChanged: (value) => setState(() {
                  _enabled = value;
                  _error = null;
                }),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const Key('proxy-endpoint'),
                      controller: _endpoint,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(
                        labelText: '代理地址',
                        hintText: 'http://127.0.0.1:7890',
                        helperText: '可只写 127.0.0.1:7890，也可粘贴完整 http:// 地址',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('proxy-username'),
                      controller: _username,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(
                        labelText: '用户名（可选）',
                        helperText: '需要认证的代理才填写',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('proxy-password'),
                      controller: _password,
                      obscureText: _obscurePassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: '密码（可选）',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _testing ? null : _test,
                          icon: _testing
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.network_check_outlined),
                          label: Text(_testing ? '检测中…' : '测试连接'),
                        ),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: const Text('保存'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '适用范围',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _ScopeLine(allowed: true, text: '登录、账号、测评、错题、资源列表等业务接口'),
                    _ScopeLine(allowed: false, text: '图片、附件、安装包、云笔记资源等下载内容'),
                    _ScopeLine(allowed: false, text: '内嵌网页（WebView）流量'),
                    const SizedBox(height: 8),
                    Text(
                      '仅支持 HTTP 代理（访问 HTTPS 站点时由代理做 CONNECT 隧道）；'
                      'SOCKS5 暂不支持。修改保存后立即对新的接口请求生效。',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 「走代理 / 不走代理」的适用范围说明行。
class _ScopeLine extends StatelessWidget {
  const _ScopeLine({required this.allowed, required this.text});

  final bool allowed;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            allowed ? Icons.check_circle_outline : Icons.remove_circle_outline,
            size: 18,
            color: allowed ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
