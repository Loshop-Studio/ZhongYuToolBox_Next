import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/session.dart';
import 'package:zhongyu_toolbox/features/questionnaire/questionnaire_page.dart';

Session _session({
  String webServer = '',
  String apiBaseUrl = 'http://sxz.api.zykj.org',
  String token = 'token-123',
  String schoolCode = 'sxz',
}) {
  return Session(
    webServer: webServer,
    apiBaseUrl: apiBaseUrl,
    token: token,
    schoolCode: schoolCode,
  );
}

void main() {
  group('questionnaireEntryUrl', () {
    test('优先使用 discovery 的 webServer 并带上接口参数', () {
      final url = questionnaireEntryUrl(
        _session(webServer: 'http://sxz.school.zykj.org/'),
        now: DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );

      expect(url, startsWith('http://sxz.school.zykj.org/index.html?'));
      expect(url, endsWith('#index/questionnaireQuery'));

      final uri = Uri.parse(url);
      expect(uri.queryParameters['time'], '1700000000000');
      expect(uri.queryParameters['apiHost'], 'http://sxz.api.zykj.org');
      expect(uri.queryParameters['apiToken'], 'token-123');
      expect(uri.queryParameters['schoolCode'], 'sxz');
      // 路由锚点不能被转义，否则网页端进不到问卷列表。
      expect(url, contains('#index/questionnaireQuery'));
      expect(url, isNot(contains('%23')));
    });

    test('webServer 缺失时按 apiHost 推导 school 域名，并保留协议与端口', () {
      final url = questionnaireEntryUrl(
        _session(apiBaseUrl: 'https://sxzbh.api.zykj.org:8443'),
        now: DateTime.fromMillisecondsSinceEpoch(1),
      );
      expect(url, startsWith('https://sxzbh.school.zykj.org:8443/index.html?'));
    });

    test('dev / test 学校代码走演示环境', () {
      final url = questionnaireEntryUrl(
        _session(apiBaseUrl: '', schoolCode: 'test'),
        now: DateTime.fromMillisecondsSinceEpoch(1),
      );
      expect(url, startsWith('http://demo.exam.zykj.org/dev/index.html?'));
    });

    test('学校代码为空时省略该参数，token 为空时仍保留 apiToken', () {
      final url = questionnaireEntryUrl(
        _session(
          webServer: 'http://sxz.school.zykj.org',
          token: '',
          schoolCode: '',
        ),
        now: DateTime.fromMillisecondsSinceEpoch(1),
      );
      final uri = Uri.parse(url);
      expect(uri.queryParameters['apiToken'], '');
      expect(uri.queryParameters.containsKey('schoolCode'), isFalse);
    });
  });

  testWidgets('入口地址无效时提示原因，重试会重新取地址', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: QuestionnairePage(
          loadEntry: () {
            calls += 1;
            return 'zywj.mmteck.cn/index.html';
          },
        ),
      ),
    );

    expect(find.text('问卷调查'), findsOneWidget);
    expect(find.textContaining('问卷调查入口地址无效'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    // 没有可用地址时不显示加载遮罩。
    expect(find.text('正在加载问卷调查…'), findsNothing);

    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(calls, 2);
    expect(find.textContaining('问卷调查入口地址无效'), findsOneWidget);
  });
}
