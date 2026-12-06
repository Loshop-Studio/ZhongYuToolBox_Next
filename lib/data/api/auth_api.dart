import 'dart:convert';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

/// 登录接口返回体解析结果。
///
/// 新设备登录时 `accessToken` 为 `null`、`needSmsVerification` 为 `true`，
/// 此时需要先发送短信验证码，再带 `smsVerificationCode` 重新登录。
class LoginResponse {
  const LoginResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.expireInSeconds,
    required this.refreshExpireInSeconds,
    required this.userId,
    required this.mobile,
    required this.needSmsVerification,
  });

  final String accessToken;
  final String refreshToken;
  final int expireInSeconds;
  final int refreshExpireInSeconds;
  final int userId;

  /// 脱敏手机号，例如 `153****5129`。
  final String mobile;

  final bool needSmsVerification;

  bool get hasToken => accessToken.isNotEmpty;
}

/// 中育账号登录接口。
///
/// 登录相关请求都不带当前会话令牌（`skipAuth`），也不触发 401 恢复，
/// 避免把登录失败误判成「登录过期」。
class AuthApi {
  AuthApi._();

  static const String loginPath = '/api/TokenAuth/Login';
  static const String sendSmsCodePath =
      '/api/TokenAuth/SendNewDeviceSmsVerificationCode';

  /// 密码登录。
  ///
  /// 服务端判定为新设备时不会返回令牌，而是 `needSmsVerification: true`；
  /// 本方法只负责解析，是否进入短信验证流程交给调用方。
  static Future<LoginResponse> login({
    required String server,
    required String userName,
    required String password,
    String smsCode = '',
  }) async {
    final data = await ApiClient.instance.request(
      loginPath,
      method: 'POST',
      baseUrl: server,
      skipAuth: true,
      skipRecover: true,
      data: jsonEncode({
        'userName': userName,
        'password': password,
        'clientType': 1,
        if (smsCode.isNotEmpty) 'smsVerificationCode': smsCode,
      }),
    );
    return parseLoginResponse(data);
  }

  /// 让服务端把新设备登录验证码发到账号绑定手机。
  ///
  /// 业务失败同样是 HTTP 200（`success: false`），需要单独判断。
  static Future<void> sendNewDeviceSmsCode({
    required String server,
    required int userId,
  }) async {
    final data = await ApiClient.instance.request(
      sendSmsCodePath,
      method: 'POST',
      baseUrl: server,
      skipAuth: true,
      skipRecover: true,
      data: jsonEncode({'userId': userId}),
    );
    if (data is! Map || data['success'] != false) return;

    final error = data['error'];
    final message = error is Map
        ? (error['message'] ?? error['details'] ?? '').toString().trim()
        : (error ?? '').toString().trim();
    throw ApiException(message.isNotEmpty ? message : '短信验证码发送失败，请稍后重试');
  }

  /// 解析 `TokenAuth/Login` 的响应体；没有 `result` 时抛 [ApiException]。
  static LoginResponse parseLoginResponse(dynamic data) {
    final envelope = data is Map
        ? Map<String, dynamic>.from(data)
        : <String, dynamic>{};
    final result = envelope['result'];
    if (result is! Map) {
      throw ApiException(_errorMessage(envelope) ?? '登录失败，请检查用户名和密码');
    }

    final map = Map<String, dynamic>.from(result);
    return LoginResponse(
      accessToken: (map['accessToken'] ?? '').toString().trim(),
      refreshToken: (map['refreshToken'] ?? '').toString().trim(),
      expireInSeconds: _intOf(map['expireInSeconds']),
      refreshExpireInSeconds: _intOf(map['refreshExpireInSeconds']),
      userId: _intOf(map['userId']),
      mobile: (map['mobile'] ?? '').toString().trim(),
      needSmsVerification: _boolOf(map['needSmsVerification']),
    );
  }

  static String? _errorMessage(Map<String, dynamic> envelope) {
    final error = envelope['error'];
    if (error is Map) {
      final message = (error['message'] ?? error['details'] ?? '')
          .toString()
          .trim();
      if (message.isNotEmpty) return message;
    }
    final direct = (envelope['message'] ?? '').toString().trim();
    return direct.isEmpty ? null : direct;
  }

  static int _intOf(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}'.trim()) ?? 0;
  }

  static bool _boolOf(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = '${value ?? ''}'.trim().toLowerCase();
    return text == 'true' || text == '1';
  }
}
