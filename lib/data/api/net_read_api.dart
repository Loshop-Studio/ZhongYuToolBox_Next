import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

/// 网阅联考（东泥 `m.dongni100.com`）入口。
///
/// 中育没有给「网阅联考」单独的页面，而是先向学校服务端换一个带 JWT 的
/// 免登录地址，再把地址交给 WebView 打开：
///
/// ```
/// GET /api/dn/GetDnUrl?clientType=2
/// AppName: com.zykj.insight
/// AppVersion: 1
/// ```
///
/// 返回体形如：
/// ```json
/// {"result":"https://m.dongni100.com/auth/jwt?appId=...&token=...",
///  "targetUrl":null,"success":true,"error":null}
/// ```
///
/// 地址里的 token 有过期时间，所以页面加载失败重试时要重新取一次，
/// 不能反复打开同一个旧地址。
class NetReadApi {
  NetReadApi._();

  /// 官方「中育 Insight」客户端的标识，服务端按它决定返回哪个平台的入口。
  static const Map<String, String> _appHeaders = {
    'AppName': 'com.zykj.insight',
    'AppVersion': '1',
  };

  /// 取网阅联考的免登录入口地址。
  ///
  /// [clientType] 沿用抓包值 2。
  static Future<String> getDnUrl({int clientType = 2}) async {
    final data = await ApiClient.instance.request(
      '/api/dn/GetDnUrl',
      query: {'clientType': clientType},
      headers: _appHeaders,
    );
    return parseDnUrl(data);
  }

  /// 解析 `GetDnUrl` 的响应体（ABP 的 `{result, targetUrl, success, error}`）。
  ///
  /// 拆成纯函数便于离线测试：`success=false` 时优先展示服务端给出的原因；
  /// `result` 为空时兼容 `targetUrl`（目前实测为 null）。
  static String parseDnUrl(dynamic data) {
    if (data is! Map) throw ApiException('网阅联考入口返回格式异常');

    if (data['success'] == false) {
      final error = data['error'];
      final message = error is Map
          ? (error['message'] ?? '').toString().trim()
          : (error ?? '').toString().trim();
      throw ApiException(message.isNotEmpty ? message : '网阅联考入口获取失败');
    }

    final result = (data['result'] ?? '').toString().trim();
    final targetUrl = (data['targetUrl'] ?? '').toString().trim();
    final url = result.isNotEmpty ? result : targetUrl;
    if (url.isEmpty) throw ApiException('网阅联考入口地址为空');
    return url;
  }
}
