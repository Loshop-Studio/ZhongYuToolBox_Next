import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../config/app_config.dart';
import '../storage/session_manager.dart';
import 'watermark_codec.dart';
import 'watermark_payload.dart';

/// 打水印后的图片字节。
class WatermarkStamp {
  const WatermarkStamp({
    required this.bytes,
    required this.extension,
    required this.mime,
    required this.stamped,
    this.payload,
  });

  final Uint8List bytes;

  /// 输出扩展名：`png` 或 `jpeg`。
  final String extension;
  final String mime;

  /// 是否真的写入了水印（图太小、动图或解码失败时为 false）。
  final bool stamped;

  /// 写入的载荷；未写入时为 null。
  final WatermarkPayload? payload;
}

enum WatermarkReadStatus { ok, damaged, none }

class WatermarkReadResult {
  const WatermarkReadResult({
    required this.status,
    this.payload,
    this.margin = 0,
    this.blocks = 0,
  });

  final WatermarkReadStatus status;
  final WatermarkPayload? payload;
  final double margin;
  final int blocks;

  bool get ok => status == WatermarkReadStatus.ok;
}

/// 图片水印服务：生成载荷、编解码图片、映射学校索引。
class WatermarkService {
  WatermarkService._();

  /// 学校代码 → 索引。对照表里没有的一律用 15。
  ///
  /// 索引就是 [AppConfig.schoolPresets] 的下标，**只能追加不能插队**，
  /// 否则历史图片会解成别的学校。
  static int schoolIndexOf(String code) {
    final normalized = code.trim().toLowerCase();
    if (normalized.isEmpty) return WatermarkLayout.unknownSchoolIndex;
    for (var i = 0; i < AppConfig.schoolPresets.length; i++) {
      if (AppConfig.schoolPresets[i].code == normalized) return i;
    }
    return WatermarkLayout.unknownSchoolIndex;
  }

  static String schoolNameOf(int index) {
    if (index >= 0 && index < AppConfig.schoolPresets.length) {
      return AppConfig.schoolPresets[index].name;
    }
    if (index == WatermarkLayout.unknownSchoolIndex) return '未知学校';
    return '预留索引($index)';
  }

  /// 当前会话的载荷：学校 + 用户 + 时间（+ 随机序号）。
  ///
  /// [userId] / [schoolCode] 可以由调用方显式传入（例如刚通过接口取到的 ID），
  /// 避免会话还没刷新时写进空值。
  static WatermarkPayload currentPayload({
    DateTime? now,
    int? seq,
    String? userId,
    String? schoolCode,
  }) {
    final session = SessionManager.instance.session;
    return WatermarkPayload(
      schoolIndex: schoolIndexOf(schoolCode ?? session.schoolCode),
      uid: WatermarkPayload.normalizeUid(userId ?? session.userId),
      timestampSeconds:
          (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch ~/ 1000,
      seq: seq ?? Random.secure().nextInt(256),
    );
  }

  /// 给任意图片字节打水印，输出格式随输入：PNG→PNG，JPEG→JPEG(q92)，其它→PNG。
  ///
  /// [background] 为 true 时在独立 isolate 里做像素运算。
  static Future<WatermarkStamp> stampImage(
    Uint8List bytes, {
    String? fileName,
    WatermarkPayload? payload,
    String? userId,
    String? schoolCode,
    bool background = true,
  }) async {
    final sourceFormat = _detectFormat(bytes);
    final fallbackExtension = _fallbackExtension(fileName, sourceFormat);
    if (sourceFormat == _ImageFormat.gif) {
      debugPrint('[watermark] 动图不加水印：${fileName ?? ''}');
      return WatermarkStamp(
        bytes: bytes,
        extension: fallbackExtension,
        mime: _mimeOf(fallbackExtension),
        stamped: false,
      );
    }

    final effective =
        payload ?? currentPayload(userId: userId, schoolCode: schoolCode);
    final bits = effective.toBits();
    (Uint8List, String) output;
    try {
      output = background
          ? await Isolate.run(() => _stampSync(bytes, bits, false))
          : _stampSync(bytes, bits, false);
    } catch (error, stack) {
      debugPrint('[watermark] 嵌入失败，按原图上传：$error\n$stack');
      return WatermarkStamp(
        bytes: bytes,
        extension: fallbackExtension,
        mime: _mimeOf(fallbackExtension),
        stamped: false,
      );
    }
    if (output.$2.isEmpty) {
      return WatermarkStamp(
        bytes: bytes,
        extension: fallbackExtension,
        mime: _mimeOf(fallbackExtension),
        stamped: false,
      );
    }
    return WatermarkStamp(
      bytes: output.$1,
      extension: output.$2,
      mime: _mimeOf(output.$2),
      stamped: true,
      payload: effective,
    );
  }

  /// PDF 页图专用：固定输出 JPEG，失败时原样返回。
  static Future<Uint8List> stampJpeg(
    Uint8List bytes, {
    WatermarkPayload? payload,
    String? userId,
    String? schoolCode,
    bool background = true,
  }) async {
    final effective =
        payload ?? currentPayload(userId: userId, schoolCode: schoolCode);
    final bits = effective.toBits();
    try {
      final output = background
          ? await Isolate.run(() => _stampSync(bytes, bits, true))
          : _stampSync(bytes, bits, true);
      return output.$2.isEmpty ? bytes : output.$1;
    } catch (error, stack) {
      debugPrint('[watermark] PDF 页水印失败，按原图上传：$error\n$stack');
      return bytes;
    }
  }

  /// 读图并提取水印（用于自检与命令行工具）。
  static WatermarkReadResult readImage(Uint8List bytes, {bool deep = false}) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return const WatermarkReadResult(status: WatermarkReadStatus.none);
    }
    final rgba = decoded.getBytes(order: img.ChannelOrder.rgba);
    final found = WatermarkCodec.extract(
      rgba,
      decoded.width,
      decoded.height,
      deep: deep,
    );
    if (found == null) {
      return const WatermarkReadResult(status: WatermarkReadStatus.none);
    }
    return WatermarkReadResult(
      status: WatermarkReadStatus.ok,
      payload: found.payload,
      margin: found.margin,
      blocks: found.blocks,
    );
  }

  /// [forceJpeg] 为 true 时忽略源格式，统一输出 JPEG（PDF 页图用）。
  /// 返回值第二项为空字符串表示没有写入（尺寸太小或解码失败）。
  static (Uint8List, String) _stampSync(
    Uint8List bytes,
    List<int> bits,
    bool forceJpeg,
  ) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return (bytes, '');
    // EXIF 方向先烘焙进像素：重编码会丢掉 EXIF，否则手机竖拍的照片会变横。
    final upright = img.bakeOrientation(decoded);
    final width = upright.width;
    final height = upright.height;
    if (!WatermarkCodec.canEmbed(width, height)) {
      debugPrint('[watermark] 图片太小，跳过硬水印：${width}x$height');
      return (bytes, '');
    }
    final rgba = upright.getBytes(order: img.ChannelOrder.rgba);
    final marked = WatermarkCodec.embedRgba(rgba, width, height, bits);
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: marked.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    if (!forceJpeg && _detectFormat(bytes) == _ImageFormat.png) {
      return (Uint8List.fromList(img.encodePng(image)), 'png');
    }
    return (Uint8List.fromList(img.encodeJpg(image, quality: 92)), 'jpeg');
  }

  static String _fallbackExtension(String? fileName, _ImageFormat format) {
    final name = (fileName ?? '').toLowerCase();
    if (format == _ImageFormat.png) return 'png';
    if (format == _ImageFormat.jpeg) return 'jpeg';
    if (format == _ImageFormat.webp) return 'webp';
    if (format == _ImageFormat.gif) return 'gif';
    if (format == _ImageFormat.bmp) return 'bmp';
    if (name.endsWith('.png')) return 'png';
    if (name.endsWith('.jpg') || name.endsWith('.jpeg')) return 'jpeg';
    return 'png';
  }

  static String _mimeOf(String extension) => switch (extension) {
    'png' => 'image/png',
    'jpeg' || 'jpg' => 'image/jpeg',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    'bmp' => 'image/bmp',
    _ => 'application/octet-stream',
  };

  static _ImageFormat _detectFormat(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return _ImageFormat.png;
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return _ImageFormat.jpeg;
    }
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return _ImageFormat.gif;
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return _ImageFormat.webp;
    }
    if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return _ImageFormat.bmp;
    }
    return _ImageFormat.unknown;
  }
}

enum _ImageFormat { png, jpeg, gif, webp, bmp, unknown }
