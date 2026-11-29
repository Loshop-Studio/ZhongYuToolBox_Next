import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/resources/pdf_import_page.dart';

const String _pixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8'
    '/x8AAusB9Y9Z1WQAAAAASUVORK5CYII=';

class _FakeFilePicker extends FilePicker {
  _FakeFilePicker(this.result);

  FilePickerResult? result;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => result;
}

PlatformFile _pdf(String name) => PlatformFile(
  name: name,
  size: 4,
  bytes: Uint8List.fromList(const [0x25, 0x50, 0x44, 0x46]),
);

PlatformFile _png(String name) => PlatformFile(
  name: name,
  size: base64Decode(_pixelPng).length,
  bytes: base64Decode(_pixelPng),
);

void main() {
  testWidgets('导入页默认展示多文件入口与目标文件夹', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PdfImportPage(parentId: '42', parentName: '测试文件夹'),
      ),
    );

    expect(find.text('导入 PDF/图片到云笔记'), findsOneWidget);
    expect(find.text('测试文件夹'), findsOneWidget);
    expect(find.text('支持一次选择多个 PDF 和图片'), findsOneWidget);
    expect(find.text('选择 PDF / 图片'), findsOneWidget);
    expect(find.text('开始导入'), findsOneWidget);
  });

  testWidgets('一次选择多个 PDF 和图片后按顺序列出', (tester) async {
    final picker = _FakeFilePicker(
      FilePickerResult([_pdf('讲义.pdf'), _png('照片.png')]),
    );
    FilePicker.platform = picker;

    await tester.pumpWidget(const MaterialApp(home: PdfImportPage()));
    await tester.tap(find.text('选择 PDF / 图片'));
    await tester.pumpAndSettle();

    expect(find.text('讲义.pdf'), findsOneWidget);
    expect(find.text('照片.png'), findsOneWidget);
    expect(find.textContaining('已选择 2 个文件'), findsOneWidget);
    expect(find.textContaining('PDF · 按页展开'), findsOneWidget);
    expect(find.textContaining('图片 · 1 页'), findsOneWidget);
    // 笔记名默认取第一个文件的主文件名。
    final nameField = tester.widget<TextField>(find.byType(TextField));
    expect(nameField.controller?.text, '讲义');

    // 再选同一批文件时提示重复，而不是静默忽略。
    await tester.tap(find.text('继续添加文件'));
    await tester.pumpAndSettle();
    expect(find.text('所选文件已经在列表里了'), findsOneWidget);

    // 移除第二项后列表与计数同步更新。
    await tester.tap(find.byTooltip('移除').last);
    await tester.pumpAndSettle();
    expect(find.text('照片.png'), findsNothing);
    expect(find.textContaining('已选择 1 个文件'), findsOneWidget);
  });

  testWidgets('未选择文件时点击导入只提示、不发请求', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PdfImportPage()));
    await tester.ensureVisible(find.text('开始导入'));
    await tester.tap(find.text('开始导入'));
    await tester.pump();

    expect(find.text('请先选择 PDF 或图片'), findsOneWidget);
  });
}
