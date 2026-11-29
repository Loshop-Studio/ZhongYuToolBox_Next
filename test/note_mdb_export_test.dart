import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/note_editor/mdb/note_mdb.g.dart';
import 'package:zhongyu_toolbox/features/note_editor/mdb/note_mdb_exporter.dart';
import 'package:zhongyu_toolbox/features/note_editor/mdb/note_mdb_importer.dart';
import 'package:zhongyu_toolbox/features/note_editor/mdb/note_mdb_model.dart';
import 'package:zhongyu_toolbox/features/note_editor/note_editor_controller.dart';
import 'package:zhongyu_toolbox/features/note_editor/note_editor_models.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_local_document.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final nativeLibrary = File(
    'third_party/objectbox/lib/objectbox.dll',
  ).absolute;
  late Directory originalDirectory;
  late Directory nativeDirectory;

  setUpAll(() async {
    if (!await nativeLibrary.exists()) return;
    originalDirectory = Directory.current;
    nativeDirectory = await Directory.systemTemp.createTemp(
      'objectbox_native_',
    );
    final lib = Directory(
      '${nativeDirectory.path}${Platform.pathSeparator}lib',
    );
    await lib.create();
    await nativeLibrary.copy(
      '${lib.path}${Platform.pathSeparator}objectbox.dll',
    );
    Directory.current = nativeDirectory;
  });

  tearDownAll(() {
    Directory.current = originalDirectory;
  });

  test(
    'exports an editor document as mdb and reads it back',
    () async {
      final root = await Directory.systemTemp.createTemp('note_mdb_export_');
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
      });

      final controller = NoteEditorController();
      controller.beginStroke(const Offset(100, 100));
      controller.extendStroke(const Offset(300, 180));
      controller.extendStroke(const Offset(500, 120));
      controller.endStroke();
      controller.addText('你好，云笔记', const Offset(150, 300));
      controller.setInsertKind(InsertKind.rectangle);
      controller.beginShape(const Offset(200, 500));
      controller.updateShape(const Offset(600, 800), const Offset(200, 500));
      controller.endShape();
      final image = await _solidImage();
      final imageBytes = await _pngBytes(image);
      controller.addImage(imageBytes, image);
      controller.setTool(NoteTool.select);
      final shape = controller.activePage.elements
          .where((element) => element.kind == ElementKind.shape)
          .single;
      expect(controller.selectAt(shape.rect.center), isTrue);
      expect(controller.beginRotateAt(shape.rotationHandle()), isTrue);
      controller.rotateSelection(shape.rect.center + const Offset(100, 0));
      controller.endRotate();

      final result = await NoteMdbExporter.save(
        pages: controller.pages,
        fileId: 'a1b2c3d4e5f60718293a4b5c6d7e8f90',
        targetRoot: root,
      );
      expect(result.pageCount, 1);

      final noteDir = Directory(result.notePath);
      final document = await CloudNoteLocalDocument.open(result.notePath);
      expect(document.pages, hasLength(1));
      final page = document.pages.single;
      expect(
        File(
          '${noteDir.path}\\${page.versionId}\\page_mdb\\data.mdb',
        ).existsSync(),
        isTrue,
      );

      final content = await loadCloudNoteLocalPageContent(page);
      expect(content.canRenderVector, isTrue);
      final textGraph = content.snapshot!.graphSnapshot!.childGraph.firstWhere(
        (graph) => graph.graphEnum == 5,
      );
      expect(textGraph.paint!.colorArgb, 0xFF000000);
      expect(textGraph.paint!.textSize, 40);
      expect(textGraph.content, '你好，云笔记');
      expect(content.snapshot?.graphSnapshot?.childGraph, hasLength(4));
      expect(content.metadata?.width, 2200);
      expect(content.metadata?.height, 1389);
      expect(await page.screenshotFile.exists(), isTrue);

      // The same data, rendered through the native preview rasterizer.
      final pageImages = await loadCloudNotePageImages(
        snapshot: content.snapshot!,
        page: page,
        sourceResolver: content.sourceResolver,
      );
      final rasterized = await CloudNoteSnapshotRasterizer(
        snapshot: content.snapshot!,
        images: pageImages,
        sourceResolver: content.sourceResolver,
        metadata: content.metadata,
        background: const Color(0xFFF6F0E9),
      ).render(size: const Size(2200, 1389));
      expect(rasterized.width, 2200);
      expect(rasterized.height, 1389);
      expect(await _hasInk(rasterized), isTrue);
      rasterized.dispose();
      for (final image in pageImages.values) {
        image.dispose();
      }

      final imported = await NoteMdbImporter.load(result.notePath);
      expect(imported, hasLength(1));
      final importedElements = imported.single.elements;
      expect(importedElements, hasLength(4));
      final importedStroke = importedElements
          .where((element) => element.kind == ElementKind.stroke)
          .single;
      expect(importedStroke.points, hasLength(3));
      final importedText = importedElements
          .where((element) => element.kind == ElementKind.text)
          .single;
      expect(importedText.text, '你好，云笔记');
      final importedShape = importedElements
          .where((element) => element.kind == ElementKind.shape)
          .single;
      expect(importedShape.shape, ShapeKind.rectangle);
      expect(importedShape.rotation, closeTo(math.pi / 2, 0.05));
      final importedImage = importedElements
          .where((element) => element.kind == ElementKind.image)
          .single;
      expect(importedImage.imageBytes, isNotEmpty);
      expect(imported.single.background.color, const Color(0xFFF6F0E9));

      final store = openStore(
        directory: '${noteDir.path}\\${page.versionId}\\page_mdb',
      );
      try {
        expect(store.box<PageEntity>().count(), 1);
        expect(store.box<HeaderEntity>().count(), 1);
        expect(store.box<TouchRecordEntity>().count(), 1);
        expect(store.box<TouchEventEntity>().count(), 1);
        expect(store.box<TouchInfoEntity>().count(), 3);
        expect(store.box<TextInfoEntity>().count(), 1);
        expect(store.box<GeometryInfoEntity>().count(), 1);
        expect(store.box<GeometryPointFEntity>().count(), 4);
        expect(store.box<FileRecordEntity>().count(), 1);
        expect(store.box<FileInfoEntity>().count(), 1);

        final touchRecord = store.box<TouchRecordEntity>().getAll().single;
        expect(touchRecord.touchEventList, hasLength(1));
        expect(touchRecord.touchEventList[0].touchInfoList, hasLength(3));
        final textRecord = store.box<TextRecordEntity>().getAll().single;
        expect(textRecord.textInfoEntityList, hasLength(1));
        final geometryRecord = store
            .box<GeometryRecordEntity>()
            .getAll()
            .single;
        expect(geometryRecord.geometryInfoEntityList, hasLength(1));
        expect(
          geometryRecord.geometryInfoEntityList[0].pointList,
          hasLength(4),
        );
      } finally {
        store.close();
      }
    },
    skip: nativeLibrary.existsSync()
        ? false
        : 'ObjectBox native library test/native/objectbox.dll is missing',
  );
}

Future<bool> _hasInk(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final pixels = data!.buffer.asUint8List();
  for (var i = 0; i < pixels.length; i += 4) {
    if (pixels[i + 3] > 200 && pixels[i] < 100) return true;
  }
  return false;
}

Future<ui.Image> _solidImage() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, 8, 8),
    ui.Paint()..color = const ui.Color(0xFF3366CC),
  );
  return recorder.endRecording().toImage(8, 8);
}

Future<Uint8List> _pngBytes(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
