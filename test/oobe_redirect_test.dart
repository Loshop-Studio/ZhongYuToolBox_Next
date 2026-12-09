import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/oobe/oobe_page.dart';
import 'package:zhongyu_toolbox/router.dart';

void main() {
  group('OOBE 门禁', () {
    test('没走完引导时任何页面都送回 /oobe', () {
      for (final path in ['/home', '/login', '/settings', '/resources', '/qa']) {
        expect(
          resolveOobeRedirect(path: path, needsOobe: true),
          OobePage.route,
          reason: path,
        );
      }
    });

    test('引导页自身与其子页不重定向', () {
      expect(resolveOobeRedirect(path: '/oobe', needsOobe: true), isNull);
      expect(
        resolveOobeRedirect(path: '/oobe/agreement', needsOobe: true),
        isNull,
      );
    });

    test('添加账号页要放行，否则第 4 步跳不出去', () {
      expect(resolveOobeRedirect(path: '/add-account', needsOobe: true), isNull);
      expect(
        resolveOobeRedirect(path: '/add-account/credential', needsOobe: true),
        isNull,
      );
    });

    test('走完引导后不再拦截', () {
      for (final path in ['/home', '/login', '/settings', '/resources']) {
        expect(resolveOobeRedirect(path: path, needsOobe: false), isNull);
      }
    });
  });
}
