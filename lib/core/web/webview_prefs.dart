import 'package:flutter/foundation.dart';

import '../storage/local_store.dart';

/// 可以单独配置「浏览器打开」按钮的内嵌网页。
enum WebViewBrowserTarget {
  /// 在线专栏（zxzl）文章页。
  article,

  /// 优客畅学（ykcx）章节内容页。
  lesson,
}

/// WebView 界面偏好（持久化到 `LocalStore.settings.json`）。
///
/// 在线专栏与优客畅学的「浏览器打开」按钮各自一个开关，互不影响；
/// 默认都显示，保持旧行为。
class WebViewPrefs extends ChangeNotifier {
  WebViewPrefs._() : _persist = true;

  /// 测试 / 临时实例：不读写本地设置。
  @visibleForTesting
  WebViewPrefs.inMemory() : _persist = false;

  static final WebViewPrefs instance = WebViewPrefs._();

  static const String _kArticleBrowser = 'zy_webview_browser_article';
  static const String _kLessonBrowser = 'zy_webview_browser_lesson';

  final bool _persist;

  bool _articleBrowser = true;
  bool _lessonBrowser = true;

  /// 在线专栏文章页是否显示「浏览器打开」。
  bool get showArticleBrowser => _articleBrowser;

  /// 优客畅学章节页是否显示「浏览器打开」。
  bool get showLessonBrowser => _lessonBrowser;

  /// 按目标网页取对应开关。
  bool browserVisibleFor(WebViewBrowserTarget target) => switch (target) {
    WebViewBrowserTarget.article => _articleBrowser,
    WebViewBrowserTarget.lesson => _lessonBrowser,
  };

  Future<void> init() async {
    if (!_persist) return;
    await LocalStore.instance.init();
    _articleBrowser =
        LocalStore.instance.getString(_kArticleBrowser) != 'false';
    _lessonBrowser = LocalStore.instance.getString(_kLessonBrowser) != 'false';
    notifyListeners();
  }

  Future<void> setBrowserVisible(
    WebViewBrowserTarget target,
    bool value,
  ) async {
    if (browserVisibleFor(target) == value) return;
    switch (target) {
      case WebViewBrowserTarget.article:
        _articleBrowser = value;
      case WebViewBrowserTarget.lesson:
        _lessonBrowser = value;
    }
    notifyListeners();
    if (!_persist) return;
    await LocalStore.instance.setString(
      target == WebViewBrowserTarget.article
          ? _kArticleBrowser
          : _kLessonBrowser,
      value ? 'true' : 'false',
    );
  }
}
