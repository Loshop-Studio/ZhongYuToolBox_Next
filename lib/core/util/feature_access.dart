import '../storage/session_manager.dart';

/// 仅向指定账号展示的便捷功能入口。
///
/// 名单由 TBT 下发（`/v2/Public/AppConfig` 的 `uploadWhitelist`），原本硬编码 24wuyixuan。
/// 这里只控制界面可见性，不作为安全隔离；账号数据仍受服务端权限约束。
abstract final class FeatureAccess {
  /// 兜底名单：还没拿到 TBT 配置时使用。
  static const String ownerUserName = '24wuyixuan';

  /// TBT 下发的白名单；null 表示尚未拿到（退回默认的 24wuyixuan）。
  static Set<String>? _whitelist;

  /// 用 TBT 下发的名单覆盖（空列表就是「没人能用」）。
  static void configure(Iterable<String> names) {
    _whitelist = names.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
  }

  /// 测试 / 退出登录时恢复默认。
  static void reset() => _whitelist = null;

  /// 纯函数判断，方便测试和复用。
  static bool isOwnerUserName(String userName) {
    final name = userName.trim();
    if (name.isEmpty) return false;
    final list = _whitelist;
    if (list == null) return name == ownerUserName;
    return list.contains(name);
  }

  /// 当前登录用户是否能看到仅指定账号可见的功能入口。
  static bool get canSeeOwnerOnlyFeatures =>
      isOwnerUserName(SessionManager.instance.session.userName);
}
