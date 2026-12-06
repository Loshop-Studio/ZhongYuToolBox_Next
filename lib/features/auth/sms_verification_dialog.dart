import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/storage/session_manager.dart';
import '../../data/models/account.dart';
import '../../data/models/sms_verification.dart';
import '../../shared/widgets/common.dart';

/// 发送验证码：返回距离下次可重发的秒数（0 表示本次已发出）。
typedef SmsCodeSender = Future<int> Function(SmsVerificationRequired challenge);

/// 带验证码重新登录。
typedef SmsCodeVerifier =
    Future<Account> Function(SmsVerificationRequired challenge, String code);

/// 新设备登录的短信验证弹窗：发送验证码 → 用户输入 → 带验证码重新登录。
///
/// [sendCode] / [verifyCode] 默认走 [SessionManager]，测试时可以注入假实现。
/// 验证成功返回登录后的账号，取消返回 `null`。
Future<Account?> showSmsVerificationDialog(
  BuildContext context, {
  required SmsVerificationRequired challenge,
  required String password,
  SmsCodeSender? sendCode,
  SmsCodeVerifier? verifyCode,
}) {
  return showDialog<Account>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SmsVerificationDialog(
      challenge: challenge,
      password: password,
      sendCode: sendCode,
      verifyCode: verifyCode,
    ),
  );
}

class _SmsVerificationDialog extends StatefulWidget {
  const _SmsVerificationDialog({
    required this.challenge,
    required this.password,
    this.sendCode,
    this.verifyCode,
  });

  final SmsVerificationRequired challenge;
  final String password;
  final SmsCodeSender? sendCode;
  final SmsCodeVerifier? verifyCode;

  @override
  State<_SmsVerificationDialog> createState() => _SmsVerificationDialogState();
}

class _SmsVerificationDialogState extends State<_SmsVerificationDialog> {
  final TextEditingController _codeController = TextEditingController();
  Timer? _cooldownTimer;
  bool _sending = true;
  bool _submitting = false;
  int _cooldown = 0;
  String _hint = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    // 打开弹窗就发一次验证码；_sending 初始为 true，首帧先显示进度。
    unawaited(_send(first: true));
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _send({bool first = false}) async {
    if (!first) {
      if (_sending || _submitting) return;
      setState(() {
        _sending = true;
        _error = null;
      });
    }
    try {
      final wait =
          await (widget.sendCode ??
              SessionManager.instance.requestDeviceSmsCode)(widget.challenge);
      if (!mounted) return;
      setState(() {
        _sending = false;
        _hint = wait > 0
            ? '验证码刚刚已发送，请 $wait 秒后再试'
            : '验证码已发送至 ${widget.challenge.mobileLabel}';
      });
      _startCooldown(
        wait > 0 ? wait : SessionManager.smsCodeCooldown.inSeconds,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _hint = '';
        _error = errorText(error);
      });
    }
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    if (seconds <= 0) return;
    setState(() => _cooldown = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = _cooldown - 1;
      setState(() => _cooldown = next < 0 ? 0 : next);
      if (next <= 0) timer.cancel();
    });
  }

  Future<void> _submit() async {
    if (_sending || _submitting) return;
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _error = '请输入短信验证码');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final account = await (widget.verifyCode ?? _login)(
        widget.challenge,
        code,
      );
      if (!mounted) return;
      Navigator.of(context).pop(account);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = errorText(error);
      });
    }
  }

  Future<Account> _login(SmsVerificationRequired challenge, String code) {
    return SessionManager.instance.login(
      schoolCode: challenge.schoolCode,
      schoolName: challenge.schoolName,
      userName: challenge.userName,
      password: widget.password,
      webServer: challenge.webServer,
      smsVerificationCode: code,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _sending || _submitting;
    return AlertDialog(
      scrollable: true,
      title: const Text('短信验证'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '当前设备首次登录，需要短信验证。'
              '验证码会发送到账号绑定的手机 ${widget.challenge.mobileLabel}。',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _codeController,
              label: '短信验证码',
              hint: '输入手机收到的验证码',
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autofocus: true,
              enabled: !busy,
              onSubmitted: (_) => _submit(),
            ),
            if (_sending) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (_hint.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(_hint, style: theme.textTheme.bodySmall),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: busy || _cooldown > 0 ? null : () => _send(),
          child: Text(_cooldown > 0 ? '重新发送（$_cooldown）' : '重新发送'),
        ),
        FilledButton(
          onPressed: busy ? null : _submit,
          child: _submitting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('验证并登录'),
        ),
      ],
    );
  }
}
