import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/storage/session_manager.dart';
import '../../core/theme/theme_prefs.dart';
import 'oobe_agreement.dart';
import 'oobe_shapes.dart';
import 'oobe_steps.dart';
import 'oobe_store.dart';

/// 首次启动的新手引导（仿 Android OOBE）。
///
/// 六步：你好 → 同意协议（不可跳过）→ 加群 → 添加账号（可暂不）→
/// 个性化主题 → 功能介绍（可跳过）。
///
/// 门禁在 [appRouter] 的 redirect 里：引导没走完时任何页面都会被送回这里
/// （`/add-account` 除外，第 4 步要跳出去添加账号）。
class OobePage extends StatefulWidget {
  const OobePage({super.key, this.store, this.prefs, this.replay = false});

  /// 路由地址；`/oobe/agreement` 用同一前缀，门禁会一起放行。
  static const String route = '/oobe';

  static const int stepCount = 6;
  static const int agreementStep = 1;
  static const int accountStep = 3;
  static const int featuresStep = 5;

  /// 测试用；默认使用全局 [OobeStore.instance]。
  final OobeStore? store;

  /// 测试用；透传给主题步骤。
  final ThemePrefs? prefs;

  /// 从设置页「重新查看新手引导」进来：从第 1 步开始，走完返回原处。
  final bool replay;

  @override
  State<OobePage> createState() => _OobePageState();
}

class _OobePageState extends State<OobePage> {
  late final OobeStore _store;
  late final PageController _controller;
  late int _index;

  bool _agreed = false;
  AgreementDocument? _document;
  bool _loadingDocument = true;
  String? _documentError;

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? OobeStore.instance;
    _agreed = _store.agreementAccepted;
    _index = widget.replay ? 0 : _store.step.clamp(0, OobePage.stepCount - 1);
    // 第 4 步去添加账号，登录成功会 context.go('/home')，再被门禁弹回这里。
    // 已经登录时直接跳到下一步，不用再点一次。
    if (_index == OobePage.accountStep && SessionManager.instance.isLoggedIn) {
      _index = OobePage.accountStep + 1;
    }
    _store.rememberStep(_index);
    _controller = PageController(initialPage: _index);
    _loadDocument();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadDocument() async {
    try {
      final document = await OobeAgreement.load();
      if (!mounted) return;
      setState(() {
        _document = document;
        _loadingDocument = false;
        _documentError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingDocument = false;
        _documentError = '协议读取失败：$error';
      });
    }
  }

  void _goTo(int target) {
    final next = target.clamp(0, OobePage.stepCount - 1);
    if (next == _index) return;
    setState(() => _index = next);
    _store.rememberStep(next);
    if (_controller.hasClients) {
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _back() {
    if (_index > 0) {
      _goTo(_index - 1);
      return;
    }
    if (widget.replay && context.canPop()) context.pop();
  }

  Future<void> _addAccount() async {
    await context.push('/add-account');
    if (!mounted) return;
    if (SessionManager.instance.isLoggedIn) {
      _goTo(OobePage.accountStep + 1);
    } else {
      setState(() {});
    }
  }

  Future<void> _finish() async {
    await _store.complete();
    if (!mounted) return;
    if (widget.replay) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/home');
      }
      return;
    }
    context.go(
      SessionManager.instance.isLoggedIn ? '/home' : '/login',
    );
  }

  String get _primaryLabel {
    return switch (_index) {
      0 => '开始',
      OobePage.agreementStep => '同意并继续',
      OobePage.accountStep =>
        SessionManager.instance.isLoggedIn ? '下一步' : '添加账号',
      OobePage.featuresStep => '完成',
      _ => '下一步',
    };
  }

  bool get _primaryEnabled {
    if (_index == OobePage.agreementStep) return _agreed;
    return true;
  }

  String? get _secondaryLabel =>
      _index == OobePage.accountStep ? '暂不' : null;

  void _onPrimary() {
    if (!_primaryEnabled) return;
    switch (_index) {
      case OobePage.agreementStep:
        if (!_agreed) return;
        _goTo(_index + 1);
      case OobePage.accountStep:
        if (!SessionManager.instance.isLoggedIn) {
          _addAccount();
          return;
        }
        _goTo(_index + 1);
      case OobePage.featuresStep:
        _finish();
      default:
        _goTo(_index + 1);
    }
  }

  void _onSecondary() {
    if (_index == OobePage.accountStep) _goTo(_index + 1);
  }

  Future<void> _toggleAgreement(bool value) async {
    setState(() => _agreed = value);
    if (value) {
      // 同意记录立即落盘：即使用户下一步就杀掉进程，也不用重新读一遍协议。
      await _store.acceptAgreement(
        version: _document?.version.isNotEmpty == true
            ? _document!.version
            : OobeStore.agreementVersion,
      );
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.enter) {
      if (_primaryEnabled) {
        _onPrimary();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (_index > 0) {
        _back();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Focus(
          autofocus: true,
          onKeyEvent: _handleKey,
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, result) {
              if (didPop) return;
              _back();
            },
            child: ListenableBuilder(
              listenable: SessionManager.instance,
              builder: (context, _) => Stack(
                children: [
                  // 第一屏已经有整块 M3E 底纹，其它步骤在角落留一片扇贝形。
                  if (_index != 0)
                    Positioned(
                      right: -170,
                      top: -180,
                      child: OobeAmbientShape(
                        diameter: 280,
                        opacity: scheme.brightness == Brightness.dark
                            ? 0.3
                            : 0.45,
                      ),
                    ),
                  Column(
                    children: [
                      _buildHeader(context, scheme),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, pageConstraints) {
                            // 步骤内容的可用高度：第一屏的 M3E 底纹要按它缩放。
                            final viewHeight = pageConstraints.maxHeight;
                            return PageView.builder(
                              controller: _controller,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: OobePage.stepCount,
                              itemBuilder: (context, index) => _StepScroll(
                                viewHeight: viewHeight,
                                // 第一屏（你好）居中更像欢迎页，后面几屏贴着顶部更好读。
                                centered: index == 0,
                                child: switch (index) {
                                  0 => OobeWelcomeStep(viewHeight: viewHeight),
                                  OobePage.agreementStep => OobeAgreementStep(
                                    document: _document,
                                    loading: _loadingDocument,
                                    error: _documentError,
                                    agreed: _agreed,
                                    onToggle: _toggleAgreement,
                                    onOpenFull: () =>
                                        context.push(AgreementPage.route),
                                    onReload: _loadDocument,
                                  ),
                                  2 => const OobeQqStep(),
                                  OobePage.accountStep =>
                                    const OobeAccountStep(),
                                  4 => OobeThemeStep(prefs: widget.prefs),
                                  _ => const OobeFeaturesStep(),
                                },
                              ),
                            );
                          },
                        ),
                      ),
                      _buildBottomBar(context, scheme),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ColorScheme scheme) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 10, 2),
          child: Row(
            children: [
              SizedBox(
                width: 176,
                child: OobeShapeProgress(
                  index: _index,
                  count: OobePage.stepCount,
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 64,
                height: 34,
                child: _index == OobePage.featuresStep
                    ? TextButton(
                        onPressed: _finish,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          shape: const StadiumBorder(),
                        ),
                        child: const Text('跳过'),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context, ColorScheme scheme) {
    final secondary = _secondaryLabel;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Row(
            children: [
              if (_index > 0 || (widget.replay && _index == 0))
                TextButton(
                  onPressed: _back,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('上一步'),
                ),
              const Spacer(),
              if (secondary != null) ...[
                TextButton(
                  onPressed: _onSecondary,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(secondary),
                ),
                const SizedBox(width: 8),
              ],
              FilledButton(
                onPressed: _primaryEnabled ? _onPrimary : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(148, 52),
                  shape: const StadiumBorder(),
                  textStyle: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(_primaryLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 每一步统一的可滚动容器：窗口矮时可以滚动，宽屏时内容居中限宽。
class _StepScroll extends StatelessWidget {
  const _StepScroll({
    required this.child,
    required this.viewHeight,
    this.centered = false,
  });

  final Widget child;

  /// PageView 这层的高度（不含顶部指示器与底部按钮）。
  final double viewHeight;

  /// 内容不满一屏时是否垂直居中。
  final bool centered;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: viewHeight - 24),
        child: Align(
          alignment: centered ? Alignment.center : Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: child,
          ),
        ),
      ),
    );
  }
}
