import 'dart:typed_data';

import '../../core/watermark/watermark_service.dart';
import '../../data/api/oss_api.dart';

/// 画板 ZIP 与整页预览图上传到 OSS 后的地址（`quora_v2` 前缀）。
class QuoraBoardUpload {
  const QuoraBoardUpload({required this.zipUrl, required this.pngUrl});

  final String zipUrl;
  final String pngUrl;

  static Future<QuoraBoardUpload> upload(Uint8List zip, Uint8List png) async {
    final userId = await OssApi.fetchUserId();
    // 预览图会出现在问答里，先打隐藏水印（学校 + 用户 + 时间）再上传。
    final stamped = await WatermarkService.stampImage(
      png,
      fileName: 'board.png',
      userId: userId,
    );
    final zipUrl = await OssApi.uploadBytes(
      bytes: zip,
      fileName: '${_name()}.zip',
      userId: userId,
      fc: 'quora_v2',
      mime: 'application/zip',
    );
    final pngUrl = await OssApi.uploadBytes(
      bytes: stamped.bytes,
      fileName: '${_name()}.${stamped.extension}',
      userId: userId,
      fc: 'quora_v2',
      mime: stamped.mime,
    );
    return QuoraBoardUpload(zipUrl: zipUrl, pngUrl: pngUrl);
  }

  /// 视频画板 ZIP 已在磁盘上（可能数百 MB），只上传预览图走内存。
  static Future<QuoraBoardUpload> uploadPaths({
    required String zipPath,
    required Uint8List png,
    void Function(int sent, int total)? onProgress,
  }) async {
    final userId = await OssApi.fetchUserId();
    final stamped = await WatermarkService.stampImage(
      png,
      fileName: 'video-board.png',
      userId: userId,
    );
    final zipUrl = await OssApi.uploadFilePath(
      path: zipPath,
      fileName: '${_name()}.zip',
      userId: userId,
      fc: 'quora_v2',
      mime: 'application/zip',
      onProgress: onProgress,
    );
    final pngUrl = await OssApi.uploadBytes(
      bytes: stamped.bytes,
      fileName: '${_name()}.${stamped.extension}',
      userId: userId,
      fc: 'quora_v2',
      mime: stamped.mime,
    );
    return QuoraBoardUpload(zipUrl: zipUrl, pngUrl: pngUrl);
  }
  static String _name() =>
      OssApi.generateNonce().replaceAll('-', '').toLowerCase();
}
