import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/column.dart';
import 'package:zhongyu_toolbox/features/study/favorites_editor.dart';

List<ColumnCatalog> _favorites() => [
  ColumnCatalog(id: 0, name: '默认收藏夹', collectCount: 12),
  ColumnCatalog(id: 73139, name: 'SAP', collectCount: 13),
  ColumnCatalog(id: 35058, name: '添添的消息', collectCount: 13),
];

Future<void> _pumpEditor(
  WidgetTester tester, {
  FavoriteCatalogCreate? onCreate,
  FavoriteCatalogRename? onRename,
  FavoriteCatalogDelete? onDelete,
}) async {
  tester.view.physicalSize = const Size(420, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: FavoritesEditor(
          favorites: _favorites(),
          onCreate:
              onCreate ??
              (name) async =>
                  ColumnCatalog(id: 90001, name: name, collectCount: 0),
          onRename: onRename ?? (_, _) async {},
          onDelete: onDelete ?? (_) async {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('默认收藏夹只读，自定义收藏夹可改名删除', (tester) async {
    await _pumpEditor(tester);

    expect(find.text('编辑收藏夹'), findsOneWidget);
    expect(find.text('默认'), findsOneWidget);
    // 只有两个自定义收藏夹带编辑/删除按钮。
    expect(find.byIcon(Icons.edit_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
  });

  testWidgets('重命名自定义收藏夹', (tester) async {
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

    await tester.enterText(find.byType(TextField), 'SAP资料');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    expect(renamedId, 73139);
    expect(renamedName, 'SAP资料');
    expect(find.text('SAP资料'), findsOneWidget);
    expect(find.text('SAP'), findsNothing);
  });

  testWidgets('新建收藏夹追加到列表末尾', (tester) async {
    String? createdName;
    await _pumpEditor(
      tester,
      onCreate: (name) async {
        createdName = name;
        return ColumnCatalog(id: 90001, name: name, collectCount: 0);
      },
    );

    await tester.tap(find.widgetWithText(FilledButton, '新建收藏夹'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '新收藏夹');
    await tester.tap(find.widgetWithText(FilledButton, '新建'));
    await tester.pumpAndSettle();

    expect(createdName, '新收藏夹');
    expect(find.text('新收藏夹'), findsOneWidget);
    final createdY = tester.getTopLeft(find.text('新收藏夹')).dy;
    expect(createdY, greaterThan(tester.getTopLeft(find.text('SAP')).dy));
  });

  testWidgets('空名称不允许提交', (tester) async {
    var called = false;
    await _pumpEditor(
      tester,
      onCreate: (name) async {
        called = true;
        return ColumnCatalog(id: 90001, name: name, collectCount: 0);
      },
    );

    await tester.tap(find.widgetWithText(FilledButton, '新建收藏夹'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '新建'));
    await tester.pumpAndSettle();

    expect(called, isFalse);
    expect(find.text('请输入收藏夹名称'), findsOneWidget);
  });

  testWidgets('删除收藏夹需要确认', (tester) async {
    int? deletedId;
    await _pumpEditor(tester, onDelete: (id) async => deletedId = id);

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    expect(find.text('删除收藏夹'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '删除'));
    await tester.pumpAndSettle();

    expect(deletedId, 73139);
    expect(find.text('SAP'), findsNothing);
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
                      showFavoritesEditor(context, favorites: _favorites()),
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
    expect(find.byType(FavoritesEditor), findsOneWidget);
    Navigator.of(tester.element(find.byType(FavoritesEditor))).pop();
    await tester.pumpAndSettle();

    await openEditor(const Size(420, 800));
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(FavoritesEditor), findsOneWidget);
  });
}
