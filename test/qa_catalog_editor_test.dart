import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';
import 'package:zhongyu_toolbox/features/qa/qa_catalog_editor.dart';

List<QuoraCatalog> _catalogs() => [
  QuoraCatalog(id: '89502', name: '其他同学', sort: 1),
  QuoraCatalog(id: '90059', name: '废话', sort: 2),
  QuoraCatalog(id: '0', name: '讨论中', sort: 0),
  QuoraCatalog(id: '-1', name: '已归档', sort: 0),
];

Future<void> _pumpEditor(
  WidgetTester tester, {
  QaCatalogCreate? onCreate,
  QaCatalogRename? onRename,
  QaCatalogDelete? onDelete,
  QaCatalogSortSave? onSort,
}) async {
  tester.view.physicalSize = const Size(420, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: QaCatalogEditor(
          catalogs: _catalogs(),
          onCreate: onCreate ?? (_) async => 1,
          onRename: onRename ?? (_, _) async {},
          onDelete: onDelete ?? (_) async {},
          onSort: onSort ?? (_) async {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('系统分类只读并排在最前，自定义分类可编辑删除', (tester) async {
    await _pumpEditor(tester);

    expect(find.text('编辑分类'), findsOneWidget);
    expect(find.text('系统分类'), findsNWidgets(2));
    // 只有两个自定义分类带编辑/删除按钮。
    expect(find.byIcon(Icons.edit_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
    // 每行左侧都有「三」图标，系统分类的置灰不可拖动。
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(4));

    final discussionY = tester.getTopLeft(find.text('讨论中')).dy;
    final otherY = tester.getTopLeft(find.text('其他同学')).dy;
    expect(discussionY, lessThan(otherY));

    // 编辑/删除按钮贴在行的右缘，名称居中且不与按钮重叠。
    final editX = tester.getTopLeft(find.byIcon(Icons.edit_outlined).first).dx;
    final nameRight = tester.getTopRight(find.text('其他同学')).dx;
    expect(editX, greaterThan(nameRight));
    expect(editX, greaterThan(300));
  });

  testWidgets('重命名自定义分类', (tester) async {
    int? renamedId;
    String? renamedName;
    await _pumpEditor(
      tester,
      onRename: (id, name) async {
        renamedId = id;
        renamedName = name;
      },
    );

    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), '同学群');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    expect(renamedId, 89502);
    expect(renamedName, '同学群');
    expect(find.text('同学群'), findsOneWidget);
    expect(find.text('其他同学'), findsNothing);
  });

  testWidgets('新建分类后追加到自定义分类末尾', (tester) async {
    String? createdName;
    await _pumpEditor(
      tester,
      onCreate: (name) async {
        createdName = name;
        return 147043;
      },
    );

    await tester.tap(find.widgetWithText(FilledButton, '新建分类'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '新分类');
    await tester.tap(find.widgetWithText(FilledButton, '新建'));
    await tester.pumpAndSettle();

    expect(createdName, '新分类');
    expect(find.text('新分类'), findsOneWidget);
    final createdY = tester.getTopLeft(find.text('新分类')).dy;
    expect(createdY, greaterThan(tester.getTopLeft(find.text('废话')).dy));
  });

  testWidgets('空名称不允许提交', (tester) async {
    var called = false;
    await _pumpEditor(
      tester,
      onCreate: (_) async {
        called = true;
        return 1;
      },
    );

    await tester.tap(find.widgetWithText(FilledButton, '新建分类'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '新建'));
    await tester.pumpAndSettle();

    expect(called, isFalse);
    expect(find.text('请输入分类名称'), findsOneWidget);
  });

  testWidgets('删除分类需要确认', (tester) async {
    int? deletedId;
    await _pumpEditor(tester, onDelete: (id) async => deletedId = id);

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    expect(find.text('删除分类'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '删除'));
    await tester.pumpAndSettle();

    expect(deletedId, 89502);
    expect(find.text('其他同学'), findsNothing);
  });

  testWidgets('拖左侧“三”图标可给自定义分类排序', (tester) async {
    List<QuoraCatalog>? saved;
    await _pumpEditor(tester, onSort: (catalogs) async => saved = catalogs);

    final handle = find.byKey(const ValueKey('qa-catalog-drag-89502'));
    expect(handle, findsOneWidget);

    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, 24));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.map((catalog) => catalog.name), ['废话', '其他同学']);
    expect(saved!.map((catalog) => catalog.sort), [1, 2]);
  });

  testWidgets('桌面宽度用弹窗，手机宽度用底部抽屉', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<void> openEditor(Size size) async {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () =>
                      showQaCatalogEditor(context, catalogs: _catalogs()),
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

    await openEditor(const Size(1200, 800));
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(QaCatalogEditor), findsOneWidget);
    Navigator.of(tester.element(find.byType(QaCatalogEditor))).pop();
    await tester.pumpAndSettle();

    await openEditor(const Size(420, 800));
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(QaCatalogEditor), findsOneWidget);
  });
}
