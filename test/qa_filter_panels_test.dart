import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';
import 'package:zhongyu_toolbox/features/qa/qa_filter_panels.dart';
import 'package:zhongyu_toolbox/features/qa/qa_filter_state.dart';

const List<QuoraTopic> _topics = [
  QuoraTopic(id: 4, name: '语文'),
  QuoraTopic(id: 5, name: '数学'),
  QuoraTopic(id: 8, name: '化学'),
];

ThemeData _theme() => ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue);

/// 把测试窗口设成桌面宽度，让筛选面板走居中弹窗分支。
void _useDesktop(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// 打开合并后的筛选面板，返回一个可读取最终结果的取值器。
Future<QaFilterState? Function()> _openPanel(
  WidgetTester tester, {
  QaFilterState filter = const QaFilterState(),
  bool collectMode = false,
  List<QuoraTopic> topics = _topics,
}) async {
  QaFilterState? applied;
  await tester.pumpWidget(
    MaterialApp(
      theme: _theme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                applied = await showQaFilterPanel(
                  context,
                  filter: filter,
                  topics: topics,
                  collectMode: collectMode,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return () => applied;
}

void main() {
  group('筛选模型', () {
    test('多选点击逻辑与官方一致', () {
      expect(QaFilterState.toggleMulti(const {0}, 1), <int>{1});
      expect(QaFilterState.toggleMulti(const {1}, 2), <int>{1, 2});
      expect(QaFilterState.toggleMulti(const {1, 2}, 1), <int>{2});
      expect(QaFilterState.toggleMulti(const {2}, 2), <int>{0});
      expect(QaFilterState.toggleMulti(const {1, 2}, 0), <int>{0});
    });

    test('角标：筛选五项 + 科目 + 排序', () {
      const base = QaFilterState();
      expect(base.activeCount, 0);
      expect(base.badgeCount, 0);

      expect(
        base
            .copyWith(myKeys: const {1}, teacherKeys: const {5}, questionState: 2)
            .activeCount,
        3,
      );
      expect(
        base
            .copyWith(
              joined: const QaTimeFilter(QaTimeKind.thisWeek),
              updated: const QaTimeFilter(QaTimeKind.thisMonth),
            )
            .activeCount,
        2,
      );
      // activeCount 不含科目与排序，badgeCount 算上。
      expect(base.copyWith(subjectId: 4, sortKey: 2).activeCount, 0);
      expect(base.copyWith(subjectId: 4, sortKey: 2).badgeCount, 2);
    });

    test('重置：条件重置只清五项，resetAll 清全部', () {
      const filter = QaFilterState(
        subjectId: 4,
        subjectName: '语文',
        myKeys: {1},
        teacherKeys: {6},
        questionState: 1,
        joined: QaTimeFilter(QaTimeKind.thisWeek),
        updated: QaTimeFilter(QaTimeKind.thisMonth),
        sortKey: 2,
      );
      final conditions = filter.resetConditions();
      expect(conditions.subjectId, 4);
      expect(conditions.sortKey, 2);
      expect(conditions.myKeys, <int>{0});

      final all = filter.resetAll();
      expect(all.subjectId, 0);
      expect(all.sortKey, 0);
      expect(all.myKeys, <int>{0});
      expect(all.joined.isUnlimited, isTrue);
      expect(all.badgeCount, 0);
    });

    test('本周从周一 00:00:00 起、本月从 1 号起，自定义带秒', () {
      final now = DateTime(2026, 12, 6, 15, 30); // 2026-12-06 是周日
      expect(
        const QaTimeFilter(QaTimeKind.thisWeek).apiRange(now: now),
        (start: '2026-11-30 00:00:00', end: ''),
      );
      expect(
        const QaTimeFilter(QaTimeKind.thisMonth).apiRange(now: now),
        (start: '2026-12-01 00:00:00', end: ''),
      );

      final custom = QaTimeFilter(
        QaTimeKind.custom,
        start: DateTime(2026, 12, 1, 8, 5, 9),
        end: DateTime(2026, 12, 3, 20, 0),
      );
      expect(custom.apiRange(), (
        start: '2026-12-01 08:05:09',
        end: '2026-12-03 20:00:00',
      ));
      expect(custom.label, '2026-12-01 08:05~2026-12-03 20:00');
    });

    test('自定义时间只选一端时的标签', () {
      expect(
        QaTimeFilter(QaTimeKind.custom, start: DateTime(2026, 5, 1, 9, 0)).label,
        '2026-05-01 09:00以后',
      );
      expect(
        QaTimeFilter(QaTimeKind.custom, end: DateTime(2026, 5, 1, 9, 0)).label,
        '2026-05-01 09:00以前',
      );
      // 两端都空 → 退回「不限」。
      expect(const QaTimeFilter(QaTimeKind.custom).normalized().isUnlimited, isTrue);
    });

    test('请求键值：不限时只传 0', () {
      const filter = QaFilterState(myKeys: {0, 2}, teacherKeys: {5});
      expect(filter.myRequestKeys, <int>[0]);
      expect(filter.teacherRequestKeys, <int>[5]);
    });
  });

  group('合并筛选面板', () {
    testWidgets('五个分组 + 科目 + 排序都在同一个面板里', (tester) async {
      _useDesktop(tester);
      await _openPanel(tester);

      expect(find.text('筛选'), findsOneWidget);
      for (final label in [
        '科目',
        '我的',
        '教师',
        '加入时间',
        '更新时间',
        '问答状态',
        '排序',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('全部科目'), findsOneWidget);
      for (final topic in _topics) {
        expect(find.text(topic.name), findsOneWidget);
      }
      // 排序三档也在面板内。
      for (final label in ['按更新时间排序', '按加入时间排序', '按评论数排序']) {
        expect(find.text(label), findsOneWidget);
      }
    });

    testWidgets('选科目 + 多选题 + 排序，确定后一次返回', (tester) async {
      _useDesktop(tester);
      final applied = await _openPanel(tester);

      await tester.tap(find.text('数学'));
      await tester.pump();
      await tester.tap(find.text('我问的'));
      await tester.pump();
      await tester.tap(find.text('进行中'));
      await tester.pump();
      await tester.tap(find.text('按评论数排序'));
      await tester.pump();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();

      expect(applied()?.subjectId, 5);
      expect(applied()?.subjectName, '数学');
      expect(applied()?.myKeys, <int>{1});
      expect(applied()?.questionState, 1);
      expect(applied()?.sortKey, 2);
      // 未改动的分组保持不限。
      expect(applied()?.teacherKeys, <int>{0});
      expect(applied()?.joined.isUnlimited, isTrue);
    });

    testWidgets('重置清空全部（含科目与排序）', (tester) async {
      _useDesktop(tester);
      final applied = await _openPanel(
        tester,
        filter: const QaFilterState(
          subjectId: 4,
          subjectName: '语文',
          myKeys: {2},
          sortKey: 2,
        ),
      );

      await tester.tap(find.text('重置'));
      await tester.pump();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();

      expect(applied()?.subjectId, 0);
      expect(applied()?.sortKey, 0);
      expect(applied()?.myKeys, <int>{0});
    });

    testWidgets('取消不返回结果', (tester) async {
      _useDesktop(tester);
      final applied = await _openPanel(tester);
      await tester.tap(find.text('数学'));
      await tester.pump();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(applied(), isNull);
    });

    testWidgets('收藏列表只有科目 + 收藏时间', (tester) async {
      _useDesktop(tester);
      await _openPanel(tester, collectMode: true);

      expect(find.text('科目'), findsOneWidget);
      expect(find.text('收藏时间'), findsOneWidget);
      expect(find.text('我的'), findsNothing);
      expect(find.text('排序'), findsNothing);
    });
  });

  testWidgets('窄屏用底部抽屉，内容不溢出', (tester) async {
    tester.view.physicalSize = const Size(420, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _openPanel(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('确定'), findsOneWidget);
    // 窄屏下七个分组要能滚动到底（排序在最后）。
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('排序'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
