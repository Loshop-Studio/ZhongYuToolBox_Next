import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/storage/local_store.dart';

/// 一个 中育账号绑定的领创设备。
class LinspirerBinding {
  const LinspirerBinding({
    this.swdid = '',
    this.model = '',
    this.studentId = '',
  });

  /// 未绑定。
  static const LinspirerBinding none = LinspirerBinding();

  final String swdid;
  final String model;

  /// 领创返回的学生 ID，算管理员密码需要；只有拿到过才会存下来。
  final String studentId;

  bool get isBound => swdid.isNotEmpty;

  factory LinspirerBinding.fromJson(Map<String, dynamic> json) {
    return LinspirerBinding(
      swdid: (json['swdid'] ?? '').toString(),
      model: (json['model'] ?? '').toString(),
      studentId: (json['studentId'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'swdid': swdid,
    'model': model,
    'studentId': studentId,
  };
}

/// 领创绑定信息的本地仓库：每个账号（`origin|userId`）一份，互不覆盖。
///
/// 旧版本只在 settings.json 里存一份全局绑定
/// （`linspirer_swdid` / `linspirer_model` / `linspirer_studentId`），
/// 升级后第一次读取时迁移给当时打开领创页的账号并删除旧键。
class LinspirerBindingStore {
  LinspirerBindingStore._() : _store = LocalStore.instance;

  /// 测试用：注入一个内存版 LocalStore。
  @visibleForTesting
  LinspirerBindingStore.withStore(LocalStore store) : _store = store;

  static final LinspirerBindingStore instance = LinspirerBindingStore._();

  static const String keyPrefix = 'linspirer_binding';
  static const String legacySwdidKey = 'linspirer_swdid';
  static const String legacyModelKey = 'linspirer_model';
  static const String legacyStudentIdKey = 'linspirer_studentId';

  final LocalStore _store;

  /// 某账号在 settings.json 里的绑定键。
  static String keyFor(String accountKey) => '$keyPrefix:$accountKey';

  /// 读取账号的绑定信息；没有绑定时返回 [LinspirerBinding.none]。
  Future<LinspirerBinding> load(String accountKey) async {
    if (accountKey.isEmpty) return LinspirerBinding.none;
    final stored = _decode(_store.getString(keyFor(accountKey)));
    if (stored != null) return stored;

    final legacy = _readLegacy();
    if (legacy == null) return LinspirerBinding.none;
    // 旧的全局绑定只能归一个账号：给第一个打开领创页的账号，
    // 然后清掉旧键，避免其他账号继续共用。
    await save(accountKey, legacy);
    await _clearLegacy();
    return legacy;
  }

  /// 保存账号的绑定信息；设备号为空视为解除绑定。
  Future<void> save(String accountKey, LinspirerBinding binding) async {
    if (accountKey.isEmpty) return;
    if (!binding.isBound) {
      await clear(accountKey);
      return;
    }
    await _store.setString(keyFor(accountKey), jsonEncode(binding.toJson()));
  }

  /// 删除账号的绑定信息。
  Future<void> clear(String accountKey) async {
    if (accountKey.isEmpty) return;
    await _store.removeString(keyFor(accountKey));
  }

  LinspirerBinding? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return LinspirerBinding.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // 内容损坏时按未绑定处理，重新绑定即可覆盖。
    }
    return null;
  }

  LinspirerBinding? _readLegacy() {
    final swdid = _store.getString(legacySwdidKey) ?? '';
    if (swdid.isEmpty) return null;
    return LinspirerBinding(
      swdid: swdid,
      model: _store.getString(legacyModelKey) ?? '',
      studentId: _store.getString(legacyStudentIdKey) ?? '',
    );
  }

  Future<void> _clearLegacy() async {
    await _store.removeString(legacySwdidKey);
    await _store.removeString(legacyModelKey);
    await _store.removeString(legacyStudentIdKey);
  }
}
