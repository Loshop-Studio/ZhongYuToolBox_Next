import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/storage/session_manager.dart';
import '../../data/models/account.dart';
import '../../shared/widgets/common.dart';
import '../../core/plugins/plugin_manager.dart';
import '../../core/plugins/plugin_models.dart';

/// 插件登录提供方创建的账号列表。
///
/// 账号直接写进 [SessionManager] 的主账号列表，切换账号会走
/// `switchAccount` → `autoLogin` → 插件 `--auth` 重新取 token/apiHost。
class PluginAccountsPage extends StatefulWidget {
  const PluginAccountsPage({super.key});

  @override
  State<PluginAccountsPage> createState() => _PluginAccountsPageState();
}

class _PluginAccountsPageState extends State<PluginAccountsPage> {
  final SessionManager _sessionManager = SessionManager.instance;
  bool _busy = false;

  Future<void> _add() async {
    final providers = PluginManager.instance.authProviders;
    if (providers.isEmpty) {
      showToast(context, '没有插件注册登录提供方');
      return;
    }
    final provider = await showDialog<RegisteredPluginProvider>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('选择登录提供方'),
        children: [
          for (final item in providers)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(item),
              child: ListTile(
                leading: const Icon(Icons.login),
                title: Text(item.provider.name),
                subtitle: Text(item.plugin.manifest.name),
              ),
            ),
        ],
      ),
    );
    if (provider == null || !mounted) return;
    final controller = TextEditingController();
    final input = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('登录 ${provider.provider.name}'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: '用户名（传给插件的 input.userName）',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(<String, Object?>{
              'userName': controller.text.trim(),
            }),
            child: const Text('登录'),
          ),
        ],
      ),
    );
    if (input == null) return;
    setState(() => _busy = true);
    try {
      await _sessionManager.loginWithProvider(provider, input: input);
      if (mounted) showToast(context, '账号已添加并切换');
    } catch (error) {
      if (mounted) showToast(context, '登录失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh(Account account) async {
    setState(() => _busy = true);
    try {
      final ok = await _sessionManager.refreshPluginAccount(account);
      if (mounted) showToast(context, ok ? 'token 已刷新' : '刷新失败');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('插件账号'),
        actions: [
          IconButton(
            onPressed: _busy ? null : _add,
            tooltip: '添加账号',
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _sessionManager,
        builder: (context, _) {
          final accounts = _sessionManager.accounts
              .where((account) => account.isPluginProvider)
              .toList(growable: false);
          if (accounts.isEmpty) {
            return const EmptyView(
              icon: Icons.person_add_alt,
              text: '还没有插件提供的账号',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: accounts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final account = accounts[index];
              final current =
                  _sessionManager.currentAccount?.id == account.id;
              return Card(
                child: ListTile(
                  leading: Icon(
                    current ? Icons.person : Icons.person_outline,
                    color: current
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(account.displayName),
                  subtitle: Text(
                    '${account.schoolName} · ${account.apiBaseUrl}\n'
                    'token: ${_mask(_sessionManager.session.token)}',
                    maxLines: 3,
                  ),
                  isThreeLine: true,
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'switch') {
                        await _sessionManager.switchAccount(account);
                        if (mounted) setState(() {});
                      }
                      if (value == 'refresh') await _refresh(account);
                      if (value == 'delete') {
                        await _sessionManager.removeAccount(account);
                      }
                    },
                    itemBuilder: (context) => [
                      if (!current)
                        const PopupMenuItem(
                          value: 'switch',
                          child: Text('切换到此账号'),
                        ),
                      const PopupMenuItem(
                        value: 'refresh',
                        child: Text('刷新 token'),
                      ),
                      const PopupMenuItem(value: 'delete', child: Text('删除')),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  String _mask(String token) {
    if (token.length <= 8) return token;
    return '${token.substring(0, 4)}…${token.substring(token.length - 4)}';
  }
}


