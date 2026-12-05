import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/theme/app_theme.dart';
import 'package:zhongyu_toolbox/core/theme/theme_prefs.dart';
import 'package:zhongyu_toolbox/features/settings/display_personalization_page.dart';
import 'package:zhongyu_toolbox/shared/widgets/content_html_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('亮暗主题', () {
    test('深色主题的 ColorScheme 与表面色都是暗色', () {
      final dark = AppTheme.dark();
      expect(dark.brightness, Brightness.dark);
      expect(dark.colorScheme.brightness, Brightness.dark);
      expect(dark.scaffoldBackgroundColor, dark.colorScheme.surface);
      expect(dark.appBarTheme.backgroundColor, dark.colorScheme.surface);
      expect(dark.cardTheme.color, dark.colorScheme.surfaceContainerLow);
    });

    test('亮色与深色共用同一个主题色种子', () {
      const seed = Color(0xFF00897B);
      final light = AppTheme.light(seed);
      final dark = AppTheme.dark(seed);
      // 同一色相下，深色主题的主色更亮（M3 深色主题用高色调）。
      expect(
        dark.colorScheme.primary.computeLuminance(),
        greaterThan(light.colorScheme.primary.computeLuminance()),
      );
    });

    test('固定语义色在深色主题下被提亮，亮色主题保持原色', () {
      const base = Color(0xFF1B7A4B);
      final lightScheme = AppTheme.light().colorScheme;
      final darkScheme = AppTheme.dark().colorScheme;

      expect(AppTheme.semantic(base, lightScheme), base);
      final lifted = AppTheme.semantic(base, darkScheme);
      expect(lifted, isNot(base));
      expect(
        lifted.computeLuminance(),
        greaterThan(base.computeLuminance()),
      );
    });
  });

  group('主题偏好', () {
    test('默认跟随系统', () {
      final prefs = ThemePrefs.inMemory();
      addTearDown(prefs.dispose);
      expect(prefs.brightnessMode, ThemeBrightnessMode.system);
      expect(prefs.themeMode, ThemeMode.system);
      expect(prefs.brightnessLabel, '跟随系统');
    });

    test('切换明暗会更新 ThemeMode 并通知一次', () async {
      final prefs = ThemePrefs.inMemory();
      addTearDown(prefs.dispose);
      var notified = 0;
      prefs.addListener(() => notified += 1);

      await prefs.setBrightnessMode(ThemeBrightnessMode.dark);
      expect(prefs.themeMode, ThemeMode.dark);
      expect(prefs.brightnessLabel, '深色');
      expect(notified, 1);

      // 重复设置同一个值不重复通知。
      await prefs.setBrightnessMode(ThemeBrightnessMode.dark);
      expect(notified, 1);

      await prefs.setBrightnessMode(ThemeBrightnessMode.light);
      expect(prefs.themeMode, ThemeMode.light);
      expect(notified, 2);
    });

    test('主题色模式标签与自定义颜色', () async {
      final prefs = ThemePrefs.inMemory();
      addTearDown(prefs.dispose);
      expect(prefs.colorLabel, '跟随系统');

      await prefs.setMode(ThemeColorMode.custom);
      expect(prefs.colorLabel, '自定义');

      const color = Color(0xFFAD1457);
      await prefs.setCustomColor(color);
      expect(prefs.seedColor, color);
    });
  });

  group('富文本 HTML 注入', () {
    test('亮色不注入深色样式', () {
      final html = wrapContentHtml('<p>x</p>');
      expect(html.contains('color: #E6E1E5'), isFalse);
      expect(html.contains('background-color: #FFFFFF'), isFalse);
    });

    test('深色时正文提亮、黑色内联色被覆盖、图片垫白底', () {
      final html = wrapContentHtml('<p style="color:#000">x</p>', dark: true);
      expect(html.contains('color: #E6E1E5'), isTrue);
      expect(html.contains('[style*="color:#000"]'), isTrue);
      expect(html.contains('img { background-color: #FFFFFF; }'), isTrue);
      // 原有排版约束仍然保留。
      expect(html.contains('max-width: 20% !important'), isTrue);
    });
  });

  group('显示与个性化页', () {
    testWidgets('主题三选项与主题色都在同一页，点选即生效', (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final prefs = ThemePrefs.inMemory();
      addTearDown(prefs.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: DisplayPersonalizationPage(prefs: prefs),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('显示与个性化'), findsOneWidget);
      expect(find.text('主题'), findsOneWidget);
      expect(find.text('亮色'), findsOneWidget);
      expect(find.text('深色'), findsOneWidget);
      // 「跟随系统」同时出现在明暗和主题色两处。
      expect(find.text('跟随系统'), findsWidgets);
      expect(find.text('主题色'), findsWidgets);

      await tester.tap(find.text('深色'));
      await tester.pumpAndSettle();
      expect(prefs.brightnessMode, ThemeBrightnessMode.dark);

      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      expect(prefs.mode, ThemeColorMode.custom);
    });
  });
}
