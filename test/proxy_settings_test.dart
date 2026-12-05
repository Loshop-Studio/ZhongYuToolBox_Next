import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/network/api_proxy.dart';
import 'package:zhongyu_toolbox/core/network/proxy_settings.dart';
import 'package:zhongyu_toolbox/features/settings/proxy_settings_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // flutter_test 默认把 HttpClient 换成返回 400 的 mock，这里要连真实代理。
  HttpOverrides.global = null;
  group('代理地址解析', () {
    test('支持 host:port、协议前缀与纯主机名', () {
      expect(ProxySettings.parseEndpoint('127.0.0.1:7890'), (
        host: '127.0.0.1',
        port: 7890,
      ));
      expect(ProxySettings.parseEndpoint('http://127.0.0.1:8080/'), (
        host: '127.0.0.1',
        port: 8080,
      ));
      expect(
        ProxySettings.parseEndpoint(
          '  proxy.example.com  ',
          fallbackPort: 3128,
        ),
        (host: 'proxy.example.com', port: 3128),
      );
      expect(ProxySettings.parseEndpoint('[::1]:1080'), (
        host: '::1',
        port: 1080,
      ));
    });

    test('拒绝无效输入', () {
      expect(ProxySettings.parseEndpoint(''), isNull);
      expect(ProxySettings.parseEndpoint('http://'), isNull);
      expect(ProxySettings.parseEndpoint('host:99999'), isNull);
      expect(ProxySettings.parseEndpoint('host:abc'), isNull);
      expect(ProxySettings.parseEndpoint('user:pass@host:8080'), isNull);
      expect(ProxySettings.parseEndpoint('socks5://127.0.0.1:1080'), isNull);
      expect(ProxySettings.parseEndpoint('fe80::1'), isNull);
    });

    test('校验文案只在地址无效时出现', () {
      expect(ProxySettings.endpointError('127.0.0.1:7890'), isNull);
      expect(ProxySettings.endpointError(''), isNotNull);
      expect(ProxySettings.endpointError('127.0.0.1'), isNull);
    });
  });

  group('代理配置', () {
    test('默认关闭，未启用时不生成代理规则', () async {
      final settings = ProxySettings.inMemory();
      addTearDown(settings.dispose);
      expect(settings.enabled, isFalse);
      expect(settings.findProxyRule, isNull);

      await settings.save(enabled: false, host: '127.0.0.1', port: 7890);
      expect(settings.findProxyRule, isNull);

      await settings.save(enabled: true, host: '127.0.0.1', port: 7890);
      expect(settings.findProxyRule, 'PROXY 127.0.0.1:7890');
      expect(settings.isActive, isTrue);
      expect(settings.summaryText, contains('127.0.0.1:7890'));
    });

    test('IPv6 地址在规则里加方括号', () async {
      final settings = ProxySettings.inMemory();
      addTearDown(settings.dispose);
      await settings.save(enabled: true, host: '::1', port: 1080);
      expect(settings.findProxyRule, 'PROXY [::1]:1080');
    });

    test('值没变化时不重复通知', () async {
      final settings = ProxySettings.inMemory();
      addTearDown(settings.dispose);
      var notified = 0;
      settings.addListener(() => notified += 1);

      await settings.save(enabled: true, host: '127.0.0.1', port: 7890);
      expect(notified, 1);
      await settings.save(
        enabled: true,
        host: '127.0.0.1',
        port: 7890,
        username: 'alice',
        password: 'secret',
      );
      expect(notified, 2);
      expect(settings.username, 'alice');
      expect(settings.password, 'secret');
    });

    test('启用时拒绝不完整配置', () async {
      final settings = ProxySettings.inMemory();
      addTearDown(settings.dispose);
      await expectLater(
        settings.save(enabled: true, host: '', port: 7890),
        throwsArgumentError,
      );
      await expectLater(
        settings.save(enabled: true, host: '127.0.0.1', port: 0),
        throwsArgumentError,
      );
      expect(settings.enabled, isFalse);
    });
  });

  test('开启代理后已绑定的 Dio 换成新的代理适配器', () async {
    final settings = ProxySettings.inMemory();
    addTearDown(settings.dispose);
    final dio = ApiProxy.createDio(BaseOptions(), settings: settings);
    addTearDown(() => ApiProxy.unbind(dio));

    final before = dio.httpClientAdapter;
    expect(before, isA<IOHttpClientAdapter>());
    expect(ApiProxy.boundCount, 1);

    await settings.save(enabled: true, host: '127.0.0.1', port: 7890);
    expect(identical(dio.httpClientAdapter, before), isFalse);
    expect(dio.httpClientAdapter, isA<IOHttpClientAdapter>());

    // 重复绑定不会叠加监听。
    ApiProxy.bind(dio, settings: settings);
    expect(ApiProxy.boundCount, 1);
    ApiProxy.unbind(dio);
    expect(ApiProxy.boundCount, 0);
  });

  test('业务请求经由代理发出，而不是直连目标地址', () async {
    // 只监听回环的迷你「HTTP 代理」：收到绝对地址请求就返回固定 JSON。
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final received = <String>[];
    server.listen((request) async {
      received.add(request.uri.toString());
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"via":"proxy"}');
      await request.response.close();
    });

    final settings = ProxySettings.inMemory();
    addTearDown(settings.dispose);
    await settings.save(enabled: true, host: '127.0.0.1', port: server.port);

    final dio = ApiProxy.createDio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
        validateStatus: (_) => true,
      ),
      settings: settings,
    );
    addTearDown(() => ApiProxy.unbind(dio));

    // 目标地址不可路由：请求能从代理拿到响应，说明没有直连目标。
    final response = await dio.get<dynamic>('http://10.255.255.1/ping');
    expect((response.data as Map)['via'], 'proxy');
    expect(received.single, 'http://10.255.255.1/ping');
  });

  testWidgets('代理设置页可以启用代理并保存地址', (tester) async {
    final settings = ProxySettings.inMemory();
    addTearDown(settings.dispose);

    await tester.pumpWidget(
      MaterialApp(home: ProxySettingsPage(settings: settings)),
    );
    expect(find.text('代理设置'), findsOneWidget);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );

    await tester.enterText(
      find.byKey(const Key('proxy-endpoint')),
      'http://127.0.0.1:7890/',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(settings.enabled, isTrue);
    expect(settings.host, '127.0.0.1');
    expect(settings.port, 7890);
    expect(settings.isActive, isTrue);
  });

  testWidgets('地址不合法时提示错误且不保存', (tester) async {
    final settings = ProxySettings.inMemory();
    addTearDown(settings.dispose);

    await tester.pumpWidget(
      MaterialApp(home: ProxySettingsPage(settings: settings)),
    );
    await tester.enterText(
      find.byKey(const Key('proxy-endpoint')),
      '127.0.0.1:99999',
    );
    await tester.tap(find.text('保存'));
    await tester.pump();

    expect(find.textContaining('地址格式无效'), findsOneWidget);
    expect(settings.enabled, isFalse);
    expect(settings.host, isEmpty);
  });
}
