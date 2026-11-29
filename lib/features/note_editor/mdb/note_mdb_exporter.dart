import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pointycastle/export.dart' as pc;

import '../../../core/storage/app_file_store.dart';
import '../../../core/storage/session_manager.dart';
import '../note_editor_models.dart';
import '../note_editor_painter.dart';
import 'note_mdb.g.dart';
import 'note_mdb_model.dart';
import 'note_snapshot_writer.dart';

class NoteMdbSaveResult {
  const NoteMdbSaveResult({
    required this.notePath,
    required this.fileId,
    required this.pageCount,
  });

  final String notePath;
  final String fileId;
  final int pageCount;
}

/// Writes an editor document into the native cloud-note directory as an
/// ObjectBox database (`page_mdb/data.mdb`) plus the page snapshot and
/// screenshot. No HTTP/OSS sync is involved.
class NoteMdbExporter {
  NoteMdbExporter._();

  static const double _sentinel = 3.4028234663852886e38;

  static Future<NoteMdbSaveResult> save({
    required List<EditorPage> pages,
    String? fileId,
    Directory? targetRoot,
  }) async {
    if (pages.isEmpty) throw ArgumentError('没有可保存的页面');
    final noteRoot = targetRoot ?? await _defaultNoteRoot();
    final id = fileId ?? _randomHex(32);
    final noteDir = Directory(_join(noteRoot.path, id));
    if (await noteDir.exists()) {
      await noteDir.delete(recursive: true);
    }
    await noteDir.create(recursive: true);

    final baseVersion = DateTime.now().millisecondsSinceEpoch;
    final indexPages = <Map<String, Object>>[];
    for (var index = 0; index < pages.length; index++) {
      final versionId = '${baseVersion + index}';
      final pageId = _uuid();
      final versionDir = Directory(_join(noteDir.path, versionId));
      final pageDir = Directory(_join(versionDir.path, pageId));
      await pageDir.create(recursive: true);
      await _writePage(
        page: pages[index],
        pageDir: pageDir,
        versionDir: versionDir,
        versionId: versionId,
        pageId: pageId,
        noteId: id,
      );
      indexPages.add(<String, Object>{
        'versionId': versionId,
        'pageIndex': index,
      });
    }

    await File(
      _join(noteDir.path, '.cloud_note_resource_index.json'),
    ).writeAsString(
      jsonEncode(<String, Object>{'fileId': id, 'pages': indexPages}),
    );
    return NoteMdbSaveResult(
      notePath: noteDir.path,
      fileId: id,
      pageCount: pages.length,
    );
  }

  static Future<Directory> _defaultNoteRoot() async {
    final base = await AppFileStore.instance.directory();
    final userNoteRoot = Directory(
      _join(
        base.path,
        'note/filesystem/storage/emulated/0/Android/data/'
        'com.friday.cloudsnote/userNote',
      ),
    );
    var userId = SessionManager.instance.session.userId;
    if (userId.isEmpty && await userNoteRoot.exists()) {
      await for (final entry in userNoteRoot.list()) {
        if (entry is Directory) {
          userId = entry.path.split(Platform.pathSeparator).last;
          break;
        }
      }
    }
    return Directory(
      _join(userNoteRoot.path, '${userId.isEmpty ? 'local' : userId}/note'),
    );
  }

  static Future<void> _writePage({
    required EditorPage page,
    required Directory pageDir,
    required Directory versionDir,
    required String versionId,
    required String pageId,
    required String noteId,
  }) async {
    final imageByName = <String, ui.Image>{};
    final strokes = <_StrokeData>[];
    final texts = <_TextData>[];
    final geometries = <_GeometryData>[];
    final images = <_ImageData>[];

    for (final element in page.elements) {
      switch (element.kind) {
        case ElementKind.stroke:
          if (element.points.isEmpty) continue;
          strokes.add(
            _StrokeData(
              points: element.points,
              paint: _paintForStroke(element),
              graphEnum: element.straight ? 4 : 3,
              id: _uuid(),
            ),
          );
        case ElementKind.text:
          if (element.text == null || element.text!.isEmpty) continue;
          texts.add(
            _TextData(
              rect: element.rect,
              content: element.text!,
              fontSize: element.fontSize,
              color: element.color,
              rotation: element.rotation,
              id: _uuid(),
            ),
          );
        case ElementKind.shape:
          geometries.add(
            _GeometryData(
              shape: element.shape ?? ShapeKind.rectangle,
              rect: element.rect,
              width: element.width,
              color: element.color,
              rotation: element.rotation,
              id: _uuid(),
            ),
          );
        case ElementKind.image:
          final bytes = element.imageBytes;
          final image = element.image;
          if (bytes == null || image == null) continue;
          final imageName = '${_uuid()}.${_imageExtension(bytes)}';
          imageByName[imageName] = image;
          images.add(
            _ImageData(
              rect: element.rect,
              bytes: bytes,
              width: image.width,
              height: image.height,
              name: imageName,
              rotation: element.rotation,
              id: _uuid(),
            ),
          );
      }
    }

    final touchFile = strokes.isEmpty ? null : '${_uuid()}_touch.bin';
    final textFile = texts.isEmpty ? null : '${_uuid()}_text.bin';
    final geometryFile = geometries.isEmpty ? null : '${_uuid()}_geometry.bin';
    final fileFile = images.isEmpty ? null : '${_uuid()}_file.bin';

    final children = <MdbSnapshotGraph>[];
    for (var index = 0; index < strokes.length; index++) {
      final stroke = strokes[index];
      children.add(
        MdbSnapshotGraph(
          id: stroke.id,
          graphEnum: stroke.graphEnum,
          rect: _boundsOfPoints(stroke.points, stroke.paint.width),
          paint: stroke.paint,
          sourceFileName: touchFile,
          sourceId: index,
          points: <({double x, double y})>[
            for (final point in stroke.points) (x: point.dx, y: point.dy),
          ],
        ),
      );
    }
    for (var index = 0; index < texts.length; index++) {
      final text = texts[index];
      children.add(
        MdbSnapshotGraph(
          id: text.id,
          graphEnum: 5,
          rect: _rectOf(text.rect),
          paint: MdbSnapshotPaint(
            width: text.fontSize,
            color: text.color.toARGB32(),
            style: 0,
            textSize: text.fontSize,
          ),
          content: text.content,
          sourceFileName: textFile,
          sourceId: index,
          matrix: _matrixFor(text.rotation, text.rect.center),
        ),
      );
    }
    for (var index = 0; index < geometries.length; index++) {
      final geometry = geometries[index];
      children.add(
        MdbSnapshotGraph(
          id: geometry.id,
          graphEnum: 6,
          rect: _rectOf(geometry.rect),
          paint: MdbSnapshotPaint(
            width: geometry.width,
            color: geometry.color.toARGB32(),
            style: 1,
          ),
          sourceFileName: geometryFile,
          sourceId: index,
          matrix: _matrixFor(geometry.rotation, geometry.rect.center),
          points: <({double x, double y})>[
            for (final point in _geometryPoints(geometry))
              (x: point.dx, y: point.dy),
          ],
        ),
      );
    }
    for (var index = 0; index < images.length; index++) {
      final image = images[index];
      children.add(
        MdbSnapshotGraph(
          id: image.id,
          graphEnum: 2,
          rect: _rectOf(image.rect),
          filePath: image.name,
          sourceFileName: fileFile,
          sourceId: index,
          matrix: _matrixFor(image.rotation, image.rect.center),
        ),
      );
    }

    final root = MdbSnapshotGraph(
      id: _uuid(),
      graphEnum: 0,
      rect: (
        left: -_sentinel,
        top: -_sentinel,
        right: _sentinel,
        bottom: _sentinel,
      ),
      children: children,
    );
    final snapshotBytes = NoteMdbSnapshotWriter.build(root);
    await File(
      _join(pageDir.path, 'snapshot.bin'),
    ).writeAsBytes(snapshotBytes, flush: true);

    final imageDir = Directory(_join(versionDir.path, 'res/image'));
    if (images.isNotEmpty) await imageDir.create(recursive: true);
    for (final image in images) {
      await File(
        _join(imageDir.path, image.name),
      ).writeAsBytes(image.bytes, flush: true);
    }

    // The screenshot mirrors what the editor shows. The native
    // `CloudNoteSnapshotRasterizer` is used by the local preview; it currently
    // drops text graphs, so the editor painter is authoritative here.
    final screenshot = await renderNotePage(page);
    final screenshotData = await screenshot.toByteData(
      format: ui.ImageByteFormat.png,
    );
    screenshot.dispose();
    if (screenshotData != null) {
      await File(
        _join(pageDir.path, 'screenshot.png'),
      ).writeAsBytes(screenshotData.buffer.asUint8List(), flush: true);
    }

    await _writeDatabase(
      page: page,
      pageDir: pageDir,
      versionDir: versionDir,
      versionId: versionId,
      pageId: pageId,
      noteId: noteId,
      strokes: strokes,
      texts: texts,
      geometries: geometries,
      images: images,
      touchFile: touchFile,
      textFile: textFile,
      geometryFile: geometryFile,
      fileFile: fileFile,
    );
  }

  static Future<void> _writeDatabase({
    required EditorPage page,
    required Directory pageDir,
    required Directory versionDir,
    required String versionId,
    required String pageId,
    required String noteId,
    required List<_StrokeData> strokes,
    required List<_TextData> texts,
    required List<_GeometryData> geometries,
    required List<_ImageData> images,
    required String? touchFile,
    required String? textFile,
    required String? geometryFile,
    required String? fileFile,
  }) async {
    final databaseDir = Directory(_join(versionDir.path, 'page_mdb'));
    await databaseDir.create(recursive: true);
    final store = openStore(directory: databaseDir.path);
    try {
      final board = BlackBoardEntity(
        dir:
            '/storage/emulated/0/Android/data/com.friday.cloudsnote/'
            'userNote/${_userIdOrLocal()}/note/$noteId/$versionId',
      );
      store.box<BlackBoardEntity>().put(board);

      final record = RecordEntity();
      store.box<RecordEntity>().put(record);

      final gridColor = page.background.gridColor;
      final lineConfig = BackgroundLineConfigEntity(
        lineColor: gridColor?.toARGB32() ?? 0,
        lineSpace: page.background.gridSpace > 0
            ? page.background.gridSpace
            : 64,
        lineType: page.background.gridBothDirections ? 1 : 0,
        lineWidth: 3,
      );
      store.box<BackgroundLineConfigEntity>().put(lineConfig);

      final moveConfig = MoveConfigEntity();
      store.box<MoveConfigEntity>().put(moveConfig);

      final header = HeaderEntity(
        version: 6,
        width: page.width,
        height: page.height,
        defaultBackgroundColor: page.background.color.toARGB32(),
        lastBackgroundColor: page.background.color.toARGB32(),
      );
      store.box<HeaderEntity>().put(header);

      final pageEntity = PageEntity(dirName: pageId);
      store.box<PageEntity>().put(pageEntity);

      pageEntity.blackBoardEntity.target = board;
      pageEntity.recordEntity.target = record;
      pageEntity.headerEntity.target = header;
      store.box<PageEntity>().put(pageEntity);

      record.page.target = pageEntity;
      store.box<RecordEntity>().put(record);

      header.page.target = pageEntity;
      header.defaultBackgroundLineConfig.target = lineConfig;
      header.lastBackgroundLineConfig.target = lineConfig;
      header.moveConfig.target = moveConfig;
      store.box<HeaderEntity>().put(header);

      if (touchFile != null) {
        final touchRecord = TouchRecordEntity(fileName: touchFile);
        touchRecord.record.target = record;
        store.box<TouchRecordEntity>().put(touchRecord);
        for (final stroke in strokes) {
          final event = TouchEventEntity(
            width: stroke.paint.width,
            color: stroke.paint.color,
            spacing: stroke.paint.spacing,
            itemLength: stroke.paint.itemLength,
            style: stroke.paint.style,
            textSize: stroke.paint.textSize,
          );
          event.record.target = touchRecord;
          store.box<TouchEventEntity>().put(event);
          touchRecord.touchEventList.add(event);
          for (final point in stroke.points) {
            final info = TouchInfoEntity(x: point.dx, y: point.dy);
            info.record.target = event;
            store.box<TouchInfoEntity>().put(info);
            event.touchInfoList.add(info);
          }
          store.box<TouchEventEntity>().put(event);
        }
        store.box<TouchRecordEntity>().put(touchRecord);
      }

      if (textFile != null) {
        final textRecord = TextRecordEntity(fileName: textFile);
        textRecord.record.target = record;
        store.box<TextRecordEntity>().put(textRecord);
        for (final text in texts) {
          final info = TextInfoEntity(
            width: text.rect.width,
            color: text.color.toARGB32(),
            textSize: text.fontSize,
            style: 0,
            content: text.content,
          );
          info.record.target = textRecord;
          store.box<TextInfoEntity>().put(info);
          textRecord.textInfoEntityList.add(info);
        }
        store.box<TextRecordEntity>().put(textRecord);
      }

      if (geometryFile != null) {
        final geometryRecord = GeometryRecordEntity(fileName: geometryFile);
        geometryRecord.record.target = record;
        store.box<GeometryRecordEntity>().put(geometryRecord);
        for (final geometry in geometries) {
          final info = GeometryInfoEntity(
            width: geometry.width,
            color: geometry.color.toARGB32(),
            style: 1,
            geometryType: geometry.shape == ShapeKind.oval ? 0 : 1,
          );
          info.record.target = geometryRecord;
          store.box<GeometryInfoEntity>().put(info);
          geometryRecord.geometryInfoEntityList.add(info);
          for (final point in _geometryPoints(geometry)) {
            final pointEntity = GeometryPointFEntity(x: point.dx, y: point.dy);
            pointEntity.record.target = info;
            store.box<GeometryPointFEntity>().put(pointEntity);
            info.pointList.add(pointEntity);
          }
          store.box<GeometryInfoEntity>().put(info);
        }
        store.box<GeometryRecordEntity>().put(geometryRecord);
      }

      if (fileFile != null) {
        final fileRecord = FileRecordEntity(fileName: fileFile);
        fileRecord.record.target = record;
        store.box<FileRecordEntity>().put(fileRecord);
        for (final image in images) {
          final info = FileInfoEntity(
            fileName: image.name,
            width: image.width,
            height: image.height,
            validate: _sha256(image.bytes),
          );
          info.record.target = fileRecord;
          store.box<FileInfoEntity>().put(info);
          fileRecord.fileInfoEntity.add(info);
        }
        store.box<FileRecordEntity>().put(fileRecord);
      }
    } finally {
      store.close();
    }
  }

  static MdbSnapshotPaint _paintForStroke(NoteElement element) {
    final color = element.highlighter
        ? element.color.withValues(alpha: 0.4).toARGB32()
        : element.color.toARGB32();
    return MdbSnapshotPaint(
      width: element.highlighter ? element.width * 2.5 : element.width,
      color: color,
      style: 1,
      spacing: element.dashed ? 16 : 0,
      itemLength: element.dashed ? 24 : 0,
    );
  }

  static ({double left, double top, double right, double bottom}) _rectOf(
    Rect rect,
  ) => (left: rect.left, top: rect.top, right: rect.right, bottom: rect.bottom);

  static MdbSnapshotMatrix _matrixFor(double rotation, Offset center) {
    if (rotation == 0) return const MdbSnapshotMatrix();
    final cosValue = cos(rotation);
    final sinValue = sin(rotation);
    return MdbSnapshotMatrix(
      scaleX: cosValue,
      skewX: -sinValue,
      transX: center.dx - cosValue * center.dx + sinValue * center.dy,
      skewY: sinValue,
      scaleY: cosValue,
      transY: center.dy - sinValue * center.dx - cosValue * center.dy,
    );
  }

  static ({double left, double top, double right, double bottom})
  _boundsOfPoints(List<Offset> points, double width) {
    var left = points.first.dx;
    var top = points.first.dy;
    var right = left;
    var bottom = top;
    for (final point in points.skip(1)) {
      left = min(left, point.dx);
      top = min(top, point.dy);
      right = max(right, point.dx);
      bottom = max(bottom, point.dy);
    }
    final inflate = width / 2;
    return (
      left: left - inflate,
      top: top - inflate,
      right: right + inflate,
      bottom: bottom + inflate,
    );
  }

  static List<Offset> _geometryPoints(_GeometryData data) {
    final rect = data.rect;
    switch (data.shape) {
      case ShapeKind.oval:
        return const <Offset>[];
      case ShapeKind.triangle:
        return <Offset>[
          Offset(rect.center.dx, rect.top),
          Offset(rect.right, rect.bottom),
          Offset(rect.left, rect.bottom),
        ];
      case ShapeKind.rectangle:
        return <Offset>[
          rect.topLeft,
          rect.topRight,
          rect.bottomRight,
          rect.bottomLeft,
        ];
    }
  }

  static String _imageExtension(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return 'jpg';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46) {
      return 'webp';
    }
    return 'png';
  }

  static String _sha256(Uint8List bytes) {
    final digest = pc.Digest('SHA-256').process(bytes);
    return digest
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  static String _userIdOrLocal() {
    final userId = SessionManager.instance.session.userId;
    return userId.isEmpty ? 'local' : userId;
  }

  static String _join(String base, String child) {
    final separator = Platform.pathSeparator;
    final normalized = child.replaceAll('/', separator);
    return base.endsWith(separator)
        ? '$base$normalized'
        : '$base$separator$normalized';
  }

  static final Random _random = Random.secure();

  static String _randomHex(int length) {
    final buffer = StringBuffer();
    for (var index = 0; index < length; index++) {
      buffer.write(_random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  static String _uuid() {
    final hex = _randomHex(32).split('');
    hex[12] = '4';
    hex[16] = '89ab'[_random.nextInt(4)];
    final value = hex.join();
    return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
        '${value.substring(12, 16)}-${value.substring(16, 20)}-'
        '${value.substring(20)}';
  }
}

class _StrokeData {
  _StrokeData({
    required this.points,
    required this.paint,
    required this.graphEnum,
    required this.id,
  });

  final List<Offset> points;
  final MdbSnapshotPaint paint;
  final int graphEnum;
  final String id;
}

class _TextData {
  _TextData({
    required this.rect,
    required this.content,
    required this.fontSize,
    required this.color,
    required this.rotation,
    required this.id,
  });

  final Rect rect;
  final String content;
  final double fontSize;
  final Color color;
  final double rotation;
  final String id;
}

class _GeometryData {
  _GeometryData({
    required this.shape,
    required this.rect,
    required this.width,
    required this.color,
    required this.rotation,
    required this.id,
  });

  final ShapeKind shape;
  final Rect rect;
  final double width;
  final Color color;
  final double rotation;
  final String id;
}

class _ImageData {
  _ImageData({
    required this.rect,
    required this.bytes,
    required this.width,
    required this.height,
    required this.name,
    required this.rotation,
    required this.id,
  });

  final Rect rect;
  final Uint8List bytes;
  final int width;
  final int height;
  final String name;
  final double rotation;
  final String id;
}
