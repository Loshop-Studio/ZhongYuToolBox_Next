import '../storage/session_manager.dart';

/// 仅向指定账号展示的便捷功能入口。
///
/// 这里只控制界面可见性，不作为安全隔离；账号数据仍受服务端权限约束。
abstract final class FeatureAccess {
  /// 能看到这些入口的用户名。
  static const String ownerUserName = '24wuyixuan';

  /// 纯函数判断，方便测试和复用。
  static bool isOwnerUserName(String userName) =>
      userName.trim() == ownerUserName;

  /// 当前登录用户是否能看到仅指定账号可见的功能入口。
  static bool get canSeeOwnerOnlyFeatures =>
      isOwnerUserName(SessionManager.instance.session.userName);
}
