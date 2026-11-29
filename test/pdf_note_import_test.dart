import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zhongyu_toolbox/features/resources/pdf_note_service.dart';

Uint8List _solidJpeg(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(255, 0, 0));
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

/// JPEG 有压缩误差，只检查通道是否明显偏向某个颜色。
void _expectColor(img.Image image, int x, int y, {required bool red}) {
  final pixel = image.getPixel(x, y);
  if (red) {
    expect(pixel.r, greaterThan(200), reason: '($x,$y) 应为红色');
    expect(pixel.g, lessThan(60), reason: '($x,$y) 应为红色');
  } else {
    expect(pixel.r, greaterThan(240), reason: '($x,$y) 应为白色');
    expect(pixel.g, greaterThan(240), reason: '($x,$y) 应为白色');
    expect(pixel.b, greaterThan(240), reason: '($x,$y) 应为白色');
  }
}

void main() {
  group('NoteImportFile', () {
    test('按扩展名识别 PDF', () {
      final file = NoteImportFile(
        name: '讲义.PDF',
        bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
      );
      expect(file.isPdf, isTrue);
    });

    test('扩展名不对但内容以 %PDF 开头也按 PDF 处理', () {
      final file = NoteImportFile(
        name: '没有扩展名',
        bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31]),
      );
      expect(file.isPdf, isTrue);
    });

    test('图片按图片处理', () {
      final file = NoteImportFile(name: 'page.jpg', bytes: _solidJpeg(32, 32));
      expect(file.isPdf, isFalse);
    });
  });

  group('图片页画布', () {
    test('横图等比铺到 2880×1800 并居中留白', () {
      final rendered = PdfNoteService.renderImagePageForTest(
        _solidJpeg(400, 200),
      );
      expect(rendered, isNotNull);
      final canvas = img.decodeImage(rendered!)!;
      expect(canvas.width, 2880);
      expect(canvas.height, 1800);
      // 400×200 放大 7.2 倍得到 2880×1440，上下各留 180 白边。
      _expectColor(canvas, 1440, 900, red: true);
      _expectColor(canvas, 0, 0, red: false);
      _expectColor(canvas, 1440, 100, red: false);
    });

    test('竖图按高度铺满、左右留白', () {
      final rendered = PdfNoteService.renderImagePageForTest(
        _solidJpeg(200, 1000),
      );
      expect(rendered, isNotNull);
      final canvas = img.decodeImage(rendered!)!;
      expect(canvas.width, 2880);
      expect(canvas.height, 1800);
      // 200×1000 放大 1.8 倍得到 360×1800，左右各留 1260 白边。
      _expectColor(canvas, 1440, 900, red: true);
      _expectColor(canvas, 100, 900, red: false);
    });

    test('无法解码的字节返回 null', () {
      final rendered = PdfNoteService.renderImagePageForTest(
        Uint8List.fromList([1, 2, 3, 4, 5]),
      );
      expect(rendered, isNull);
    });
  });
}
