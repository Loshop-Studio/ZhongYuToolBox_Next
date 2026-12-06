import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/network/api_exception.dart';
import 'package:zhongyu_toolbox/data/api/auth_api.dart';
import 'package:zhongyu_toolbox/data/models/account.dart';
import 'package:zhongyu_toolbox/data/models/sms_verification.dart';
import 'package:zhongyu_toolbox/features/auth/sms_verification_dialog.dart';

/// 用户在网页端抓到的「新设备」登录响应。
Map<String, dynamic> _newDeviceEnvelope() => {
  'result': {
    'accessToken': null,
    'rongCloudToken': null,
    'expireInSeconds': 0,
    'userId': 32296,
    'roleType': 2,
    'mobile': '153****5129',
    'needChangePwd': false,
    'passwordStrength': 0,
    'refreshToken': null,
    'refreshExpireInSeconds': 0,
    'needSmsVerification': true,
  },
  'targetUrl': null,
  'success': true,
  'error': null,
  'unAuthorizedRequest': false,
  '__abp': true,
};

SmsVerificationRequired _challenge() => const SmsVerificationRequired(
  userId: 32296,
  mobile: '153****5129',
  server: 'http://sxz.api.zykj.org',
  userName: 'loshop',
  schoolCode: 'sxz',
  schoolName: '示例学校',
);

Account _account() => Account(
  schoolCode: 'sxz',
  schoolName: '示例学校',
  userName: 'loshop',
  password: 'cfc8522bc8db',
  apiBaseUrl: 'http://sxz.api.zykj.org',
  realName: '罗小铺',
  userId: '32296',
);

void main() {
  group('AuthApi.parseLoginResponse', () {
    test('needSmsVerification 时没有 token，但保留 userId 与脱敏手机号', () {
      final response = AuthApi.parseLoginResponse(_newDeviceEnvelope());
      expect(response.hasToken, isFalse);
      expect(response.needSmsVerification, isTrue);
      expect(response.userId, 32296);
      expect(response.mobile, '153****5129');
    });

    test('正常登录解析出 token 与有效期', () {
      final response = AuthApi.parseLoginResponse({
        'result': {
          'accessToken': 'jwt-token',
          'refreshToken': 'refresh-token',
          'expireInSeconds': 86400,
          'refreshExpireInSeconds': 604800,
          'userId': 32296,
          'needSmsVerification': false,
        },
        'success': true,
      });
      expect(response.hasToken, isTrue);
      expect(response.accessToken, 'jwt-token');
      expect(response.refreshToken, 'refresh-token');
      expect(response.expireInSeconds, 86400);
      expect(response.refreshExpireInSeconds, 604800);
      expect(response.needSmsVerification, isFalse);
    });

    test('result 为空时抛出服务端给出的原因', () {
      expect(
        () => AuthApi.parseLoginResponse({
          'result': null,
          'success': false,
          'error': {'message': '用户名或密码错误'},
        }),
        throwsA(
          isA<ApiException>().having((e) => e.message, 'message', '用户名或密码错误'),
        ),
      );
    });

    test('result 为空且没有原因时给出兜底文案', () {
      expect(
        () => AuthApi.parseLoginResponse({'result': null, 'error': null}),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            '登录失败，请检查用户名和密码',
          ),
        ),
      );
    });

    test('needSmsVerification 兼容字符串与数字', () {
      final fromString = AuthApi.parseLoginResponse({
        'result': {'userId': '1', 'needSmsVerification': 'true'},
      });
      expect(fromString.needSmsVerification, isTrue);
      expect(fromString.userId, 1);

      final fromNumber = AuthApi.parseLoginResponse({
        'result': {'userId': 2, 'needSmsVerification': 1},
      });
      expect(fromNumber.needSmsVerification, isTrue);
    });
  });

  group('SmsVerificationRequired', () {
    test('没有手机号时用通用描述兜底', () {
      const challenge = SmsVerificationRequired(
        userId: 1,
        mobile: '',
        server: 'http://example.com',
        userName: 'demo',
      );
      expect(challenge.mobileLabel, '该账号绑定的手机');
      expect(challenge.message, contains('短信验证码'));
    });

    test('有手机号时直接展示服务端返回的脱敏号码', () {
      expect(_challenge().mobileLabel, '153****5129');
    });
  });

  group('短信验证弹窗', () {
    testWidgets('打开就发送验证码，输入后带验证码登录', (tester) async {
      var sends = 0;
      String? submittedCode;
      Account? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showSmsVerificationDialog(
                      context,
                      challenge: _challenge(),
                      password: 'cfc8522bc8db',
                      sendCode: (_) async {
                        sends++;
                        return 0;
                      },
                      verifyCode: (challenge, code) async {
                        submittedCode = code;
                        return _account();
                      },
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(sends, 1);
      expect(find.text('验证码已发送至 153****5129'), findsOneWidget);
      expect(find.textContaining('重新发送（'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '4957');
      await tester.tap(find.text('验证并登录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(submittedCode, '4957');
      expect(result?.userName, 'loshop');
    });

    testWidgets('验证码错误时弹窗保留并展示服务端原因', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showSmsVerificationDialog(
                    context,
                    challenge: _challenge(),
                    password: 'cfc8522bc8db',
                    sendCode: (_) async => 0,
                    verifyCode: (challenge, code) async =>
                        throw ApiException('短信验证码不正确或已过期，请重新获取'),
                  ),
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.enterText(find.byType(TextField), '0000');
      await tester.tap(find.text('验证并登录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('短信验证码不正确或已过期，请重新获取'), findsOneWidget);
      expect(find.text('验证并登录'), findsOneWidget);

      // 关闭弹窗，避免 cooldown Timer 留到测试结束。
      await tester.tap(find.text('取消'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    });
  });
}
