import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/storage/session_manager.dart';
import 'package:zhongyu_toolbox/data/models/mistake_v2.dart';
import 'package:zhongyu_toolbox/features/assessment/mistake_widgets.dart';

MistakeItemV2 _item() => const MistakeItemV2(
  id: '101',
  topicName: '数学',
  source: null,
  title: '测试错题',
  examName: null,
  number: '1',
  stemShoot: '',
  creationTime: '2026-11-20 10:00:00',
  raw: <String, dynamic>{},
);

void main() {
  final session = SessionManager.instance.session;
  tearDown(() => session.userName = '');

  testWidgets('错题操作抽屉里的编辑入口仅白名单账号可见', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) {
            context = ctx;
            return const Scaffold(body: SizedBox.shrink());
          },
        ),
      ),
    );

    session.userName = 'someone-else';
    final hiddenSheet = showMistakeItemSheet(
      context,
      _item(),
      onOpen: () {},
      onChanged: () async {},
    );
    await tester.pumpAndSettle();
    expect(find.text('查看详情'), findsOneWidget);
    expect(find.text('编辑错题'), findsNothing);
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    await hiddenSheet;

    session.userName = '24wuyixuan';
    final visibleSheet = showMistakeItemSheet(
      context,
      _item(),
      onOpen: () {},
      onChanged: () async {},
    );
    await tester.pumpAndSettle();
    expect(find.text('编辑错题'), findsOneWidget);
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    await visibleSheet;
  });
}
