import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';
import 'package:zhongyu_toolbox/features/qa/qa_catalog_picker.dart';

List<QuoraCatalog> _catalogs() => [
  QuoraCatalog(id: '89502', name: '其他同学', sort: 1),
  QuoraCatalog(id: '90059', name: '废话', sort: 2),
  QuoraCatalog(id: '0', name: '讨论中', sort: 0),
  QuoraCatalog(id: '-1', name: '已归档', sort: 0),
];

Future<void> _pumpHost(
  WidgetTester tester, {
  required List<QuoraCatalog> catalogs,
  required int count,
  int? excludeId,
  required void Function(QuoraCatalog?) onPicked,
  Size size = const Size(420, 760),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                final picked = await showQaCatalogPicker(
                  context,
                  catalogs: catalogs,
                  count: count,
                  excludeId: excludeId,
                );
                onPicked(picked);
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('移动分类列表排除当前分类并返回所选分类', (tester) async {
    QuoraCatalog? picked;
    await _pumpHost(
      tester,
      catalogs: _catalogs(),
      count: 2,
      excludeId: 89502,
      onPicked: (value) => picked = value,
    );

    expect(find.text('移动到分类'), findsOneWidget);
    expect(find.text('已选 2 个问题'), findsOneWidget);
    expect(find.text('其他同学'), findsNothing);
    expect(find.text('废话'), findsOneWidget);
    expect(find.text('讨论中'), findsOneWidget);
    expect(find.text('已归档'), findsOneWidget);
    // 系统分类带说明。
    expect(find.text('系统分类'), findsNWidgets(2));

    await tester.tap(find.text('废话'));
    await tester.pumpAndSettle();
    expect(picked?.numericId, 90059);
  });

  testWidgets('没有可移动的分类时给出提示', (tester) async {
    QuoraCatalog? picked;
    await _pumpHost(
      tester,
      catalogs: [QuoraCatalog(id: '1', name: '唯一分类', sort: 1)],
      count: 1,
      excludeId: 1,
      onPicked: (value) => picked = value,
    );

    expect(find.textContaining('没有可移动的分类'), findsOneWidget);
    expect(picked, isNull);
  });

  testWidgets('桌面宽度用弹窗', (tester) async {
    await _pumpHost(
      tester,
      catalogs: _catalogs(),
      count: 1,
      onPicked: (_) {},
      size: const Size(1200, 800),
    );

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(QaCatalogPicker), findsOneWidget);
  });
}
