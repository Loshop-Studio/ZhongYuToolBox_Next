/// 让 MCP 工具无需 import `router.dart` 即可打开 App 内页面。
///
/// 真正的实现由 `app.dart` 在启动完成时绑定，避免 core → router → features
/// 的循环 import 影响静态初始化顺序。
class McpNavigation {
  McpNavigation._();

  static void Function(String location, {bool replace})? go;
  static bool Function()? back;

  static bool get available => go != null;

  static String open(String location, {bool replace = false}) {
    final handler = go;
    if (handler == null) {
      throw StateError('App 页面导航尚未初始化');
    }
    handler(location, replace: replace);
    return location;
  }

  static bool goBack() => back?.call() ?? false;
}
