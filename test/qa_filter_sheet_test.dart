import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';
import 'package:zhongyu_toolbox/features/qa/qa_filter_sheet.dart';

const List<QuoraTopic> _topics = [
  QuoraTopic(id: 4, name: '语文'),
  QuoraTopic(id: 5, name: '数学'),
  QuoraTopic(id: 8, name: '化学'),
];

QaFilterSheet _sheet({ValueChanged<QaFilterValues>? onApply}) {
  return QaFilterSheet(
    topics: _topics,
    initialTopicId: 0,
    initialWatchMode: 0,
    initialUpdateRange: null,
    initialJoinRange: null,
    onApply: onApply ?? (_) {},
    onCancel: () {},
  );
}

void main() {
  testWidgets('筛选草稿只有应用时才提交，重置清空条件', (tester) async {
    QaFilterValues? applied;
    var cancelled = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 640,
            child: QaFilterSheet(
              topics: _topics,
              initialTopicId: 0,
              initialWatchMode: 1,
              initialUpdateRange: null,
              initialJoinRange: null,
              onApply: (values) => applied = values,
              onCancel: () => cancelled = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('筛选'), findsOneWidget);
    expect(find.text('全部学科'), findsWidgets);

    // 学科来自接口：测试里用注入的 QuoraTopic 列表。
    await tester.tap(find.text('全部学科'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('语文').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('已回复'));
    await tester.pump();
    await tester.tap(find.text('应用'));
    await tester.pump();
    expect(applied?.topicId, 4);
    expect(applied?.watchMode, 2);

    applied = null;
    await tester.tap(find.text('重置'));
    await tester.pump();
    await tester.tap(find.text('应用'));
    await tester.pump();
    expect(applied?.topicId, 0);
    expect(applied?.watchMode, 0);

    await tester.tap(find.byIcon(Icons.close));
    expect(cancelled, isTrue);
  });

  testWidgets('筛选弹窗高度受约束，不溢出', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 440,
                      maxHeight: 600,
                    ),
                    child: _sheet(),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('筛选'), findsOneWidget);
    expect(find.text('应用'), findsOneWidget);
  });

  testWidgets('筛选底部抽屉内容完整显示', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                showDragHandle: true,
                builder: (sheetContext) => ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.86,
                  ),
                  child: _sheet(),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('筛选'), findsOneWidget);
    expect(find.text('应用'), findsOneWidget);
  });
}
