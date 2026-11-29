import 'package:flutter/material.dart';

import '../../core/web/webview_prefs.dart';

/// 二级设置页：分别控制在线专栏 / 优客畅学内嵌网页的「浏览器打开」按钮。
class WebViewSettingsPage extends StatelessWidget {
  const WebViewSettingsPage({super.key, this.prefs});

  /// 测试用；默认使用全局 [WebViewPrefs.instance]。
  final WebViewPrefs? prefs;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final settings = prefs ?? WebViewPrefs.instance;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('网页设置'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListenableBuilder(
            listenable: settings,
            builder: (context, _) => ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    '「浏览器打开」按钮',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    '关闭后，对应网页的顶栏不再显示用系统浏览器打开网页的按钮。',
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.article_outlined),
                  title: const Text('在线专栏'),
                  subtitle: const Text('文章详情页顶栏（zxzl）'),
                  value: settings.showArticleBrowser,
                  onChanged: (value) => settings.setBrowserVisible(
                    WebViewBrowserTarget.article,
                    value,
                  ),
                ),
                const Divider(),
                SwitchListTile(
                  secondary: const Icon(Icons.school_outlined),
                  title: const Text('优客畅学'),
                  subtitle: const Text('章节内容页顶栏（ykcx）'),
                  value: settings.showLessonBrowser,
                  onChanged: (value) => settings.setBrowserVisible(
                    WebViewBrowserTarget.lesson,
                    value,
                  ),
                ),
                const Divider(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
