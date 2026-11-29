import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/plugins/plugin_models.dart';
import 'package:zhongyu_toolbox/shared/widgets/md3_expressive_icon_button.dart';
import 'package:zhongyu_toolbox/shared/widgets/plugin_actions.dart';

void main() {
  testWidgets('学习页右上角两个按钮共用同一套 M3E tonal 图标按钮', (tester) async {
    var shareTapped = 0;
    var lessonTapped = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            title: const Text('学习'),
            actions: [
              Md3ExpressiveIconButton(
                icon: Icons.cast_for_education,
                tooltip: '教师分享',
                label: '教师分享',
                showLabel: true,
                onPressed: () => shareTapped++,
              ),
              const SizedBox(width: 4),
              MergedPluginActionButton(
                posId: PluginPositions.studyHome,
                pageContext: const {'posId': PluginPositions.studyHome},
                nativeLabel: '优客畅学',
                nativeIcon: Icons.school_outlined,
                expressive: true,
                showLabel: true,
                onNative: () => lessonTapped++,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(Md3ExpressiveIconButton), findsNWidgets(2));
    expect(find.text('教师分享'), findsOneWidget);
    expect(find.text('优客畅学'), findsOneWidget);

    await tester.tap(find.text('教师分享'));
    await tester.tap(find.text('优客畅学'));
    await tester.pumpAndSettle();

    expect(shareTapped, 1);
    expect(lessonTapped, 1);
  });

  testWidgets('窄屏只留图标，用 tooltip 兜底', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            actions: [
              Md3ExpressiveIconButton(
                icon: Icons.cast_for_education,
                tooltip: '教师分享',
                onPressed: () => tapped++,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('教师分享'), findsNothing);
    await tester.tap(find.byTooltip('教师分享'));
    expect(tapped, 1);
  });
}
