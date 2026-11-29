import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/note_editor/note_editor_controller.dart';
import 'package:zhongyu_toolbox/features/note_editor/note_editor_models.dart';
import 'package:zhongyu_toolbox/features/note_editor/note_editor_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NoteEditorController', () {
    late NoteEditorController controller;

    setUp(() {
      controller = NoteEditorController();
    });

    tearDown(() {
      controller.dispose();
    });

    test('draws strokes and supports undo/redo', () {
      controller.beginStroke(const Offset(10, 10));
      controller.extendStroke(const Offset(40, 30));
      controller.endStroke();
      expect(controller.activePage.elements, hasLength(1));
      expect(controller.canUndo, isTrue);

      controller.undo();
      expect(controller.activePage.elements, isEmpty);
      expect(controller.canRedo, isTrue);

      controller.redo();
      expect(controller.activePage.elements, hasLength(1));
    });

    test('inserts text and deletes selected elements', () {
      controller.addText('hello', const Offset(100, 100));
      expect(controller.activePage.elements, hasLength(1));
      final element = controller.activePage.elements.single;
      expect(element.kind, ElementKind.text);
      expect(controller.selectAt(const Offset(110, 110)), isTrue);
      controller.deleteSelected();
      expect(controller.activePage.elements, isEmpty);
    });

    test('erases strokes under the eraser', () {
      controller.beginStroke(const Offset(20, 20));
      controller.extendStroke(const Offset(120, 20));
      controller.endStroke();
      controller.beginErase(const Offset(70, 20));
      controller.endErase();
      expect(controller.activePage.elements, isEmpty);
    });

    test('adds, copies and deletes pages', () {
      controller.beginStroke(const Offset(10, 10));
      controller.extendStroke(const Offset(80, 80));
      controller.endStroke();
      controller.addPage();
      expect(controller.pages, hasLength(2));
      expect(controller.activePageIndex, 1);
      controller.copyActivePage();
      expect(controller.pages, hasLength(3));
      controller.deleteActivePage();
      expect(controller.pages, hasLength(2));
      controller.undo();
      expect(controller.pages, hasLength(3));
    });

    test('changes the page background', () {
      controller.setBackground(BackgroundStyle.line);
      expect(controller.activePage.background, BackgroundStyle.line);
      controller.undo();
      expect(controller.activePage.background, BackgroundStyle.interweave);
    });

    test('rotates a selected shape from the rotation handle', () {
      controller.setInsertKind(InsertKind.rectangle);
      controller.beginShape(const Offset(200, 300));
      controller.updateShape(const Offset(600, 700), const Offset(200, 300));
      controller.endShape();
      final shape = controller.activePage.elements.single;
      controller.setTool(NoteTool.select);
      expect(controller.selectAt(shape.rect.center), isTrue);
      expect(controller.beginRotateAt(shape.rotationHandle()), isTrue);
      controller.rotateSelection(shape.rect.center + const Offset(100, 0));
      controller.endRotate();
      expect(shape.rotation, closeTo(math.pi / 2, 0.01));
    });

    test('resizes a selected shape from its corner handle', () {
      controller.setInsertKind(InsertKind.rectangle);
      controller.beginShape(const Offset(200, 300));
      controller.updateShape(const Offset(600, 700), const Offset(200, 300));
      controller.endShape();
      final shape = controller.activePage.elements.single;
      controller.setTool(NoteTool.select);
      expect(controller.selectAt(shape.rect.center), isTrue);
      final before = shape.rect;
      expect(controller.beginResizeAt(before.bottomRight), isTrue);
      controller.resizeSelection(before.bottomRight + const Offset(100, 50));
      controller.endResize();
      expect(shape.rect.width, greaterThan(before.width));
      expect(shape.rect.height, greaterThan(before.height));
    });
  });

  testWidgets('editor renders and a pen drag adds an element', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: NoteEditorPage()));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.byIcon(Icons.undo), findsOneWidget);
    expect(find.byIcon(Icons.save_outlined), findsOneWidget);
    expect(find.byIcon(Icons.redo), findsOneWidget);

    final canvas = find.byType(NoteEditorPage);
    expect(canvas, findsOneWidget);

    final center = tester.getCenter(find.byType(NoteEditorPage));
    await tester.dragFrom(center, const Offset(90, 40));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byIcon(Icons.photo_library_outlined).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1 个元素'), findsOneWidget);
  });
}
