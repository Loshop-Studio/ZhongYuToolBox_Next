import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/theme/app_theme.dart';
import 'package:zhongyu_toolbox/features/about/feedback_page.dart';
import 'package:zhongyu_toolbox/shared/widgets/md3e_surfaces.dart';

/// 问题反馈从弹窗改成独立页面后的回归测试：页面结构在、空描述不发请求。
void main() {
  Widget host() =>
      MaterialApp(theme: AppTheme.light(), home: const FeedbackPage());

  /// ListView 懒加载：给一个足够高的视口，提交按钮才会被构建出来。
  void useTallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('问题是独立页面：描述 / 联系方式 / 截图 / 提交都在', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(host());

    expect(find.byType(FeedbackPage), findsOneWidget);
    expect(find.text('问题描述'), findsOneWidget);
    expect(find.text('联系方式（可选）'), findsOneWidget);
    expect(find.text('截图'), findsOneWidget);
    expect(find.text('提交反馈'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.byType(Md3eSectionCard), findsNWidgets(3));
  });

  testWidgets('描述为空时只提示，不进入提交流程', (tester) async {
    useTallView(tester);
    await tester.pumpWidget(host());

    await tester.tap(find.text('提交反馈'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('请先填写问题描述'), findsOneWidget);
    // 没有切到「提交中…」，说明没发请求。
    expect(find.text('提交中…'), findsNothing);
    expect(find.text('提交反馈'), findsOneWidget);
  });
}
