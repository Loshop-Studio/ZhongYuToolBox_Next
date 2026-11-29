import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'message_unread_store.dart';

/// 主页 AppBar 的「消息」入口：有未读时显示数字角标。
class MessageBadgeButton extends StatelessWidget {
  const MessageBadgeButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: MessageUnreadStore.instance,
      builder: (context, _) {
        final unread = MessageUnreadStore.instance.count;
        return IconButton(
          tooltip: unread > 0 ? '消息（$unread 条未读）' : '消息',
          icon: Badge.count(
            count: unread,
            isLabelVisible: unread > 0,
            child: const Icon(Icons.notifications_none),
          ),
          onPressed: () => context.push('/messages'),
        );
      },
    );
  }
}
