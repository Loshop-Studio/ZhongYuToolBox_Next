import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/network/api_exception.dart';
import 'package:zhongyu_toolbox/data/api/net_read_api.dart';

void main() {
  test('取出 result 里的免登录地址', () {
    final url = NetReadApi.parseDnUrl({
      'result':
          'https://m.dongni100.com/auth/jwt?appId=jszyab95d51dc571&token=abc',
      'targetUrl': null,
      'success': true,
      'error': null,
      'unAuthorizedRequest': false,
      '__abp': true,
    });
    expect(url, startsWith('https://m.dongni100.com/auth/jwt'));
  });

  test('result 为空时兼容 targetUrl', () {
    final url = NetReadApi.parseDnUrl({
      'result': '',
      'targetUrl': 'https://m.dongni100.com/auth/jwt?token=xyz',
      'success': true,
    });
    expect(url, 'https://m.dongni100.com/auth/jwt?token=xyz');
  });

  test('success=false 时抛服务端给出的原因', () {
    expect(
      () => NetReadApi.parseDnUrl({
        'success': false,
        'error': {'message': '账号未绑定网阅平台'},
      }),
      throwsA(
        isA<ApiException>().having((e) => e.message, 'message', '账号未绑定网阅平台'),
      ),
    );
  });

  test('success=false 且没有原因时给出兜底文案', () {
    expect(
      () => NetReadApi.parseDnUrl({'success': false, 'error': null}),
      throwsA(
        isA<ApiException>().having((e) => e.message, 'message', '网阅联考入口获取失败'),
      ),
    );
  });

  test('地址为空时报错', () {
    expect(
      () => NetReadApi.parseDnUrl({'success': true, 'result': '  '}),
      throwsA(
        isA<ApiException>().having((e) => e.message, 'message', '网阅联考入口地址为空'),
      ),
    );
  });

  test('返回体不是对象时报错', () {
    expect(() => NetReadApi.parseDnUrl('oops'), throwsA(isA<ApiException>()));
  });
}
