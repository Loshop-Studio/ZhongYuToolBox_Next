import 'package:flutter/material.dart';

import '../../core/web/webview_prefs.dart';

/// 内嵌网页顶栏的「浏览器打开」按钮。
///
/// 是否显示由二级设置页里对应的开关控制（在线专栏 / 优客畅学各自独立）；
/// 隐藏时返回零尺寸占位，不影响顶栏其它按钮的布局。
class WebViewBrowserButton extends StatelessWidget {
  const WebViewBrowserButton({
    super.key,
    required this.target,
    required this.onPressed,
    this.visualDensity,
    this.prefs,
  });

  /// 当前按钮属于哪个网页，决定读哪个开关。
  final WebViewBrowserTarget target;

  final VoidCallback onPressed;

  /// 传给 [IconButton.visualDensity]，桌面端顶栏用 compact。
  final VisualDensity? visualDensity;

  /// 测试用；默认使用全局 [WebViewPrefs.instance]。
  final WebViewPrefs? prefs;

  @override
  Widget build(BuildContext context) {
    final settings = prefs ?? WebViewPrefs.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        if (!settings.browserVisibleFor(target)) return const SizedBox.shrink();
        return IconButton(
          tooltip: '浏览器打开',
          visualDensity: visualDensity,
          onPressed: onPressed,
          icon: const Icon(Icons.open_in_browser),
        );
      },
    );
  }
}
