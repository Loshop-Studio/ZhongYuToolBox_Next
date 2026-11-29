import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/web/webview_prefs.dart';
import 'package:zhongyu_toolbox/features/settings/webview_settings_page.dart';
import 'package:zhongyu_toolbox/shared/widgets/web_view_browser_button.dart';

void main() {
  test('两处开关默认显示，且可以各自独立切换', () async {
    final prefs = WebViewPrefs.inMemory();
    addTearDown(prefs.dispose);
    var notified = 0;
    prefs.addListener(() => notified += 1);

    expect(prefs.showArticleBrowser, isTrue);
    expect(prefs.showLessonBrowser, isTrue);

    await prefs.setBrowserVisible(WebViewBrowserTarget.article, false);
    expect(prefs.showArticleBrowser, isFalse);
    expect(prefs.showLessonBrowser, isTrue);
    expect(notified, 1);

    // 值没变时不重复通知。
    await prefs.setBrowserVisible(WebViewBrowserTarget.article, false);
    expect(notified, 1);

    await prefs.setBrowserVisible(WebViewBrowserTarget.lesson, false);
    expect(prefs.showArticleBrowser, isFalse);
    expect(prefs.showLessonBrowser, isFalse);
    expect(notified, 2);

    await prefs.setBrowserVisible(WebViewBrowserTarget.article, true);
    expect(prefs.showArticleBrowser, isTrue);
    expect(prefs.showLessonBrowser, isFalse);
  });

  testWidgets('每处按钮只看自己的开关', (tester) async {
    final prefs = WebViewPrefs.inMemory();
    addTearDown(prefs.dispose);
    await prefs.setBrowserVisible(WebViewBrowserTarget.article, false);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            actions: [
              WebViewBrowserButton(
                target: WebViewBrowserTarget.article,
                prefs: prefs,
                onPressed: () {},
              ),
              WebViewBrowserButton(
                target: WebViewBrowserTarget.lesson,
                prefs: prefs,
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
    // 在线专栏已关闭，只剩优客畅学的按钮。
    expect(find.byTooltip('浏览器打开'), findsOneWidget);

    await prefs.setBrowserVisible(WebViewBrowserTarget.lesson, false);
    await tester.pump();
    expect(find.byTooltip('浏览器打开'), findsNothing);

    await prefs.setBrowserVisible(WebViewBrowserTarget.article, true);
    await tester.pump();
    expect(find.byTooltip('浏览器打开'), findsOneWidget);
  });

  testWidgets('二级设置页可以分别开关两处', (tester) async {
    final prefs = WebViewPrefs.inMemory();
    addTearDown(prefs.dispose);

    await tester.pumpWidget(
      MaterialApp(home: WebViewSettingsPage(prefs: prefs)),
    );

    expect(find.text('在线专栏'), findsOneWidget);
    expect(find.text('优客畅学'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(2));

    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pump();
    expect(prefs.showArticleBrowser, isFalse);
    expect(prefs.showLessonBrowser, isTrue);

    await tester.tap(find.byType(SwitchListTile).last);
    await tester.pump();
    expect(prefs.showArticleBrowser, isFalse);
    expect(prefs.showLessonBrowser, isFalse);
  });
}
