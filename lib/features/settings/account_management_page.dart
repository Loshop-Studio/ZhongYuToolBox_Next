import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/storage/session_manager.dart';
import '../../data/models/account.dart';
import '../../shared/widgets/common.dart';
import '../auth/account_tile.dart';
import '../auth/sms_verification_dialog.dart';

/// 账号管理二级页：添加 / 切换 / 删除账号、退出登录都收在这里。
///
/// 设置页只保留一个「账号管理」入口。
class AccountManagementPage extends StatefulWidget {
  const AccountManagementPage({super.key});

  @override
  State<AccountManagementPage> createState() => _AccountManagementPageState();
}

class _AccountManagementPageState extends State<AccountManagementPage> {
  final SessionManager _session = SessionManager.instance;
  String? _switchingId;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onChanged);
  }

  @override
  void dispose() {
    _session.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _switch(Account account) async {
    if (_switchingId != null) return;
    if (_session.currentAccount?.id == account.id && _session.isLoggedIn) {
      showToast(context, '已经是当前账号');
      return;
    }
    setState(() => _switchingId = account.id);
    try {
      final ok = await _session.autoLoginFor(account);
      if (!mounted) return;
      if (ok) {
        context.go('/home');
        return;
      }
      // 新设备首次登录：服务端要求短信验证，弹窗输入验证码后重登。
      final challenge = _session.pendingSmsChallenge;
      if (challenge != null) {
        final verified = await showSmsVerificationDialog(
          context,
          challenge: challenge,
          password: account.password,
        );
        if (!mounted) return;
        if (verified != null) context.go('/home');
        return;
      }
      showToast(context, _session.lastError ?? '登录失败，请检查账号密码');
    } finally {
      if (mounted) setState(() => _switchingId = null);
    }
  }

  Future<void> _logout() async {
    final ok = await confirmDialog(
      context,
      title: '退出登录',
      content: '退出后需要重新点击账号登录，账号信息会保留在本机。',
      confirmText: '退出',
      danger: true,
    );
    if (!ok) return;
    await SessionManager.instance.logout();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _session.accounts;
    final error = Theme.of(context).colorScheme.error;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('账号管理'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/add-account'),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('添加'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              const ListTile(
                leading: Icon(Icons.people_outline),
                title: Text('本机账号'),
                subtitle: Text('点击切换账号，长按（桌面右键）删除'),
              ),
              if (accounts.isEmpty)
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(_session.displayName),
                  subtitle: Text(
                    '${_session.schoolLabel} · 尚未添加账号',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => context.push('/login'),
                )
              else
                for (final account in accounts)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: AccountTile(
                      account: account,
                      active:
                          _session.currentAccount?.id == account.id &&
                          _session.isLoggedIn,
                      busy: _switchingId == account.id,
                      onTap: () => _switch(account),
                      onMore: (position) => showAccountActions(
                        context,
                        account,
                        anchor: position,
                      ),
                    ),
                  ),
              const Divider(height: 32),
              ListTile(
                leading: Icon(Icons.logout, color: error),
                title: Text('退出登录', style: TextStyle(color: error)),
                subtitle: const Text('账号仍会保留，可随时一键登录'),
                onTap: _logout,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
