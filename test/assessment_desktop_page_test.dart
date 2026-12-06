import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/exam.dart';
import 'package:zhongyu_toolbox/features/assessment/assessment_page.dart';

void main() {
  final tasks = <ExamTask>[
    ExamTask(
      id: 1,
      name: '期中测评',
      state: 3,
      raw: const <String, dynamic>{
        'subjectName': '数学',
        'creationTime': '2026-11-20 10:00',
      },
    ),
    ExamTask(
      id: 2,
      name: '单元测评',
      state: 1,
      raw: const <String, dynamic>{
        'subjectName': '物理',
        'creationTime': '2026-11-21 09:00',
      },
    ),
  ];

  testWidgets('测评桌面端：左栏任务列表 → 右栏详情', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: AssessmentPage(
          tasksLoader: (page, listType) async =>
              (items: List<ExamTask>.of(tasks), total: tasks.length, fetched: tasks.length),
          detailBuilder: (task) => Center(child: Text('exam-${task.id}')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 初始：左栏任务卡片 + 右栏占位；tab 在左栏而不是 AppBar 底部。
    expect(find.text('从左侧选择一个测评'), findsOneWidget);
    expect(find.text('期中测评'), findsOneWidget);
    expect(find.text('单元测评'), findsOneWidget);
    expect(find.byType(TabBar), findsOneWidget);

    await tester.tap(find.text('期中测评'));
    await tester.pumpAndSettle();
    expect(find.text('exam-1'), findsOneWidget);
    expect(find.text('从左侧选择一个测评'), findsNothing);

    // 切换状态 tab 后清空选中，右栏回到占位。
    await tester.tap(find.text('待处理作业'));
    await tester.pumpAndSettle();
    expect(find.text('exam-1'), findsNothing);
    expect(find.text('从左侧选择一个测评'), findsOneWidget);
  });

  testWidgets('搜索：点按钮展开输入框，再点一下收起', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: AssessmentPage(
          tasksLoader: (page, listType) async =>
              (items: List<ExamTask>.of(tasks), total: tasks.length, fetched: tasks.length),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.byType(TabBar), findsOneWidget);

    await tester.tap(find.byTooltip('搜索'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    // Tab 不被搜索框挤掉
    expect(find.byType(TabBar), findsOneWidget);

    await tester.tap(find.byTooltip('收起搜索'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(TabBar), findsOneWidget);
  });
}
