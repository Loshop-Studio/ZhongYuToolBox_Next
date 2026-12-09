import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/config/app_config.dart';
import '../../core/storage/local_store.dart';

/// 新手引导（OOBE）状态：是否走完、同意的是哪版协议、当前停在第几步。
///
/// 只有「引导」这一件事落盘（settings.json 里的 `zy_oobe`）；
/// 步骤号只放在内存里，用于第 4 步去 `/add-account` 添加账号后
/// 被路由弹回 `/oobe` 时能接着走，不从头再来。
class OobeStore extends ChangeNotifier {
  OobeStore._({bool persist = true}) : _persist = persist;

  /// 测试用：不读写 settings.json。
  @visibleForTesting
  OobeStore.inMemory() : _persist = false;

  static final OobeStore instance = OobeStore._();

  static const String storageKey = 'zy_oobe';

  /// 引导流程（步骤数量/顺序）的结构版本。
  ///
  /// 只在「希望老用户强制重走一遍引导」时才 +1；单纯改协议文本不动它。
  static const int flowVersion = 1;

  /// 当前《中育Toolbox 客户端安装协议》版本。
  ///
  /// 必须与 `assets/legal/client_agreement.txt` 里 `版本:` 一行一致
  /// （由 tool/legal/build_agreement.py 从 installer/c.rtf 生成）。
  static const String agreementVersion = '2.0';

  /// 构建参数 `--dart-define=TB_SKIP_OOBE=true`：开发调试时跳过引导门禁。
  static const bool skipForBuild = bool.fromEnvironment('TB_SKIP_OOBE');

  final bool _persist;

  bool _initialized = false;
  bool _completed = false;
  String _agreedVersion = '';
  DateTime? _agreedAt;
  DateTime? _completedAt;
  int _step = 0;

  /// 是否走完过整个引导。
  bool get completed => _completed;

  /// 上次同意的协议版本；空字符串表示从未同意。
  String get agreedVersion => _agreedVersion;

  DateTime? get agreedAt => _agreedAt;
  DateTime? get completedAt => _completedAt;

  /// 是否已经同意「当前这一版」协议。
  bool get agreementAccepted => _agreedVersion == agreementVersion;

  /// 是否需要走引导：没走完过，或同意的是旧版协议。
  bool get needsOobe =>
      !skipForBuild && (!_completed || !agreementAccepted);

  /// 当前停在第几步（0 基）；超出范围时按 0 处理。
  int get step => _step;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    if (!_persist) return;
    final raw = LocalStore.instance.getString(storageKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final map = Map<String, dynamic>.from(decoded);
      _completed = map['completed'] == true;
      _agreedVersion = (map['agreementVersion'] ?? '').toString();
      _agreedAt = _parseDate(map['agreedAt']);
      _completedAt = _parseDate(map['completedAt']);
    } catch (_) {
      // 存储损坏按「没走过引导」处理，重走一遍即可。
    }
  }

  static DateTime? _parseDate(Object? value) {
    final text = (value ?? '').toString();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text);
  }

  /// 记录当前步骤（只在内存里，不落盘、不广播）。
  void rememberStep(int step) {
    if (step < 0 || step == _step) return;
    _step = step;
  }

  /// 在第 2 步点了「同意并继续」。
  Future<void> acceptAgreement({String version = agreementVersion}) async {
    if (_agreedVersion == version) return;
    _agreedVersion = version;
    _agreedAt = DateTime.now();
    await _persistState();
    notifyListeners();
  }

  /// 引导走完（最后一步「完成」或「跳过」）。
  Future<void> complete() async {
    _completed = true;
    _completedAt = DateTime.now();
    _step = 0;
    await _persistState();
    notifyListeners();
  }

  /// 重新走一遍引导（设置页 / 开发工具页）。
  Future<void> reset() async {
    _completed = false;
    _agreedVersion = '';
    _agreedAt = null;
    _completedAt = null;
    _step = 0;
    if (_persist) {
      await LocalStore.instance.removeString(storageKey);
    }
    notifyListeners();
  }

  Future<void> _persistState() async {
    if (!_persist) return;
    await LocalStore.instance.setString(
      storageKey,
      jsonEncode({
        'flowVersion': flowVersion,
        'completed': _completed,
        'agreementVersion': _agreedVersion,
        'agreedAt': _agreedAt?.toIso8601String() ?? '',
        'completedAt': _completedAt?.toIso8601String() ?? '',
        'appVersion': AppConfig.effectiveVersion,
      }),
    );
  }
}
