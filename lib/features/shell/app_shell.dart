import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/responsive/breakpoints.dart';
import '../assessment/exam_pending_store.dart';
import '../home/message_unread_store.dart';
import '../qa/qa_unread_store.dart';

/// 5 tab 外壳：手机 NavigationBar / 桌面 NavigationRail（均为 Material 原生）
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const List<({String label, IconData icon, IconData active})> _items = [
    (label: '资源', icon: Icons.folder_outlined, active: Icons.folder),
    (label: '测评', icon: Icons.assignment_outlined, active: Icons.assignment),
    (label: '主页', icon: Icons.home_outlined, active: Icons.home),
    (label: '学习', icon: Icons.menu_book_outlined, active: Icons.menu_book),
    (label: '问答', icon: Icons.forum_outlined, active: Icons.forum),
  ];

  /// 角标数据源：随身答未读 + 待处理测评。
  static final Listenable _badges = Listenable.merge([
    QaUnreadStore.instance,
    ExamPendingStore.instance,
  ]);

  void _goBranch(int index) {
    // 切 tab 时顺手校正对应角标。
    if (index == 1) {
      unawaited(ExamPendingStore.instance.refresh());
    }
    if (index == 2) {
      unawaited(QaUnreadStore.instance.refresh());
      unawaited(ExamPendingStore.instance.refresh());
      unawaited(MessageUnreadStore.instance.refresh());
    }
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  Widget _tabIcon(
    ({String label, IconData icon, IconData active}) item, {
    required bool selected,
    required int qaUnread,
    required int examPending,
  }) {
    final icon = Icon(selected ? item.active : item.icon);
    final count = switch (item.label) {
      '测评' => examPending,
      '问答' => qaUnread,
      _ => 0,
    };
    if (count <= 0) return icon;
    return Badge.count(count: count, child: icon);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _badges,
      builder: (context, _) {
        final qaUnread = QaUnreadStore.instance.count;
        final examPending = ExamPendingStore.instance.count;
        if (!context.isDesktopLayout) {
          return Scaffold(
            body: navigationShell,
            bottomNavigationBar: NavigationBar(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _goBranch,
              destinations: [
                for (final item in _items)
                  NavigationDestination(
                    icon: _tabIcon(
                      item,
                      selected: false,
                      qaUnread: qaUnread,
                      examPending: examPending,
                    ),
                    selectedIcon: _tabIcon(
                      item,
                      selected: true,
                      qaUnread: qaUnread,
                      examPending: examPending,
                    ),
                    label: item.label,
                  ),
              ],
            ),
          );
        }

        return Scaffold(
          body: Row(
            children: [
              SafeArea(
                child: NavigationRail(
                  selectedIndex: navigationShell.currentIndex,
                  onDestinationSelected: _goBranch,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final item in _items)
                      NavigationRailDestination(
                        icon: _tabIcon(
                          item,
                          selected: false,
                          qaUnread: qaUnread,
                          examPending: examPending,
                        ),
                        selectedIcon: _tabIcon(
                          item,
                          selected: true,
                          qaUnread: qaUnread,
                          examPending: examPending,
                        ),
                        label: Text(item.label),
                      ),
                  ],
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: navigationShell),
            ],
          ),
        );
      },
    );
  }
}
