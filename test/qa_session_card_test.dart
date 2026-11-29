import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';
import 'package:zhongyu_toolbox/features/qa/qa_session_card.dart';

void main() {
  testWidgets('收藏按钮固定在卡片右上角，且不会触发整卡点击', (tester) async {
    var opened = 0;
    var toggled = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: QaSessionCard(
              session: QuoraSession(
                id: '1',
                askUserName: '测试同学',
                askUserPhoto: '',
                summary: '这是一条测试问题',
                snapshot: '',
                topicName: '数学',
                className: '高三',
                unRead: false,
              ),
              onTap: () => opened++,
              collected: false,
              onToggleCollect: () => toggled++,
            ),
          ),
        ),
      ),
    );

    final card = tester.getRect(find.byType(Card));
    final button = tester.getRect(find.byType(IconButton));
    expect(button.top - card.top, lessThan(12));
    expect(card.right - button.right, lessThan(12));
    expect(button.center.dy, lessThan(card.center.dy));

    await tester.tap(find.byIcon(Icons.star_border));
    await tester.pump();
    expect(toggled, 1);
    expect(opened, 0);
  });

  testWidgets('普通列表不传收藏回调时不显示星标', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QaSessionCard(
            session: QuoraSession(
              id: '2',
              askUserName: '测试同学',
              askUserPhoto: '',
              summary: '普通问题',
              snapshot: '',
              topicName: '语文',
              className: '高三',
              unRead: false,
            ),
            onTap: () {},
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.star_border), findsNothing);
    expect(find.byIcon(Icons.star), findsNothing);
  });

  testWidgets('多选模式右上角显示勾选标记，长按可切换选中', (tester) async {
    var longPressed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: QaSessionCard(
              session: QuoraSession(
                id: '3',
                askUserName: '测试同学',
                askUserPhoto: '',
                summary: '待移动的问题',
                snapshot: '',
                topicName: '数学',
                className: '高三',
                unRead: false,
              ),
              onTap: () {},
              selecting: true,
              selected: true,
              onLongPress: () => longPressed++,
            ),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byIcon(Icons.star_border), findsNothing);
    expect(find.byType(IconButton), findsNothing);

    await tester.longPress(find.byType(Card));
    expect(longPressed, 1);
  });

  testWidgets('多选未选中时显示空心勾选圈', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QaSessionCard(
            session: QuoraSession(
              id: '4',
              askUserName: '测试同学',
              askUserPhoto: '',
              summary: '未选中的问题',
              snapshot: '',
              topicName: '英语',
              className: '高三',
              unRead: false,
            ),
            onTap: () {},
            selecting: true,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsNothing);
  });
}
