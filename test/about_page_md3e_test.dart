import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/config/app_config.dart';
import 'package:zhongyu_toolbox/core/theme/app_theme.dart';
import 'package:zhongyu_toolbox/features/about/about_page.dart';
import 'package:zhongyu_toolbox/shared/widgets/md3e_shapes.dart';
import 'package:zhongyu_toolbox/shared/widgets/md3e_surfaces.dart';

/// 关于页改成 M3E 版式后的回归测试：
/// - 头部必须是「形状家族底纹 + TB logo 徽标」；
/// - 分组条目和以前一样在（使用时长 / 检查更新 / 反馈 / 声明）；
/// - 扇贝形路径与新增资源都要能找到。

Widget _host(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: child),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('关于页头部同时有 M3E 形状底纹和 TB logo 徽标', (tester) async {
    await tester.pumpWidget(_host(const AboutHero()));
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byType(Md3eExpressiveBackdrop), findsOneWidget);
    expect(find.byType(Md3eLogoBadge), findsOneWidget);
    // 标题用当前品牌名（开发版构建是 Toolbox Dev），页面上还会有一枚同名的标签。
    expect(find.text(AppConfig.brandName), findsWidgets);
  });

  testWidgets('关于页仍保留原来的功能分组', (tester) async {
    // ListView 懒加载：给一个足够高的视口，声明等分组才会被构建。
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _host(
        AboutContent(
          usageText: '共 1 天',
          loadingUsage: false,
          versionMessage: '',
          checking: false,
          changelog: const <String>['9.9.9 测试条目'],
          onLoadUsage: () {},
          onCheckUpdate: () {},
          onFeedback: () {},
          onOpenUrl: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.text('使用时长'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
    expect(find.text('问题反馈'), findsOneWidget);
    expect(find.text('交流群'), findsOneWidget);
    expect(find.text('项目主页'), findsOneWidget);
    expect(find.text('声明'), findsOneWidget);
    // 分组标题用的是 M3E 的 labelLarge 样式组件。
    expect(find.byType(Md3eSectionTitle), findsWidgets);
  });

  test('扇贝形路径落在半径范围内且包含圆心', () {
    const center = Offset(60, 60);
    const radius = 40.0;
    const amplitude = 0.06;
    final path = md3eScallopedPath(
      center: center,
      radius: radius,
      lobes: 12,
      amplitude: amplitude,
    );
    final bounds = path.getBounds();
    final limit = radius * (1 + amplitude);

    expect(bounds.left, greaterThanOrEqualTo(center.dx - limit - 0.5));
    expect(bounds.right, lessThanOrEqualTo(center.dx + limit + 0.5));
    expect(bounds.top, greaterThanOrEqualTo(center.dy - limit - 0.5));
    expect(bounds.bottom, lessThanOrEqualTo(center.dy + limit + 0.5));
    expect(path.contains(center), isTrue);
  });

  testWidgets('关于页 logo 字形与背景音乐资源已注册', (tester) async {
    final mark = await rootBundle.load('assets/icon/logo_mark.png');
    final music = await rootBundle.load('assets/about_theme.ogg');
    expect(mark.lengthInBytes, greaterThan(1000));
    expect(music.lengthInBytes, greaterThan(100000));
  });
}
