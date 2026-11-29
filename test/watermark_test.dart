import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:zhongyu_toolbox/core/watermark/watermark_codec.dart';
import 'package:zhongyu_toolbox/core/watermark/watermark_payload.dart';
import 'package:zhongyu_toolbox/core/watermark/watermark_service.dart';

/// 512x384 的合成测试图：渐变 + 圆斑 + 轻微噪声，避免纯色导致 DCT 退化。
Uint8List buildTestPng({int width = 512, int height = 384, int seed = 7}) {
  final image = img.Image(width: width, height: height);
  final random = _Lcg(seed);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var value = 60 + 90 * x / width + 40 * math.sin(y / 90.0);
      for (final blob in _blobs(width, height)) {
        final dx = x - blob.$1;
        final dy = y - blob.$2;
        if (dx * dx + dy * dy < blob.$3 * blob.$3) {
          value += blob.$4;
        }
      }
      value += random.next() * 6 - 3;
      final r = value.clamp(0, 255).round();
      final g = (value * 0.85 + 20).clamp(0, 255).round();
      final b = (value * 0.7 + 40).clamp(0, 255).round();
      image.setPixelRgb(x, y, r, g, b);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

List<(int, int, int, double)> _blobs(int width, int height) => [
  (width ~/ 4, height ~/ 3, 70, -50.0),
  (width ~/ 2, height ~/ 2, 90, 40.0),
  (width * 3 ~/ 4, height * 2 ~/ 3, 60, -35.0),
];

class _Lcg {
  _Lcg(this._state);
  int _state;
  double next() {
    _state = (_state * 1103515245 + 12345) & 0x7FFFFFFF;
    return _state / 0x7FFFFFFF;
  }
}

WatermarkPayload payload({
  int schoolIndex = 3,
  int uid = 1234567,
  int seconds = 1795905008,
  int seq = 0,
}) => WatermarkPayload(
  schoolIndex: schoolIndex,
  uid: uid,
  timestampSeconds: seconds,
  seq: seq,
);

Uint8List embedPng(Uint8List png, WatermarkPayload payload) {
  final decoded = img.decodeImage(png)!;
  final rgba = decoded.getBytes(order: img.ChannelOrder.rgba);
  final marked = WatermarkCodec.embedRgba(
    rgba,
    decoded.width,
    decoded.height,
    payload.toBits(),
  );
  final out = img.Image.fromBytes(
    width: decoded.width,
    height: decoded.height,
    bytes: marked.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return Uint8List.fromList(img.encodePng(out));
}

void main() {
  group('载荷布局', () {
    test('黄金向量与位布局一致', () {
      final value = payload();
      final hex = value
          .toBytes()
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      expect(hex, '2312d6876b0b55f0001009564319');
      expect(value.toBytes().length, WatermarkLayout.totalBytes);
      expect(value.uid, 1234567);
      expect(value.time.toIso8601String(), '2026-11-28T22:30:08.000Z');
      expect(value.tableVersion, 1);
    });

    test('CRC 校验能识别单比特翻转', () {
      final bits = payload().toBits();
      expect(WatermarkPayload.tryParse(bits), isNotNull);
      bits[20] ^= 1;
      expect(WatermarkPayload.tryParse(bits), isNull);
    });

    test('未知版本拒收', () {
      final bits = payload().toBits();
      bits[0] = 0;
      bits[1] = 1; // version 1
      expect(WatermarkPayload.tryParse(bits), isNull);
    });

    test('7 位用户 ID 不会被截断', () {
      final value = payload(uid: 9999999);
      final decoded = WatermarkPayload.tryParseBytes(value.toBytes())!;
      expect(decoded.uid, 9999999);
    });

    test('超范围用户 ID 退化为 24 位摘要且稳定', () {
      final a = WatermarkPayload.normalizeUid('8801234567');
      final b = WatermarkPayload.normalizeUid('8801234567');
      expect(a, b);
      expect(a, lessThanOrEqualTo(WatermarkLayout.maxUid));
      expect(WatermarkPayload.normalizeUid('1234567'), 1234567);
    });
  });

  group('学校对照表', () {
    test('预设学校按下标映射', () {
      expect(WatermarkService.schoolIndexOf('sxz'), 0);
      expect(WatermarkService.schoolIndexOf('sxzxx'), 3);
      expect(WatermarkService.schoolIndexOf('szgy'), 6);
      expect(WatermarkService.schoolIndexOf('SXZXX'), 3);
    });

    test('不在对照表一律 15', () {
      expect(WatermarkService.schoolIndexOf('unknown'), 15);
      expect(WatermarkService.schoolIndexOf(''), 15);
      expect(WatermarkService.schoolNameOf(15), '未知学校');
    });
  });

  group('编解码', () {
    test('PNG 往返：PNG 进 PNG 出，提取一致', () {
      final png = buildTestPng();
      final value = payload();
      final marked = embedPng(png, value);
      final decoded = img.decodeImage(marked)!;
      final found = WatermarkCodec.extract(
        decoded.getBytes(order: img.ChannelOrder.rgba),
        decoded.width,
        decoded.height,
      );
      expect(found, isNotNull);
      expect(found!.payload.schoolIndex, 3);
      expect(found.payload.uid, 1234567);
      expect(found.payload.timestampSeconds, 1795905008);
      expect(found.margin, greaterThan(2.5));
    });

    test('PSNR 不低于 38 dB', () {
      final png = buildTestPng();
      final marked = embedPng(png, payload());
      final a = img.decodeImage(png)!;
      final b = img.decodeImage(marked)!;
      var sum = 0.0;
      for (var y = 0; y < a.height; y++) {
        for (var x = 0; x < a.width; x++) {
          final pa = a.getPixel(x, y);
          final pb = b.getPixel(x, y);
          for (final d in [pa.r - pb.r, pa.g - pb.g, pa.b - pb.b]) {
            sum += d * d;
          }
        }
      }
      final mse = sum / (a.width * a.height * 3);
      final psnr = 10 * math.log(255 * 255 / mse) / math.ln10;
      expect(psnr, greaterThan(38));
    });

    test('未加水印的图提取为空', () {
      final png = buildTestPng();
      final decoded = img.decodeImage(png)!;
      final found = WatermarkCodec.extract(
        decoded.getBytes(order: img.ChannelOrder.rgba),
        decoded.width,
        decoded.height,
      );
      expect(found, isNull);
    });

    test('JPEG q=50 仍可提取', () {
      final marked = embedPng(buildTestPng(), payload());
      final decoded = img.decodeImage(marked)!;
      final jpeg = Uint8List.fromList(img.encodeJpg(decoded, quality: 50));
      final after = img.decodeImage(jpeg)!;
      final found = WatermarkCodec.extract(
        after.getBytes(order: img.ChannelOrder.rgba),
        after.width,
        after.height,
      );
      expect(found, isNotNull);
      expect(found!.payload.uid, 1234567);
    });

    test('裁剪 50% 后仍可提取（块对齐）', () {
      final marked = embedPng(buildTestPng(), payload());
      final decoded = img.decodeImage(marked)!;
      final cropped = img.copyCrop(
        decoded,
        x: 64,
        y: 48,
        width: decoded.width ~/ 2 ~/ 8 * 8,
        height: decoded.height ~/ 2 ~/ 8 * 8,
      );
      final found = WatermarkCodec.extract(
        cropped.getBytes(order: img.ChannelOrder.rgba),
        cropped.width,
        cropped.height,
      );
      expect(found, isNotNull);
      expect(found!.payload.schoolIndex, 3);
    });

    test('非 8 倍数偏移裁剪：deep 搜索可提取', () {
      final marked = embedPng(buildTestPng(), payload());
      final decoded = img.decodeImage(marked)!;
      final cropped = img.copyCrop(
        decoded,
        x: 67,
        y: 45,
        width: decoded.width ~/ 2,
        height: decoded.height ~/ 2,
      );
      final found = WatermarkCodec.extract(
        cropped.getBytes(order: img.ChannelOrder.rgba),
        cropped.width,
        cropped.height,
        deep: true,
      );
      expect(found, isNotNull);
      expect(found!.payload.uid, 1234567);
    });

    test('太小的图不嵌入', () {
      final tiny = buildTestPng(width: 96, height: 96);
      expect(WatermarkCodec.canEmbed(96, 96), isFalse);
      final decoded = img.decodeImage(tiny)!;
      expect(WatermarkCodec.canEmbed(decoded.width, decoded.height), isFalse);
    });
  });

  group('服务层（含 isolate）', () {
    test('PNG 进 PNG 出，可读回', () async {
      final png = buildTestPng();
      final value = payload();
      final stamp = await WatermarkService.stampImage(
        png,
        fileName: 'photo.png',
        payload: value,
      );
      expect(stamp.stamped, isTrue);
      expect(stamp.extension, 'png');
      expect(stamp.mime, 'image/png');
      final read = WatermarkService.readImage(stamp.bytes);
      expect(read.status, WatermarkReadStatus.ok);
      expect(read.payload!.uid, 1234567);
      expect(read.payload!.schoolIndex, 3);
    });

    test('JPEG 进 JPEG 出', () async {
      final png = buildTestPng();
      final source = img.decodeImage(png)!;
      final jpeg = Uint8List.fromList(img.encodeJpg(source, quality: 88));
      final stamp = await WatermarkService.stampImage(
        jpeg,
        fileName: 'photo.jpg',
        payload: payload(),
      );
      expect(stamp.stamped, isTrue);
      expect(stamp.extension, 'jpeg');
      expect(stamp.mime, 'image/jpeg');
      expect(
        WatermarkService.readImage(stamp.bytes).status,
        WatermarkReadStatus.ok,
      );
    });

    test('小图原样返回且不标记', () async {
      final tiny = buildTestPng(width: 96, height: 96);
      final stamp = await WatermarkService.stampImage(
        tiny,
        fileName: 'tiny.png',
      );
      expect(stamp.stamped, isFalse);
      expect(stamp.bytes, same(tiny));
      expect(stamp.extension, 'png');
    });

    test('PDF 页专用 stampJpeg 输出可解码的 JPEG', () async {
      final png = buildTestPng();
      final out = await WatermarkService.stampJpeg(png, payload: payload());
      expect(out[0], 0xFF);
      expect(out[1], 0xD8);
      expect(WatermarkService.readImage(out).status, WatermarkReadStatus.ok);
    });

    test('显式 userId / schoolCode 覆盖会话值', () {
      final value = WatermarkService.currentPayload(
        userId: '1234567',
        schoolCode: 'sxzxx',
        now: DateTime.utc(2026, 11, 28, 22, 30, 8),
        seq: 0,
      );
      expect(value.uid, 1234567);
      expect(value.schoolIndex, 3);
      expect(value.timestampSeconds, 1795905008);
    });

    test('对照表外的学校写 15，并能读回', () {
      final value = WatermarkService.currentPayload(
        userId: '8888888',
        schoolCode: 'no-such-school',
        now: DateTime.utc(2026, 11, 28, 22, 30, 8),
        seq: 3,
      );
      expect(value.schoolIndex, 15);
      final marked = embedPng(buildTestPng(), value);
      final read = WatermarkService.readImage(marked);
      expect(read.status, WatermarkReadStatus.ok);
      expect(read.payload!.schoolIndex, 15);
      expect(read.payload!.uid, 8888888);
    });
  });
}
