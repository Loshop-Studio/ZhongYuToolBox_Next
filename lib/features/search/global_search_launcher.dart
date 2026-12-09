import 'package:flutter/foundation.dart';

/// 打开全局搜索的统一入口（供界面按钮使用）。
///
/// 搜索遮罩由 `GlobalSearchHost` 统一管理（快捷键 / 手势也走同一入口），
/// 其他页面只拿这个通知器发一次请求即可。
class GlobalSearchLauncher extends ChangeNotifier {
  GlobalSearchLauncher._();

  static final GlobalSearchLauncher instance = GlobalSearchLauncher._();

  int _tick = 0;
  int get tick => _tick;

  void open() {
    _tick++;
    notifyListeners();
  }
}
