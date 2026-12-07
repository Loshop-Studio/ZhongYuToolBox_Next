import 'package:flutter/foundation.dart';

/// 跨页面请求切换到某个随身答分类。
///
/// 随身答是底部 tab 的常驻页面（`StatefulShellBranch` 会保留状态），
/// 直接 `go('/qa?catalog=…')` 不会重建页面，所以用一个一次性请求通知它。
/// 全局搜索里点「随身答分类」的结果就走这里。
class QaCatalogRequest {
  QaCatalogRequest._();

  static final ValueNotifier<int?> instance = ValueNotifier<int?>(null);

  static void request(int catalogId) {
    if (catalogId <= 0) return;
    instance.value = catalogId;
  }

  /// 取出并清空待处理的分类切换请求。
  static int? consume() {
    final catalogId = instance.value;
    if (catalogId != null) instance.value = null;
    return catalogId;
  }
}
