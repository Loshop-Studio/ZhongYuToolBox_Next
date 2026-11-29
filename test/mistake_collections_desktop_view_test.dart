import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/mistake_v2.dart';
import 'package:zhongyu_toolbox/features/assessment/mistake_collections_desktop_view.dart';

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
  testWidgets('错题集桌面端：选错题集 → 错题列表 → 详情', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final items = <MistakeItemV2>[
      _item('101', '期中测试第 1 题'),
      _item('102', '期中测试第 2 题'),
    ];
    final collections = <Map<String, dynamic>>[
      {'id': 1, 'name': '期中错题', 'itemCount': 2},
      {'id': 2, 'name': '函数专项', 'itemCount': 0},
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MistakeCollectionsDesktopView(
            collectionsLoader: () async => collections,
            itemsLoader: (collectionId) async =>
                (items: List<MistakeItemV2>.of(items), total: items.length),
            detailBuilder: (item) => Center(child: Text('detail-${item.id}')),
            removeItem: (collectionId, item) async {
              items.removeWhere((e) => e.id == item.id);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 初始占位 + 错题集列表。
    expect(find.text('从左侧选择一个错题集'), findsOneWidget);
    expect(find.text('期中错题'), findsOneWidget);
    expect(find.text('函数专项'), findsOneWidget);

    // 选错题集后，右栏显示错题列表。
    await tester.tap(find.text('期中错题'));
    await tester.pumpAndSettle();
    expect(find.text('共 2 道'), findsOneWidget);
    expect(find.text('期中测试第 1 题'), findsOneWidget);
    expect(find.text('期中测试第 2 题'), findsOneWidget);
    // 列表里不再有删除按钮。
    expect(find.byIcon(Icons.remove_circle_outline), findsNothing);

    // 选中错题后整组左移，右栏出详情。
    await tester.tap(find.text('期中测试第 1 题'));
    await tester.pumpAndSettle();
    expect(find.text('detail-101'), findsOneWidget);
    expect(find.byTooltip('返回错题列表'), findsOneWidget);

    // 右键第二道错题，在指针处弹菜单并移除。
    await tester.tap(find.text('期中测试第 2 题'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('移出错题集'), findsOneWidget);
    await tester.tap(find.text('移出错题集'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();

    expect(find.text('期中测试第 2 题'), findsNothing);
    expect(find.text('共 1 道'), findsOneWidget);

    await tester.tap(find.byTooltip('返回错题列表'));
    await tester.pumpAndSettle();
    expect(find.text('detail-101'), findsNothing);
  });
}
