import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/mistake_v2.dart';
import 'package:zhongyu_toolbox/features/assessment/mistake_v2_page.dart';

MistakeItemV2 _item(String id, String source) => MistakeItemV2(
  id: id,
  topicName: '数学',
  source: source,
  title: null,
  examName: null,
  number: '1',
  stemShoot: '',
  creationTime: '2026-11-20 10:00:00',
  raw: const <String, dynamic>{},
);

void main() {
  testWidgets('错题集详情移动端：长按弹底部抽屉并移除', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final items = <MistakeItemV2>[
      _item('101', '期中测试第 1 题'),
      _item('102', '期中测试第 2 题'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: MistakeCollectionItemsPage(
          collection: const {'id': 1, 'name': '期中错题'},
          itemsLoader: (collectionId) async =>
              (items: List<MistakeItemV2>.of(items), total: items.length),
          removeItemHandler: (collectionId, item) async {
            items.removeWhere((e) => e.id == item.id);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('期中测试第 1 题'), findsOneWidget);
    expect(find.text('期中测试第 2 题'), findsOneWidget);
    // 删除按钮不再出现在列表里。
    expect(find.byIcon(Icons.remove_circle_outline), findsNothing);

    await tester.longPress(find.text('期中测试第 1 题'));
    await tester.pumpAndSettle();
    expect(find.text('查看详情'), findsOneWidget);
    expect(find.text('移出错题集'), findsOneWidget);

    await tester.tap(find.text('移出错题集'));
    await tester.pumpAndSettle();
    expect(find.text('移除'), findsOneWidget);
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();

    expect(find.text('期中测试第 1 题'), findsNothing);
    expect(find.text('期中测试第 2 题'), findsOneWidget);
  });
}
