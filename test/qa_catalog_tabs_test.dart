import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';
import 'package:zhongyu_toolbox/features/qa/qa_catalog_tabs.dart';

List<QuoraCatalog> _catalogs() => [
  for (var i = 1; i <= 20; i++) QuoraCatalog(id: '$i', name: '领域 $i'),
];

ScrollableState _scrollable(WidgetTester tester) {
  final finder = find
      .descendant(
        of: find.byType(QaCatalogTabs),
        matching: find.byType(Scrollable),
      )
      .first;
  return tester.state<ScrollableState>(finder);
}

void main() {
  testWidgets('使用官方 TabBar，分类可点击切换且没有全部 tab', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => QaCatalogTabs(
              catalogs: _catalogs(),
              selectedId: selected,
              onSelected: (id) => setState(() => selected = id),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(TabBar), findsOneWidget);
    expect(find.text('全部'), findsNothing);
    expect(find.text('领域 1'), findsOneWidget);

    await tester.tap(find.text('领域 1'));
    await tester.pumpAndSettle();
    expect(selected, 1);

    await tester.tap(find.byIcon(Icons.star_border));
    await tester.pumpAndSettle();
    expect(selected, QaCatalogTabs.collectId);
  });

  testWidgets('分类 tab 显示 primary 未读角标', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QaCatalogTabs(
            catalogs: [
              QuoraCatalog(
                id: '1',
                name: '生物',
                hasNewPrimaryMsgs: true,
                newPrimaryMsgCount: 5,
              ),
              QuoraCatalog(id: '2', name: '物理'),
            ],
            selectedId: 1,
            onSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('5'), findsOneWidget);
    expect(find.byType(Badge), findsWidgets);
  });

  testWidgets('Shift + 滚轮横向滚动分类 tab', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QaCatalogTabs(
            catalogs: _catalogs(),
            selectedId: 0,
            onSelected: (_) {},
          ),
        ),
      ),
    );

    final position = _scrollable(tester).position;
    expect(position.pixels, 0);

    final center = tester.getCenter(find.byType(QaCatalogTabs));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendEventToBinding(
      PointerScrollEvent(position: center, scrollDelta: const Offset(0, 120)),
    );
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();

    expect(position.pixels, greaterThan(0));
  });

  testWidgets('鼠标拖动横向滚动分类 tab', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QaCatalogTabs(
            catalogs: _catalogs(),
            selectedId: 0,
            onSelected: (_) {},
          ),
        ),
      ),
    );

    final position = _scrollable(tester).position;

    await tester.drag(
      find.byType(QaCatalogTabs),
      const Offset(-160, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    expect(position.pixels, greaterThan(0));
  });

  testWidgets('桌面端右击分类栏触发编辑分类', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QaCatalogTabs(
            catalogs: _catalogs(),
            selectedId: 0,
            onSelected: (_) {},
            onEditCatalogs: () => opened++,
          ),
        ),
      ),
    );

    await tester.tap(
      find.byType(QaCatalogTabs),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    expect(opened, 1);
  });

  testWidgets('移动端长按分类栏触发编辑分类', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QaCatalogTabs(
            catalogs: _catalogs(),
            selectedId: 0,
            onSelected: (_) {},
            onEditCatalogs: () => opened++,
          ),
        ),
      ),
    );

    await tester.longPress(find.byType(QaCatalogTabs));
    await tester.pumpAndSettle();

    expect(opened, 1);
  });
}
