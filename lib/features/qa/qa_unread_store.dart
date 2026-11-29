import 'package:flutter/foundation.dart';

import '../../data/api/quora_api.dart';
import '../../data/models/quora.dart';

/// 随身答未读总数：主页/分类接口返回的 Primary 未读数之和。
///
/// AppShell 监听它显示底部问答 tab 的数字角标；QaPage 拿到新 catalogs 时
/// 也会同步一次。
class QaUnreadStore extends ChangeNotifier {
  QaUnreadStore._();

  static final QaUnreadStore instance = QaUnreadStore._();

  int _count = 0;
  bool _loading = false;

  int get count => _count;

  /// 用 GetCatalogs 的结果更新角标总数（只算 primary 未读）。
  void applyCatalogs(List<QuoraCatalog> catalogs) {
    final next = catalogs.fold<int>(
      0,
      (sum, catalog) => sum + catalog.newPrimaryMsgCount,
    );
    if (next == _count) return;
    _count = next;
    notifyListeners();
  }

  /// 主动拉一次 catalogs，用于主页展示 / 从问答返回后刷新。
  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final catalogs = await QuoraApi.getCatalogs();
      applyCatalogs(catalogs);
    } catch (_) {
      // 失败保留旧值，不影响主页其它内容。
    } finally {
      _loading = false;
    }
  }

  void clear() {
    if (_count == 0) return;
    _count = 0;
    notifyListeners();
  }
}
