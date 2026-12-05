import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/network/api_exception.dart';
import 'package:zhongyu_toolbox/core/storage/session_manager.dart';
import 'package:zhongyu_toolbox/data/api/user_api.dart';
import 'package:zhongyu_toolbox/data/models/account.dart';
import 'package:zhongyu_toolbox/features/home/change_password_page.dart';

Future<void> _pumpPage(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: ChangePasswordPage()));
  await tester.pump();
}

Future<void> _tapSubmit(WidgetTester tester) async {
  final button = find.text('确认修改');
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('parseChangePasswordResult', () {
    test('success=true 视为改密成功', () {
      expect(
        () => UserApi.parseChangePasswordResult({
          'result': null,
          'targetUrl': null,
          'success': true,
          'error': null,
          'unAuthorizedRequest': false,
          '__abp': true,
        }),
        returnsNormally,
      );
    });

    test('success=false 抛服务端给出的原因', () {
      expect(
        () => UserApi.parseChangePasswordResult({
          'result': null,
          'success': false,
          'error': {
            'message': '旧密码错误',
            'details': null,
            'code': 0,
          },
        }),
        throwsA(
          isA<ApiException>().having((e) => e.message, 'message', '旧密码错误'),
        ),
      );
    });

    test('success=false 且没有原因时给出兜底文案', () {
      expect(
        () => UserApi.parseChangePasswordResult({'success': false, 'error': null}),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            '密码修改失败，请稍后重试',
          ),
        ),
      );
    });

    test('空包体不当作失败', () {
      expect(
        () => UserApi.parseChangePasswordResult(null),
        returnsNormally,
      );
    });
  });

  group('ChangePasswordPage 校验', () {
    testWidgets('未填当前密码时提示', (tester) async {
      await _pumpPage(tester);
      await _tapSubmit(tester);
      expect(find.text('请输入当前密码'), findsOneWidget);
    });

    testWidgets('未填新密码时提示', (tester) async {
      await _pumpPage(tester);
      await tester.enterText(find.byType(TextField).at(0), 'old-pass');
      await _tapSubmit(tester);
      expect(find.text('请输入新密码'), findsOneWidget);
    });

    testWidgets('新旧密码相同时提示', (tester) async {
      await _pumpPage(tester);
      await tester.enterText(find.byType(TextField).at(0), 'same-pass');
      await tester.enterText(find.byType(TextField).at(1), 'same-pass');
      await _tapSubmit(tester);
      expect(find.text('新密码不能与当前密码相同'), findsOneWidget);
    });

    testWidgets('两次新密码不一致时提示', (tester) async {
      await _pumpPage(tester);
      await tester.enterText(find.byType(TextField).at(0), 'old-pass');
      await tester.enterText(find.byType(TextField).at(1), 'new-pass-a');
      await tester.enterText(find.byType(TextField).at(2), 'new-pass-b');
      await _tapSubmit(tester);
      expect(find.text('两次输入的新密码不一致'), findsOneWidget);
    });

    testWidgets('插件账号不显示改密表单', (tester) async {
      final manager = SessionManager.instance;
      final previous = manager.currentAccount;
      final previousAccounts = manager.accounts;
      manager.accounts = [
        Account(
          schoolCode: 'plugin:demo',
          schoolName: '插件学校',
          userName: 'plugin-user',
          password: '',
          apiBaseUrl: 'http://plugin.example.com',
          providerPluginId: 'demo-plugin',
          providerId: 'demo-provider',
        ),
      ];
      manager.currentAccount = manager.accounts.first;
      addTearDown(() {
        manager.currentAccount = previous;
        manager.accounts = previousAccounts;
      });

      await _pumpPage(tester);
      expect(find.text('确认修改'), findsNothing);
      expect(find.textContaining('插件登录'), findsOneWidget);
    });
  });
}
