import 'package:flutter/foundation.dart';

import '../../data/api/column_api.dart';

/// 未读消息总数（公告 + 专栏消息），用于主页「消息」图标的数字角标。
///
/// 消息接口只能按类型分页取列表，没有单独的未读统计；这里各取一页
/// （[window] 条，与 Web 端一致）统计未读。点开消息后本地先减一，
/// 打开消息中心时再拉一次接口校正。
class MessageUnreadStore extends ChangeNotifier {
  MessageUnreadStore._();

  static final MessageUnreadStore instance = MessageUnreadStore._();

  /// 每个类型参与统计的消息条数；更早的消息不计入角标。
  static const int window = 50;

  /// 公告（与消息中心「公告」tab 一致）。
  static const int announcementType = 3;

  /// 专栏/文章更新消息（与消息中心「专栏消息」tab 一致）。
  static const int columnType = 2;

  int _announcementUnread = 0;
  int _columnUnread = 0;
  bool _loading = false;

  int get count => _announcementUnread + _columnUnread;

  int get announcementUnread => _announcementUnread;

  int get columnUnread => _columnUnread;

  /// 拉取两类消息的首屏并统计未读；某一类失败时保留该类旧值。
  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final results = await Future.wait([
        _countUnread(announcementType),
        _countUnread(columnType),
      ]);
      applyCounts(
        announcements: results[0] ?? _announcementUnread,
        columns: results[1] ?? _columnUnread,
      );
    } finally {
      _loading = false;
    }
  }

  Future<int?> _countUnread(int type) async {
    try {
      final result = await ColumnApi.getMyMessageList(
        type: type,
        maxResultCount: window,
      );
      return result.items.where((message) => !message.isRead).length;
    } catch (_) {
      return null;
    }
  }

  /// 用已有数据回填角标（例如列表页自己统计出的未读数）。
  void applyCounts({required int announcements, required int columns}) {
    final nextAnnouncements = announcements < 0 ? 0 : announcements;
    final nextColumns = columns < 0 ? 0 : columns;
    if (nextAnnouncements == _announcementUnread &&
        nextColumns == _columnUnread) {
      return;
    }
    _announcementUnread = nextAnnouncements;
    _columnUnread = nextColumns;
    notifyListeners();
  }

  /// 打开一条未读公告后本地减一，不必等下一次接口刷新。
  void markAnnouncementRead() {
    if (_announcementUnread == 0) return;
    _announcementUnread--;
    notifyListeners();
  }

  /// 打开一条未读专栏消息后本地减一。
  void markColumnRead() {
    if (_columnUnread == 0) return;
    _columnUnread--;
    notifyListeners();
  }

  void clear() {
    if (_announcementUnread == 0 && _columnUnread == 0) return;
    _announcementUnread = 0;
    _columnUnread = 0;
    notifyListeners();
  }
}
