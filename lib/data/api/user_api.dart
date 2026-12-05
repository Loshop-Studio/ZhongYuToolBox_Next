import 'dart:convert';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

/// 中育账号接口（ABP 风格，默认走当前登录学校的 apiBaseUrl）。
class UserApi {
  UserApi._();

  /// 修改密码接口。
  ///
  /// ```
  /// POST /api/services/app/User/ChangePasswordAsync
  /// {"oldPassword":"...","password":"..."}
  /// ```
  ///
  /// 成功返回 `{"result":null,"success":true,"error":null}`；旧密码不对时仍是
  /// HTTP 200，只是 `success=false` 并带上 `error.message`。
  static const String changePasswordPath =
      '/api/services/app/User/ChangePasswordAsync';

  /// 修改当前登录账号的密码。
  ///
  /// 只负责服务端改密；本机保存的旧密码由调用方同步（见
  /// `SessionManager.updateSavedPassword`），否则下次自动登录会拿旧密码失败。
  static Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final data = await ApiClient.instance.request(
      changePasswordPath,
      method: 'POST',
      data: jsonEncode({
        'oldPassword': oldPassword,
        'password': newPassword,
      }),
    );
    parseChangePasswordResult(data);
  }

  /// 解析 `ChangePasswordAsync` 的响应体，失败抛 [ApiException]。
  ///
  /// 业务失败同样是 HTTP 200，所以不能只看状态码；反过来，只要不是
  /// `success=false`（例如网关把响应体吞掉的空包体）就按成功处理。
  static void parseChangePasswordResult(dynamic data) {
    if (data is! Map) return;
    if (data['success'] != false) return;

    final error = data['error'];
    final message = error is Map
        ? (error['message'] ?? error['details'] ?? '').toString().trim()
        : (error ?? '').toString().trim();
    throw ApiException(message.isNotEmpty ? message : '密码修改失败，请稍后重试');
  }
}
