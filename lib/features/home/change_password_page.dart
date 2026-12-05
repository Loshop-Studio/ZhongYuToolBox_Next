import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/storage/session_manager.dart';
import '../../data/api/user_api.dart';
import '../../shared/widgets/common.dart';

/// 修改密码：改完把新密码同步回本机账号，自动登录才不会用旧密码失败。
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final SessionManager _session = SessionManager.instance;
  final TextEditingController _oldController = TextEditingController();
  final TextEditingController _newController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;

  @override
  void dispose() {
    _oldController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;

    final oldPassword = _oldController.text;
    final newPassword = _newController.text;
    final confirmPassword = _confirmController.text;

    if (oldPassword.isEmpty) {
      showToast(context, '请输入当前密码');
      return;
    }
    if (newPassword.isEmpty) {
      showToast(context, '请输入新密码');
      return;
    }
    if (newPassword == oldPassword) {
      showToast(context, '新密码不能与当前密码相同');
      return;
    }
    if (newPassword != confirmPassword) {
      showToast(context, '两次输入的新密码不一致');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    try {
      await UserApi.changePassword(
        oldPassword: oldPassword,
        newPassword: newPassword,
      );

      // 本机记住新密码只是便利项：写盘失败也不能把「已经改成功」显示成失败。
      var savedLocally = false;
      try {
        await _session.updateSavedPassword(newPassword);
        savedLocally = true;
      } catch (_) {
        // 写盘失败不影响改密结果，只是下次要手动输入新密码
      }

      if (!mounted) return;
      showToast(
        context,
        savedLocally ? '密码已修改' : '密码已修改，本机保存的密码未同步，下次请手动登录',
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/home');
      }
    } catch (error) {
      if (mounted) showToast(context, errorText(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _passwordField({
    required TextEditingController controller,
    required String label,
    required String hint,
    bool autofocus = false,
    TextInputAction textInputAction = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
  }) {
    return AppTextField(
      controller: controller,
      label: label,
      hint: hint,
      obscure: _obscure,
      autofocus: autofocus,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      suffix: IconButton(
        tooltip: _obscure ? '显示密码' : '隐藏密码',
        onPressed: () => setState(() => _obscure = !_obscure),
        icon: Icon(
          _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = _session.currentAccount;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('修改密码'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: account != null && account.isPluginProvider
              ? const EmptyView(
                  icon: Icons.lock_outline,
                  text: '当前账号由插件登录，密码不在学校服务端\n无法在这里修改',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                  children: [
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: const Icon(Icons.lock_reset),
                      title: const Text('修改登录密码'),
                      subtitle: Text(
                        [
                          if (_session.schoolLabel.isNotEmpty)
                            _session.schoolLabel,
                          if (_session.session.userName.isNotEmpty)
                            _session.session.userName,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _passwordField(
                              controller: _oldController,
                              label: '当前密码',
                              hint: '输入正在使用的密码',
                              autofocus: true,
                            ),
                            const SizedBox(height: 16),
                            _passwordField(
                              controller: _newController,
                              label: '新密码',
                              hint: '输入新密码',
                            ),
                            const SizedBox(height: 16),
                            _passwordField(
                              controller: _confirmController,
                              label: '确认新密码',
                              hint: '再输入一次新密码',
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _submit(),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('确认修改'),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '密码规则由学校服务端校验；修改成功后会同时更新本机保存的密码，'
                      '下次打开应用自动登录使用的是新密码。',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
