import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/assessment/mistake_v2_detail_view.dart';

Future<void> _pump(WidgetTester tester, Map<String, dynamic> detail) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MistakeV2DetailView(
          itemId: '1451622',
          custom: true,
          detailLoader: (itemId, custom) async => detail,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('错题详情有图片/笔记/微课三个 tab，自定义错题也生效', (tester) async {
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pump(tester, {
      'questionId': 0,
      'qstPath': '/Question/View/0',
      'extraStems': <String>[],
      'note': '',
      'pictureNote': <String>[],
      'microClassToQuestionList': [
        {
          'name': '孙美华微课',
          'address': 'https://example.com/micro.zip',
          'snapshot': '',
        },
      ],
      'microClassToStudentList': <Map<String, dynamic>>[],
    });

    expect(find.text('图片'), findsOneWidget);
    expect(find.text('笔记'), findsOneWidget);
    expect(find.text('微课'), findsOneWidget);
    // 默认图片 tab，自定义错题没有题目页也没有图片。
    expect(find.text('暂无题目图片'), findsOneWidget);

    await tester.tap(find.text('笔记'));
    await tester.pumpAndSettle();
    expect(find.text('暂无笔记'), findsOneWidget);

    await tester.tap(find.text('微课'));
    await tester.pumpAndSettle();
    expect(find.text('孙美华微课'), findsOneWidget);
    expect(find.text('点击播放微课'), findsOneWidget);
  });

  testWidgets('没有微课时隐藏微课 tab', (tester) async {
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pump(tester, {
      'questionId': 0,
      'qstPath': '/Question/View/0',
      'extraStems': <String>[],
      'note': '',
      'pictureNote': <String>[],
      'microClassToQuestionList': <Map<String, dynamic>>[],
      'microClassToStudentList': <Map<String, dynamic>>[],
    });

    expect(find.text('图片'), findsOneWidget);
    expect(find.text('笔记'), findsOneWidget);
    expect(find.text('微课'), findsNothing);
  });
}
