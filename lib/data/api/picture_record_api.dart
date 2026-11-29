import 'dart:convert';
import 'dart:developer';

import '../../core/network/api_client.dart';

/// 上传图片后向服务端报备（泄露溯源用）。
///
/// 对应接口：`POST /api/services/app/StoreAppControl/RecordPicturesAsync`
/// 官方 App 的 appName 是「随身答」，本工具固定成「中育Toolbox」，
/// 服务端就能把 Toolbox 上传的图片和随身答区分开。
class PictureRecordApi {
  PictureRecordApi._();

  /// 上报用的来源名，服务端按这个字段归类。
  static const String appName = '中育Toolbox';

  /// 固定用随身答的包名：服务端按包名校验。
  static const String packageName = 'com.zykj.student.dialogue';

  /// 请求头沿用官方 App 的取值（服务端未对这些做业务校验，仅记录）。
  static const Map<String, String> _headers = {
    'Content-Type': 'application/json; charset=UTF-8',
    'AppName': 'com.zykj.student.dialogue',
    'AppVersion': '10104',
  };

  static const String _path =
      '/api/services/app/StoreAppControl/RecordPicturesAsync';

  /// 组装请求体（抽出来便于单测）。
  static Map<String, dynamic> buildBody(List<String> urls) => <String, dynamic>{
    'appName': appName,
    'packageName': packageName,
    'pictures': urls,
  };

  /// 上报一批图片地址。失败只记日志，绝不影响上传主流程。
  static Future<void> recordPictures(List<String> urls) async {
    final pictures = urls
        .map((url) => url.trim())
        .where((url) => url.isNotEmpty)
        .toList();
    if (pictures.isEmpty) return;
    try {
      final data = await ApiClient.instance.request(
        _path,
        method: 'POST',
        headers: _headers,
        // 旁路请求：401 不要触发全局的 refresh/登出流程，交给下面的 catch 吞掉。
        skipRecover: true,
        data: jsonEncode(buildBody(pictures)),
      );
      if (data is Map && data['success'] == false) {
        log('[PictureRecord] 服务端拒绝: ${data['error']}', name: 'PictureRecord');
      }
    } catch (error) {
      // 上报是旁路：网络失败、未登录都不该让用户重传。
      log('[PictureRecord] 上报失败: $error', name: 'PictureRecord');
    }
  }
}
