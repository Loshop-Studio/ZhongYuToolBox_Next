import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/exam_filter.dart';
import 'package:zhongyu_toolbox/features/assessment/exam_filter_sheet.dart';

void main() {
  group('ExamFilter', () {
    test('只带生效字段，全部时为空对象', () {
      expect(const ExamFilter().toQuery(), isEmpty);
      expect(const ExamFilter().isActive, isFalse);
      expect(const ExamFilter().activeCount, 0);

      final filter = ExamFilter(
        topicIds: const {4, 5},
        gradeId: 11,
        examTaskType: ExamFilter.typeOnline,
        submitAllow: ExamFilter.overdue,
        startTime: '2026-12-01 00:00:00',
        endTime: '2026-12-07 23:59:59',
        keyword: '  周末  ',
      );
      expect(filter.toQuery(), {
        'topicIds': [4, 5],
        'gradeId': 11,
        'examTaskType': 3,
        'submitAllow': 0,
        'startTime': '2026-12-01 00:00:00',
        'endTime': '2026-12-07 23:59:59',
        'keyword': '周末',
      });
      expect(filter.activeCount, 6);
    });

    test('本周 / 本月预设区间', () {
      // 2026-12-06 是周日
      final sunday = DateTime(2026, 12, 6);
      final week = ExamFilter.presetRange(1, sunday)!;
      expect(week.start, '2026-11-30 00:00:00');
      expect(week.end, '2026-12-06 23:59:59');

      final month = ExamFilter.presetRange(2, sunday)!;
      expect(month.start, '2026-12-01 00:00:00');
      expect(month.end, '2026-12-31 23:59:59');

      expect(ExamFilter.presetRange(0, sunday), isNull);
    });
  });

  testWidgets('筛选面板：选类型 / 科目后确定，返回对应条件', (tester) async {
    ExamFilter? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showExamFilterSheet(
                  context,
                  current: const ExamFilter(),
                  topics: const [(id: 4, name: '语文'), (id: 8, name: '化学')],
                  grades: const [(id: 10, name: '高一'), (id: 11, name: '高二')],
                );
              },
              child: const Text('打开筛选'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开筛选'));
    await tester.pumpAndSettle();

    expect(find.text('筛选'), findsOneWidget);
    expect(find.text('语文'), findsOneWidget);
    expect(find.text('化学'), findsOneWidget);

    await tester.tap(find.text('免交'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('化学'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('高二'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.examTaskType, ExamFilter.typeExempt);
    expect(result!.topicIds, {8});
    expect(result!.gradeId, 11);
  });

  testWidgets('桌面端用居中弹窗（Dialog）而不是底部面板', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showExamFilterSheet(
                context,
                current: const ExamFilter(),
                topics: const [(id: 4, name: '语文')],
                grades: const [(id: 10, name: '高一')],
              ),
              child: const Text('打开筛选'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开筛选'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('筛选'), findsOneWidget);
    expect(find.text('高一'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });
}
