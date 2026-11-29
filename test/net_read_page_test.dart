import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/network/api_exception.dart';
import 'package:zhongyu_toolbox/features/net_read/net_read_page.dart';

void main() {
  testWidgets('请求入口期间显示加载并禁用刷新', (tester) async {
    final pending = Completer<String>();
    await tester.pumpWidget(
      MaterialApp(home: NetReadPage(loadEntry: () => pending.future)),
    );

    expect(find.text('网阅联考'), findsOneWidget);
    expect(find.text('正在获取网阅联考入口…'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.refresh))
          .onPressed,
      isNull,
    );
    // 还没有可用地址时不显示「浏览器打开」。
    expect(find.byTooltip('浏览器打开'), findsNothing);
  });

  testWidgets('入口获取失败时显示原因，重试会重新请求', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: NetReadPage(
          loadEntry: () async {
            calls += 1;
            throw ApiException('服务繁忙，请稍后重试');
          },
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    expect(find.text('服务繁忙，请稍后重试'), findsOneWidget);
    expect(calls, 1);

    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(calls, 2);
    await tester.pump();
    expect(find.text('服务繁忙，请稍后重试'), findsOneWidget);
  });

  testWidgets('入口地址不是 http(s) 时提示无效', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NetReadPage(loadEntry: () async => 'dongni://exam/list'),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('网阅联考入口地址无效'), findsOneWidget);
    expect(find.byTooltip('浏览器打开'), findsNothing);
  });
}
