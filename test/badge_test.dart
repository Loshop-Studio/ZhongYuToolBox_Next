import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';
import 'package:zhongyu_toolbox/features/assessment/exam_pending_store.dart';
import 'package:zhongyu_toolbox/features/home/message_badge_button.dart';
import 'package:zhongyu_toolbox/features/home/message_unread_store.dart';
import 'package:zhongyu_toolbox/features/qa/qa_unread_store.dart';
import 'package:zhongyu_toolbox/features/shell/app_shell.dart';

void main() {
  setUp(() {
    ExamPendingStore.instance.clear();
    MessageUnreadStore.instance.clear();
    QaUnreadStore.instance.clear();
  });

  tearDown(() {
    ExamPendingStore.instance.clear();
    MessageUnreadStore.instance.clear();
    QaUnreadStore.instance.clear();
  });

  group('ExamPendingStore', () {
    test('只在实际变化时通知，负数归零', () {
      final store = ExamPendingStore.instance;
      var notified = 0;
      void listener() => notified++;
      store.addListener(listener);
      addTearDown(() => store.removeListener(listener));

      store.applyCount(3);
      store.applyCount(3);
      expect(store.count, 3);
      expect(notified, 1);

      store.applyCount(-5);
      expect(store.count, 0);
      expect(notified, 2);

      store.clear();
      expect(store.count, 0);
      expect(notified, 2);
    });
  });

  group('MessageUnreadStore', () {
    test('未读总数 = 公告 + 专栏消息，负数归零', () {
      final store = MessageUnreadStore.instance;
      store.applyCounts(announcements: 2, columns: 5);
      expect(store.announcementUnread, 2);
      expect(store.columnUnread, 5);
      expect(store.count, 7);

      store.applyCounts(announcements: -1, columns: -2);
      expect(store.count, 0);
    });

    test('点开消息后本地减一，且不会减成负数', () {
      final store = MessageUnreadStore.instance;
      store.applyCounts(announcements: 1, columns: 1);

      store.markAnnouncementRead();
      expect(store.announcementUnread, 0);
      expect(store.columnUnread, 1);
      expect(store.count, 1);

      store.markAnnouncementRead();
      expect(store.count, 1);

      store.markColumnRead();
      store.markColumnRead();
      expect(store.count, 0);
    });

    test('相同数据不重复通知', () {
      final store = MessageUnreadStore.instance;
      store.applyCounts(announcements: 2, columns: 3);
      var notified = 0;
      void listener() => notified++;
      store.addListener(listener);
      addTearDown(() => store.removeListener(listener));

      store.applyCounts(announcements: 2, columns: 3);
      expect(notified, 0);
      store.applyCounts(announcements: 2, columns: 4);
      expect(notified, 1);
      store.markAnnouncementRead();
      expect(notified, 2);
      store.markAnnouncementRead();
      expect(notified, 3);
      // 公告已为 0，再点已读公告不应有变化。
      store.markAnnouncementRead();
      expect(notified, 3);
    });
  });

  testWidgets('主页消息图标显示未读数字角标', (tester) async {
    MessageUnreadStore.instance.applyCounts(announcements: 2, columns: 3);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(appBar: AppBar(actions: const [MessageBadgeButton()])),
      ),
    );

    expect(find.byIcon(Icons.notifications_none), findsOneWidget);
    expect(find.byType(Badge), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.byTooltip('消息（5 条未读）'), findsOneWidget);
  });

  testWidgets('测评 tab 显示待处理数量角标', (tester) async {
    ExamPendingStore.instance.applyCount(3);
    QaUnreadStore.instance.applyCatalogs([
      QuoraCatalog(id: '1', name: 'a', newPrimaryMsgCount: 4),
    ]);

    final router = GoRouter(
      initialLocation: '/a',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => AppShell(navigationShell: shell),
          branches: [
            for (final path in ['/a', '/b', '/c', '/d', '/e'])
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: path,
                    builder: (_, _) => Scaffold(body: Text('page$path')),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    // 测评 3、问答 4 各一个数字角标。
    expect(find.text('3'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.byType(Badge), findsNWidgets(2));
  });
}
