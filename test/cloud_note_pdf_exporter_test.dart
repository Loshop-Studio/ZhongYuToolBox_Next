import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_page_metadata.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_pdf_exporter.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_snapshot.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_source.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_text_font.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CloudNoteTextFont font;
  late ByteData fontData;

  setUpAll(() async {
    font = await CloudNoteTextFonts.ensureLoaded(candidates: const []);
    final data = await CloudNoteTextFonts.fontBytesFor(font);
    expect(data, isNotNull);
    fontData = data!;
  });

  test('vector page becomes PDF paths and an embedded font', () async {
    final snapshot = CloudNoteSnapshot(
      graphSnapshot: CloudNoteGraph(
        graphEnum: 1,
        outRect: const CloudNoteRect(left: 0, top: 0, right: 400, bottom: 200),
        childGraph: [
          CloudNoteGraph(
            graphEnum: 3,
            outRect: const CloudNoteRect(
              left: 10,
              top: 10,
              right: 200,
              bottom: 60,
            ),
            matrix: const CloudNoteMatrix(scaleX: 1, scaleY: 1),
            sourceFileNameBytes: Uint8List.fromList(utf8.encode('a_touch.bin')),
            sourceId: 0,
          ),
          CloudNoteGraph(
            graphEnum: 5,
            outRect: const CloudNoteRect(
              left: 10,
              top: 80,
              right: 390,
              bottom: 180,
            ),
            contentBytes: Uint8List.fromList(utf8.encode('矢量 PDF 测试')),
            paint: const CloudNotePaint(
              color: 0xff112233,
              textSize: 24,
              style: 0,
            ),
          ),
        ],
      ),
    );
    final page = CloudNotePdfPage.vector(
      snapshot: snapshot,
      metadata: const CloudNotePageMetadata(
        pageId: 'page',
        width: 400,
        height: 200,
        version: 1,
        defaultBackgroundColor: 0xfff6f0e9,
        lastBackgroundColor: 0xffffffff,
      ),
      sourceResolver: (fileName, sourceId) => fileName == 'a_touch.bin'
          ? const CloudNoteTouchSource([
              CloudNoteTouchInfo(
                events: [
                  CloudNoteTouchEvent(x: 20, y: 30),
                  CloudNoteTouchEvent(x: 100, y: 90),
                  CloudNoteTouchEvent(x: 180, y: 40),
                ],
                paint: CloudNotePaint(color: 0xffcc0000, width: 4),
              ),
            ])
          : null,
      pageSize: const ui.Size(400, 200),
    );

    final bytes = await CloudNotePdfExporter.build(
      pages: [page],
      textFont: font,
      fontData: fontData,
      compress: false,
    );
    final content = latin1.decode(bytes, allowInvalid: true);

    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(content, contains('/Font'));
    expect(content, contains('/Count 1'));
    // Vector operators: rectangle fill, stroke path, cubic curve and text.
    expect(RegExp(r'[\s]re[\s]').hasMatch(content), isTrue);
    expect(RegExp(r'[\s]c[\s]').hasMatch(content), isTrue);
    expect(content, contains(' cm'));
    expect(content, contains('TJ'));
    expect(content, isNot(contains('/Subtype/Image')));
  });

  test('bitmap page embeds the screenshot as an image', () async {
    final png = await _solidPng();
    final bytes = await CloudNotePdfExporter.build(
      pages: [CloudNotePdfPage.bitmap(png)],
      textFont: font,
      fontData: fontData,
      compress: false,
    );
    final content = latin1.decode(bytes, allowInvalid: true);

    expect(content, contains('/Subtype/Image'));
    expect(content, contains('/Count 1'));
  });

  test('mixed vector and bitmap pages keep page order and count', () async {
    final png = await _solidPng();
    final vectorPage = CloudNotePdfPage.vector(
      snapshot: CloudNoteSnapshot(
        graphSnapshot: CloudNoteGraph(
          graphEnum: 0,
          outRect: const CloudNoteRect(
            left: 0,
            top: 0,
            right: 100,
            bottom: 100,
          ),
        ),
      ),
      metadata: null,
      sourceResolver: null,
      pageSize: const ui.Size(100, 100),
    );
    final bytes = await CloudNotePdfExporter.build(
      pages: [vectorPage, CloudNotePdfPage.bitmap(png), vectorPage],
      textFont: font,
      fontData: fontData,
      compress: false,
    );
    final content = latin1.decode(bytes, allowInvalid: true);

    expect(content, contains('/Count 3'));
  });
}

Future<Uint8List> _solidPng() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, 4, 4),
    ui.Paint()..color = const ui.Color(0xff3366cc),
  );
  final image = await recorder.endRecording().toImage(4, 4);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
