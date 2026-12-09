import 'package:flutter/foundation.dart';

import '../../core/storage/local_store.dart';

/// 移动端打开全局搜索的手势。
///
/// 三指下拉在不少安卓定制系统（MIUI/HyperOS、ColorOS、OriginOS…）上是
/// 系统截屏手势，会同时触发截屏，所以默认改成双指下拉。
enum MobileSearchGesture {
  twoFinger('双指下拉', '推荐；不与系统截屏手势冲突', 2),
  threeFinger('三指下拉', '部分安卓系统会同时触发截屏', 3),
  off('关闭', '只能点主页右上角的搜索按钮', 0);

  const MobileSearchGesture(this.label, this.hint, this.fingers);

  final String label;
  final String hint;

  /// 需要的手指数量；0 表示关闭手势。
  final int fingers;

  static const MobileSearchGesture defaultGesture = twoFinger;

  String get storageValue => switch (this) {
    MobileSearchGesture.twoFinger => 'two',
    MobileSearchGesture.threeFinger => 'three',
    MobileSearchGesture.off => 'off',
  };

  static MobileSearchGesture fromStorage(String? value) {
    switch (value) {
      case 'two':
        return MobileSearchGesture.twoFinger;
      case 'three':
        return MobileSearchGesture.threeFinger;
      case 'off':
        return MobileSearchGesture.off;
    }
    return defaultGesture;
  }
}

/// 全局搜索的偏好设置（持久化到 `LocalStore.settings.json`）。
class GlobalSearchPrefs extends ChangeNotifier {
  GlobalSearchPrefs._();

  static final GlobalSearchPrefs instance = GlobalSearchPrefs._();

  /// 测试用：临时覆盖当前手势，不读写本地设置。
  @visibleForTesting
  static MobileSearchGesture? debugGestureOverride;

  static const String storageKey = 'zy_search_mobile_gesture';

  MobileSearchGesture _gesture = MobileSearchGesture.defaultGesture;

  MobileSearchGesture get mobileGesture =>
      debugGestureOverride ?? _gesture;

  Future<void> init() async {
    await LocalStore.instance.init();
    _gesture = MobileSearchGesture.fromStorage(
      LocalStore.instance.getString(storageKey),
    );
    notifyListeners();
  }

  Future<void> setMobileGesture(MobileSearchGesture gesture) async {
    if (_gesture == gesture) return;
    _gesture = gesture;
    notifyListeners();
    try {
      await LocalStore.instance.setString(storageKey, gesture.storageValue);
    } catch (_) {
      // 写设置失败不影响本次使用，下次启动会回到默认值。
    }
  }
}
