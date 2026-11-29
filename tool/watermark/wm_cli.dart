// 水印命令行工具（纯 Dart，不依赖 Flutter）。
//
//   dart run tool/watermark/wm_cli.dart encode <in> <out> --school=3 --uid=1234567
//   dart run tool/watermark/wm_cli.dart decode <in> [--deep]
//   dart run tool/watermark/wm_cli.dart fixture <out-dir>
//
// encode 写出的图片可以直接喂给油猴脚本验证读取链路。
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'package:zhongyu_toolbox/core/config/app_config.dart';
import 'package:zhongyu_toolbox/core/watermark/watermark_codec.dart';
import 'package:zhongyu_toolbox/core/watermark/watermark_payload.dart';

int _argInt(String name, int fallback) {
  final prefix = '--$name=';
  for (final arg in _args) {
    if (arg.startsWith(prefix)) return int.parse(arg.substring(prefix.length));
  }
  return fallback;
}

bool _flag(String name) => _args.contains('--$name');

late List<String> _args;

Future<void> main(List<String> argv) async {
  _args = argv;
  if (argv.isEmpty) {
    stderr.writeln('用法: wm_cli encode|decode|fixture ...');
    exitCode = 64;
    return;
  }
  switch (argv.first) {
    case 'encode':
      await _encode(argv.sublist(1));
    case 'decode':
      await _decode(argv.sublist(1));
    case 'fixture':
      await _fixture(argv.sublist(1));
    default:
      stderr.writeln('未知命令: ${argv.first}');
      exitCode = 64;
  }
}

Future<void> _encode(List<String> rest) async {
  if (rest.length < 2) {
    stderr.writeln(
      '用法: wm_cli encode <in> <out> [--school=] [--uid=] [--time=] [--seq=]',
    );
    exitCode = 64;
    return;
  }
  final input = File(rest[0]);
  final output = File(rest[1]);
  final source = await input.readAsBytes();
  final decoded = img.decodeImage(source);
  if (decoded == null) {
    stderr.writeln('无法解码输入图片');
    exitCode = 65;
    return;
  }
  final payload = WatermarkPayload(
    schoolIndex: _argInt('school', 0),
    uid: _argInt('uid', 1234567),
    timestampSeconds: _argInt(
      'time',
      DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000,
    ),
    seq: _argInt('seq', 0),
  );
  final rgba = decoded.getBytes(order: img.ChannelOrder.rgba);
  final marked = WatermarkCodec.embedRgba(
    rgba,
    decoded.width,
    decoded.height,
    payload.toBits(),
  );
  final image = img.Image.fromBytes(
    width: decoded.width,
    height: decoded.height,
    bytes: marked.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  final isPng =
      source.length > 4 &&
      source[0] == 0x89 &&
      source[1] == 0x50 &&
      source[2] == 0x4E &&
      source[3] == 0x47;
  final bytes = isPng
      ? Uint8List.fromList(img.encodePng(image))
      : Uint8List.fromList(img.encodeJpg(image, quality: 92));
  await output.writeAsBytes(bytes);
  stdout.writeln(
    jsonEncode({
      'ok': true,
      'out': output.path,
      'bytes': bytes.length,
      'payload': payload.toJson(),
    }),
  );
}

String _schoolName(int index) {
  if (index >= 0 && index < AppConfig.schoolPresets.length) {
    return AppConfig.schoolPresets[index].name;
  }
  if (index == WatermarkLayout.unknownSchoolIndex) return '未知学校';
  return '预留索引($index)';
}

String _schoolCode(int index) {
  if (index >= 0 && index < AppConfig.schoolPresets.length) {
    return AppConfig.schoolPresets[index].code;
  }
  return '';
}

Future<void> _decode(List<String> rest) async {
  if (rest.isEmpty) {
    stderr.writeln('用法: wm_cli decode <in> [--deep]');
    exitCode = 64;
    return;
  }
  final source = await File(rest.first).readAsBytes();
  final decoded = img.decodeImage(source);
  if (decoded == null) {
    stdout.writeln(
      jsonEncode({'status': 'no_watermark', 'reason': 'decode_failed'}),
    );
    exitCode = 1;
    return;
  }
  final found = WatermarkCodec.extract(
    decoded.getBytes(order: img.ChannelOrder.rgba),
    decoded.width,
    decoded.height,
    deep: _flag('deep'),
  );
  if (found == null) {
    stdout.writeln(
      jsonEncode({
        'status': 'no_watermark',
        'width': decoded.width,
        'height': decoded.height,
      }),
    );
    exitCode = 1;
    return;
  }
  final payload = found.payload;
  stdout.writeln(
    jsonEncode({
      'status': 'ok',
      'schoolIndex': payload.schoolIndex,
      'schoolCode': _schoolCode(payload.schoolIndex),
      'schoolName': _schoolName(payload.schoolIndex),
      'uid': payload.uid,
      'timestampSeconds': payload.timestampSeconds,
      'timeUtc': payload.time.toIso8601String(),
      'seq': payload.seq,
      'tableVersion': payload.tableVersion,
      'version': payload.version,
      'margin': double.parse(found.margin.toStringAsFixed(2)),
      'blocks': found.blocks,
      'phase': [found.phaseRow, found.phaseCol],
      'residual': [found.residualX, found.residualY],
    }),
  );
}

Future<void> _fixture(List<String> rest) async {
  final outDir = Directory(rest.isEmpty ? 'build/watermark' : rest.first);
  await outDir.create(recursive: true);
  final source = _syntheticPng(1024, 768);
  final decoded = img.decodeImage(source)!;
  final payload = WatermarkPayload(
    schoolIndex: 3,
    uid: 1234567,
    timestampSeconds: 1795905008,
    seq: 17,
  );
  var rgba = decoded.getBytes(order: img.ChannelOrder.rgba);
  rgba = WatermarkCodec.embedRgba(
    rgba,
    decoded.width,
    decoded.height,
    payload.toBits(),
  );
  final marked = img.Image.fromBytes(
    width: decoded.width,
    height: decoded.height,
    bytes: rgba.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  final jpeg = Uint8List.fromList(img.encodeJpg(marked, quality: 60));
  await File('${outDir.path}/fixture.jpg').writeAsBytes(jpeg);

  // 再压一次 JPEG 后导出裸 RGBA，供 JS 端逐字节比对。
  final reloaded = img.decodeImage(jpeg)!;
  final plainRgba = reloaded.getBytes(order: img.ChannelOrder.rgba);
  await File('${outDir.path}/fixture.rgba').writeAsBytes(plainRgba);
  await File('${outDir.path}/fixture.json').writeAsString(
    jsonEncode({
      'width': reloaded.width,
      'height': reloaded.height,
      'rgba': 'fixture.rgba',
      'jpeg': 'fixture.jpg',
      'expected': payload.toJson(),
    }),
  );
  stdout.writeln(
    jsonEncode({
      'ok': true,
      'dir': outDir.path,
      'width': reloaded.width,
      'height': reloaded.height,
      'expected': payload.toJson(),
    }),
  );
}

Uint8List _syntheticPng(int width, int height) {
  final image = img.Image(width: width, height: height);
  var seed = 7;
  double next() {
    seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
    return seed / 0x7FFFFFFF;
  }

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var value = 60 + 90 * x / width + 40 * math.sin(y / 90.0);
      for (final blob in [
        (width ~/ 4, height ~/ 3, 70, -50.0),
        (width ~/ 2, height ~/ 2, 90, 40.0),
        (width * 3 ~/ 4, height * 2 ~/ 3, 60, -35.0),
      ]) {
        final dx = x - blob.$1;
        final dy = y - blob.$2;
        if (dx * dx + dy * dy < blob.$3 * blob.$3) value += blob.$4;
      }
      value += next() * 6 - 3;
      image.setPixelRgb(
        x,
        y,
        value.clamp(0, 255).round(),
        (value * 0.85 + 20).clamp(0, 255).round(),
        (value * 0.7 + 40).clamp(0, 255).round(),
      );
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}
