import 'package:flutter/foundation.dart';

import '../../data/api/exam_api.dart';

/// 待处理测评数量：底部「测评」tab 的数字角标。
///
/// 与主页「未完成测评」共用同一个数据源（taskListType=1）。主页加载、
/// 切回主页/测评 tab、测评列表刷新时都会同步一次。
class ExamPendingStore extends ChangeNotifier {
  ExamPendingStore._();

  static final ExamPendingStore instance = ExamPendingStore._();

  int _count = 0;
  bool _loading = false;

  int get count => _count;

  /// 从测评接口拉一次待处理总数；失败保留旧值。
  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final pending = await ExamApi.getTasks(1, taskListType: 1);
      applyCount(pending.total > 0 ? pending.total : pending.items.length);
    } catch (_) {
      // 角标是辅助信息，失败不能影响页面其它内容。
    } finally {
      _loading = false;
    }
  }

  /// 已有列表数据时直接回填，避免重复请求。
  void applyCount(int count) {
    final next = count < 0 ? 0 : count;
    if (next == _count) return;
    _count = next;
    notifyListeners();
  }

  void clear() {
    if (_count == 0) return;
    _count = 0;
    notifyListeners();
  }
}
