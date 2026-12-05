/// 插件功能总开关。
///
/// 移动端插件方案暂缓；先把全平台插件入口隐藏，避免拉起插件进程、
/// 注入宿主界面或展示插件账号。
abstract final class PluginFeature {
  static const bool enabled = false;
}
