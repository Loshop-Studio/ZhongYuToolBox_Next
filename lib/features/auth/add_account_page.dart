import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/storage/session_manager.dart';
import '../../data/models/sms_verification.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/md3e_surfaces.dart';
import 'sms_verification_dialog.dart';

/// 表单页内容限宽（卡片网格比纯表单略宽，两列在学校名较长时更舒服）
const double _formMaxWidth = 640;
const double _gridMaxWidth = 860;

/// 底部悬浮条的估算高度：滚动内容按它留出不被遮挡的空白；
/// 「其它学校」被选中时悬浮条会多出一行学校代码输入框。
const double _barBaseHeight = 76;
const double _barWithFieldHeight = 148;

/// 「其它学校」这一项的哨兵值（不会和真实学校代码冲突）
const String _otherCode = 'other';

/// 第一步：选择学校
class AddAccountSchoolPage extends StatefulWidget {
  const AddAccountSchoolPage({super.key});

  @override
  State<AddAccountSchoolPage> createState() => _AddAccountSchoolPageState();
}

class _AddAccountSchoolPageState extends State<AddAccountSchoolPage> {
  final SessionManager _session = SessionManager.instance;
  final TextEditingController _codeController = TextEditingController();
  String _selected = AppConfig.schoolPresets.first.code;
  bool _loading = false;

  bool get _isOther => _selected == _otherCode;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    if (_loading) return;
    final code = _isOther ? _codeController.text.trim() : _selected;
    if (code.isEmpty) {
      showToast(context, '请输入学校代码');
      return;
    }
    setState(() => _loading = true);
    var schoolName = _presetName(code);
    try {
      final discover = await _session.discoverSchool(code);
      final lower = discover.name.toLowerCase();
      if (lower.isNotEmpty &&
          lower != 'unknown' &&
          lower != code.toLowerCase()) {
        schoolName = discover.name;
      }
    } catch (_) {
      // 发现失败不阻塞，交给登录步骤给出明确错误
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (!mounted) return;
    context.push(
      '/add-account/credential?code=${Uri.encodeComponent(code)}'
      '&name=${Uri.encodeComponent(schoolName)}',
    );
  }

  String _presetName(String code) {
    for (final preset in AppConfig.schoolPresets) {
      if (preset.code == code && preset.name.isNotEmpty) return preset.name;
    }
    return code.toUpperCase();
  }

  void _select(String code) {
    if (_selected == code) return;
    setState(() => _selected = code);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _FloatingActionScaffold(
      title: '添加账号',
      maxWidth: _gridMaxWidth,
      barHeight: _isOther ? _barWithFieldHeight : _barBaseHeight,
      actionBar: _buildBar(context),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _StepHeader(
            step: 1,
            title: '选择学校',
            subtitle: '每个学校是独立的一套服务，选错会导致登录失败',
          ),
          const SizedBox(height: 18),
          _buildGrid(context),
          const SizedBox(height: 20),
          Text(
            '列表里没有你的学校？选「其它学校」，输入学校代码后会自动匹配服务器地址。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(BuildContext context) {
    final cards = <Widget>[
      for (final preset in AppConfig.schoolPresets)
        _SchoolCard(
          icon: Icons.school_outlined,
          title: preset.displayName,
          code: preset.code,
          selected: _selected == preset.code,
          onTap: () => _select(preset.code),
        ),
      _SchoolCard(
        icon: Icons.add_rounded,
        title: '其它学校',
        code: _otherCode,
        caption: '手动输入学校代码',
        selected: _isOther,
        onTap: () => _select(_otherCode),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 520 ? 2 : 1;
        final itemWidth =
            (constraints.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final card in cards) SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }

  Widget _buildBar(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final schoolName = _isOther ? '其它学校' : _presetName(_selected);

    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isOther) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AppTextField(
                  controller: _codeController,
                  label: '学校代码',
                  hint: '例如 sxz',
                  autofocus: true,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _next(),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              if (!_isOther)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '已选择',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        schoolName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
              else
                const Spacer(),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _loading ? null : _next,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(128, 48),
                ),
                icon: _loading
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('下一步'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 第二步：输入用户名密码
class AddAccountCredentialPage extends StatefulWidget {
  const AddAccountCredentialPage({
    super.key,
    required this.schoolCode,
    required this.schoolName,
  });

  final String schoolCode;
  final String schoolName;

  @override
  State<AddAccountCredentialPage> createState() =>
      _AddAccountCredentialPageState();
}

class _AddAccountCredentialPageState extends State<AddAccountCredentialPage> {
  final TextEditingController _userController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscure = true;
  bool _loading = false;

  @override
  void dispose() {
    _userController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading) return;
    final password = _passwordController.text;
    setState(() => _loading = true);
    try {
      await SessionManager.instance.login(
        schoolCode: widget.schoolCode,
        schoolName: widget.schoolName,
        userName: _userController.text,
        password: password,
      );
      if (!mounted) return;
      showToast(context, '登录成功');
      context.go('/home');
    } on SmsVerificationRequired catch (challenge) {
      // 新设备首次登录：发验证码，输入后带 smsVerificationCode 重新登录。
      if (!mounted) return;
      final verified = await showSmsVerificationDialog(
        context,
        challenge: challenge,
        password: password,
      );
      if (!mounted || verified == null) return;
      showToast(context, '登录成功');
      context.go('/home');
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _FloatingActionScaffold(
      title: '添加账号',
      maxWidth: _formMaxWidth,
      barHeight: _barBaseHeight,
      actionBar: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '当前学校',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.schoolName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: _loading ? null : _login,
            style: FilledButton.styleFrom(
              minimumSize: const Size(128, 48),
            ),
            child: _loading
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('登录'),
          ),
        ],
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StepHeader(
            step: 2,
            title: '输入账号密码',
            subtitle: '使用「${widget.schoolName}」的账号登录',
          ),
          const SizedBox(height: 18),
          Md3ePanel(
            child: Row(
              children: [
                Md3eIconBadge(
                  icon: Icons.school_outlined,
                  tint: scheme.primary,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.schoolName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '学校代码 ${widget.schoolCode}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _userController,
            label: '用户名',
            hint: '输入用户名',
            autofocus: true,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _passwordController,
            label: '密码',
            hint: '输入密码',
            obscure: _obscure,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _login(),
            suffix: IconButton(
              tooltip: _obscure ? '显示密码' : '隐藏密码',
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '账号密码只保存在本机数据目录，用于下次打开应用时自动登录。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// 页面骨架：内容可滚动，底部操作条悬浮在内容之上（内容从条下方滚过）。
class _FloatingActionScaffold extends StatelessWidget {
  const _FloatingActionScaffold({
    required this.title,
    required this.content,
    required this.actionBar,
    required this.barHeight,
    required this.maxWidth,
  });

  final String title;
  final Widget content;
  final Widget actionBar;

  /// 底部条大致高度，用来给滚动内容留出不被遮挡的空白
  final double barHeight;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                barHeight + bottomInset + 24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: content,
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: _FloatingBar(child: actionBar),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 悬浮操作条：只用 M3 色调表面区分层级（主题里全局不使用投影 / 描边）。
class _FloatingBar extends StatelessWidget {
  const _FloatingBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(26),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: child,
      ),
    );
  }
}

/// 学校卡片：图标块 + 名称 / 代码 + 选中标记，整张卡片可点。
class _SchoolCard extends StatelessWidget {
  const _SchoolCard({
    required this.icon,
    required this.title,
    required this.code,
    required this.selected,
    required this.onTap,
    this.caption,
  });

  final IconData icon;
  final String title;

  /// 卡片副标题要显示的代码文本（「其它学校」传占位值）
  final String code;
  final String? caption;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    final subtitle = caption ?? '学校代码 ${code.toUpperCase()}';

    return Md3ePanel(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
      child: Row(
        children: [
          Md3eIconBadge(
            icon: icon,
            size: 44,
            tint: selected ? scheme.primary : null,
            containerColor: selected
                ? Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.14),
                    scheme.primaryContainer,
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: selected
                        ? foreground.withValues(alpha: 0.75)
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            selected
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked,
            size: selected ? 22 : 20,
            color: selected ? scheme.primary : scheme.outline,
          ),
        ],
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({
    required this.step,
    required this.title,
    this.subtitle,
  });

  final int step;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Md3eTag('第 $step 步 / 共 2 步'),
        const SizedBox(height: 10),
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }
}
