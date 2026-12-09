import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/responsive/breakpoints.dart';
import '../../core/storage/session_manager.dart';
import 'global_search_controller.dart';
import 'global_search_launcher.dart';
import 'global_search_models.dart';
import 'global_search_overlay.dart';
import 'global_search_prefs.dart';

/// 全局搜索的宿主：包住整个 App，负责两件事：
///
/// 1. **打开方式**：桌面端 `Ctrl+F` / `Cmd+F`；移动端默认双指下拉
///    （可在设置里改成三指下拉或关闭——三指在很多安卓系统上是截屏手势）。
///    主页右上角的搜索按钮通过 [GlobalSearchLauncher] 走同一个入口。
/// 2. 把搜索遮罩作为 dialog 路由压在最上层，系统返回键可直接关闭。
class GlobalSearchHost extends StatefulWidget {
  const GlobalSearchHost({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  /// 根导航器 key：dialog 与结果跳转都压在它上面。
  final GlobalKey<NavigatorState> navigatorKey;

  final Widget child;

  @override
  State<GlobalSearchHost> createState() => _GlobalSearchHostState();
}

class _GlobalSearchHostState extends State<GlobalSearchHost> {
  bool _open = false;

  /// 下拉手势判定：参与判断的手指落点 / 最新位置 / 触发时间。
  final Map<int, Offset> _pointerStarts = <int, Offset>{};
  final Map<int, Offset> _pointerLast = <int, Offset>{};
  Set<int> _gesturePointers = <int>{};
  DateTime? _gestureAt;
  bool _gestureTriggered = false;

  static const double _swipeDistance = 64;
  static const double _swipeMaxDrift = 90;
  static const Duration _swipeWindow = Duration(milliseconds: 700);

  @override
  void initState() {
    super.initState();
    GlobalSearchLauncher.instance.addListener(_onLaunchRequest);
  }

  @override
  void dispose() {
    GlobalSearchLauncher.instance.removeListener(_onLaunchRequest);
    super.dispose();
  }

  void _onLaunchRequest() {
    unawaited(_show());
  }

  Future<void> _show() async {
    if (_open) return;
    if (!SessionManager.instance.isLoggedIn) return;
    final navigationContext = widget.navigatorKey.currentContext;
    if (navigationContext == null) return;
    _open = true;
    GlobalSearchResult? result;
    try {
      result = await showGeneralDialog<GlobalSearchResult>(
        context: navigationContext,
        useRootNavigator: true,
        barrierDismissible: false,
        barrierColor: Colors.transparent,
        barrierLabel: '全局搜索',
        transitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) =>
            const GlobalSearchOverlay(),
      );
    } finally {
      _open = false;
      GlobalSearchController.instance.close();
    }
    if (result == null) return;
    // 等 dialog 路由真正退出后再跳转，避免新页面压在关闭动画上。
    await Future<void>.delayed(Duration.zero);
    final targetContext = widget.navigatorKey.currentContext;
    if (targetContext == null || !targetContext.mounted) return;
    try {
      await result.activate(targetContext);
    } catch (error, stack) {
      debugPrint('[GlobalSearch] 打开结果失败: $error\n$stack');
    }
  }

  // ---------------------------------------------------------- 移动端下拉手势

  /// 当前设置需要的按指数；0 表示移动端手势已关闭。
  int get _requiredFingers =>
      GlobalSearchPrefs.instance.mobileGesture.fingers;

  /// 手机 / 平板（触摸平台）启用；窄窗口的桌面端也允许，方便调试和测试。
  bool get _gestureEnabled =>
      _requiredFingers > 0 &&
      (context.isTouchPlatform ||
          MediaQuery.sizeOf(context).width < Breakpoints.desktop);

  void _onPointerDown(PointerDownEvent event) {
    if (_open || !_gestureEnabled) return;
    _pointerStarts[event.pointer] = event.position;
    _pointerLast[event.pointer] = event.position;
    if (_pointerStarts.length == _requiredFingers &&
        _gesturePointers.isEmpty) {
      _gesturePointers = _pointerStarts.keys.toSet();
      _gestureAt = DateTime.now();
      _gestureTriggered = false;
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_open || _gestureTriggered) return;
    final start = _pointerStarts[event.pointer];
    if (start == null || !_gesturePointers.contains(event.pointer)) return;
    _pointerLast[event.pointer] = event.position;
    final startedAt = _gestureAt;
    if (startedAt == null) return;
    if (DateTime.now().difference(startedAt) > _swipeWindow) return;
    // 所有参与判断的手指都要明显向下、且基本竖直移动。
    for (final pointer in _gesturePointers) {
      final from = _pointerStarts[pointer];
      final to = _pointerLast[pointer];
      if (from == null || to == null) return;
      if (to.dy - from.dy < _swipeDistance) return;
      if ((to.dx - from.dx).abs() > _swipeMaxDrift) return;
    }
    _gestureTriggered = true;
    unawaited(_show());
  }

  void _onPointerEnded(PointerEvent event) {
    _pointerStarts.remove(event.pointer);
    _pointerLast.remove(event.pointer);
    if (_pointerStarts.length < _requiredFingers) {
      _gesturePointers = <int>{};
      _gestureAt = null;
    }
    if (_pointerStarts.isEmpty) _gestureTriggered = false;
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          unawaited(_show());
        },
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () {
          unawaited(_show());
        },
      },
      child: Listener(
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerEnded,
        onPointerCancel: _onPointerEnded,
        child: widget.child,
      ),
    );
  }
}
