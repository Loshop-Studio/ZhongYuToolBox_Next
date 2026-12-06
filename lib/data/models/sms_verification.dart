/// 新设备登录时服务端要求短信验证。
///
/// `POST /api/TokenAuth/Login` 返回 `needSmsVerification: true` 且没有
/// `accessToken` 时抛出。处理顺序与网页端一致：
///
/// 1. `POST /api/TokenAuth/SendNewDeviceSmsVerificationCode` `{userId}`，
///    验证码会发到账号绑定的手机；
/// 2. 带上 `smsVerificationCode` 重新调用 `Login`。
class SmsVerificationRequired implements Exception {
  const SmsVerificationRequired({
    required this.userId,
    required this.mobile,
    required this.server,
    required this.userName,
    this.schoolCode = '',
    this.schoolName = '',
    this.webServer = '',
  });

  /// 登录接口返回的用户 id，发送验证码时作为请求体。
  final int userId;

  /// 服务端返回的脱敏手机号，例如 `153****5129`（可能为空）。
  final String mobile;

  /// 当前学校的接口根地址（发送验证码用）。
  final String server;

  /// 登录时使用的用户名。
  final String userName;

  final String schoolCode;
  final String schoolName;
  final String webServer;

  /// 展示给用户看的手机号；服务端没给时用一句通用描述兜底。
  String get mobileLabel => mobile.isEmpty ? '该账号绑定的手机' : mobile;

  String get message => '当前设备首次登录，需要通过短信验证码验证身份';

  @override
  String toString() => message;
}
