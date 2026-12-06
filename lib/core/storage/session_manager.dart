import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../data/models/account.dart';
import '../../data/models/session.dart';
import '../../data/models/sms_verification.dart';
import '../config/app_config.dart';
import '../plugins/plugin_manager.dart';
import '../plugins/plugin_models.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../../data/api/auth_api.dart';
import '../../data/api/tb_api.dart';
import 'local_store.dart';

/// 账号与会话管理（复刻 src/stores/auth.ts，并扩展为多账号）
class SessionManager extends ChangeNotifier {
  SessionManager._();

  static final SessionManager instance = SessionManager._();

  Session session = Session();
  List<Account> accounts = <Account>[];
  Account? currentAccount;

  bool _ready = false;
  bool _busy = false;
  String _busyText = '';
  String? _lastError;
  String? _blockMessage;

  /// TB 令牌（10 分钟有效，懒获取）
  String _tbToken = '';
  DateTime? _tbTokenExpire;
  String _tbTokenError = '';
  String _tbInfoError = '';

  /// 最近一次取 TB 令牌 / 账号信息失败的原因（成功时为空串）
  String get tbTokenError => _tbTokenError;
  String get tbInfoError => _tbInfoError;

  Timer? _refreshTimer;
  Future<bool>? _recovering;

  /// 最近一次因「新设备短信验证」被拦下的登录，供登录页弹验证码框。
  SmsVerificationRequired? _pendingSmsChallenge;

  /// 验证码发送时间（key = `server|userId`），用于本地 60 秒冷却。
  final Map<String, DateTime> _smsCodeSentAt = <String, DateTime>{};

  /// 服务端限制发送频率，本地再做一层冷却，避免连点重复发短信。
  static const Duration smsCodeCooldown = Duration(seconds: 60);

  SmsVerificationRequired? get pendingSmsChallenge => _pendingSmsChallenge;

  bool get ready => _ready;
  bool get busy => _busy;
  String get busyText => _busyText;
  String? get lastError => _lastError;

  bool get isLoggedIn => session.isTokenValid;
  bool get hasAccounts => accounts.isNotEmpty;

  /// 命中封禁时的全屏提示文案（新版本不再有封禁，保留字段兼容旧调用）
  String? get blockMessage => _blockMessage;

  /// 当前 TB 令牌（可能为空）
  String get tbToken => _tbToken;

  String get displayName {
    if (session.displayName.isNotEmpty) return session.displayName;
    final cached = currentAccount?.displayName ?? '';
    return cached.isNotEmpty ? cached : '未登录';
  }

  String get schoolLabel {
    if (session.schoolName.isNotEmpty) return session.schoolName;
    final cached = currentAccount?.schoolLabel ?? '';
    return cached.isNotEmpty ? cached : '';
  }

  /// 本地数据按账号隔离用的键：`origin|userId`（与 [Account.id] 一致）。
  ///
  /// 账号列表丢失但会话还在时，退回用会话里的学校地址 + 用户名，
  /// 保证同一个账号前后读到的还是同一份数据。
  String get accountKey {
    final account = currentAccount;
    if (account != null) return account.id;
    final userName = session.userName;
    if (userName.isEmpty) return '';
    return '${Account.originOf(session.apiBaseUrl)}|$userName';
  }

  Future<void> bootstrap() async {
    await LocalStore.instance.init();
    _loadAccounts(await LocalStore.instance.readSecret(LocalStore.keyAccounts));
    final rawSession = await LocalStore.instance.readSecret(
      LocalStore.keySession,
    );
    if (rawSession != null && rawSession.isNotEmpty) {
      try {
        session = Session.fromJson(
          Map<String, dynamic>.from(jsonDecode(rawSession) as Map),
        );
      } catch (_) {
        session = Session();
      }
    }
    final lastId = LocalStore.instance.getString(LocalStore.keyLastAccount);
    currentAccount =
        _findAccount(lastId) ?? (accounts.isNotEmpty ? accounts.first : null);
    _ready = true;
    startAutoRefresh();
    notifyListeners();
  }

  Account? _findAccount(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final account in accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  void _loadAccounts(String? raw) {
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        accounts = decoded
            .whereType<Map>()
            .map((e) => Account.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {
      accounts = <Account>[];
    }
  }

  Future<void> _persistAccounts() async {
    await LocalStore.instance.writeSecret(
      LocalStore.keyAccounts,
      jsonEncode(accounts.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _persistSession() async {
    await LocalStore.instance.writeSecret(
      LocalStore.keySession,
      jsonEncode(session.toJson()),
    );
  }

  /// 学校发现
  Future<DiscoverResult> discoverSchool(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) throw ApiException('请输入学校代码');
    final data = await ApiClient.instance.request(
      '${AppConfig.discoveryBase}/${Uri.encodeComponent(trimmed)}',
      skipAuth: true,
      skipRecover: true,
    );
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : <String, dynamic>{};
    final result = DiscoverResult.fromJson(map);
    if (!result.isValid) {
      throw ApiException('学校代码「$trimmed」不存在或该校服务暂不可用');
    }
    return result;
  }

  /// 登录（并写入账号列表）。
  ///
  /// 服务端判定为新设备时第一次登录不会返回令牌，而是 `needSmsVerification`
  /// 为真；此时抛 [SmsVerificationRequired]，由调用方先调
  /// [requestDeviceSmsCode] 发送验证码，再带 `smsVerificationCode` 重新登录。
  Future<Account> login({
    required String schoolCode,
    required String schoolName,
    required String userName,
    required String password,
    String webServer = '',
    String smsVerificationCode = '',
    bool silent = false,
  }) async {
    final account = userName.trim();
    if (account.isEmpty) throw ApiException('请输入用户名');
    if (password.isEmpty) throw ApiException('请输入密码');

    _pendingSmsChallenge = null;
    _setBusy(true, silent ? '正在登录…' : '正在登录…');
    try {
      final discover = await discoverSchool(schoolCode);
      final server = discover.server;

      final attempt = await AuthApi.login(
        server: server,
        userName: account,
        password: password,
        smsCode: smsVerificationCode,
      );

      if (!attempt.hasToken) {
        final challenge = SmsVerificationRequired(
          userId: attempt.userId,
          mobile: attempt.mobile,
          server: server,
          userName: account,
          schoolCode: schoolCode,
          schoolName: schoolName,
          webServer: discover.webServer.isNotEmpty
              ? discover.webServer
              : webServer,
        );
        if (attempt.needSmsVerification && smsVerificationCode.isEmpty) {
          _pendingSmsChallenge = challenge;
          throw challenge;
        }
        if (attempt.needSmsVerification) {
          throw ApiException('短信验证码不正确或已过期，请重新获取');
        }
        throw ApiException('登录失败：服务端没有返回登录令牌，请稍后重试');
      }

      session
        ..clear()
        ..apiBaseUrl = server
        ..webServer = discover.webServer.isNotEmpty
            ? discover.webServer
            : webServer
        ..schoolCode = schoolCode
        ..schoolName = schoolName
        ..userName = account;
      _applyToken(attempt);

      final info = await _fetchUserInfo(server);
      session
        ..realName = (info['realName'] ?? '').toString()
        ..photo = (info['photo'] ?? '').toString()
        ..userId = (info['userId'] ?? info['id'] ?? '').toString();

      final effectiveSchoolName = _resolveSchoolName(
        code: schoolCode,
        discoverName: discover.name,
        fallback: schoolName,
      );

      final newAccount = Account(
        schoolCode: schoolCode,
        schoolName: effectiveSchoolName,
        userName: account,
        password: password,
        apiBaseUrl: server,
        webServer: session.webServer,
        realName: session.realName,
        photo: session.photo,
        userId: session.userId,
        lastLoginAt: DateTime.now(),
      );

      final index = accounts.indexWhere((e) => e.id == newAccount.id);
      if (index >= 0) {
        accounts[index] = newAccount;
      } else {
        accounts = [newAccount, ...accounts];
      }
      currentAccount = newAccount;
      session.schoolName = effectiveSchoolName;

      await _persistAccounts();
      await _persistSession();
      await LocalStore.instance.setString(
        LocalStore.keyLastAccount,
        newAccount.id,
      );

      // 使用上报（每天最多一次；上报失败不影响主流程，也不再做封禁判定）
      await _logUsageDaily();
      // 顺手换一个 TB 令牌，供「使用时长 / 问题反馈」使用（失败不影响登录）
      unawaited(ensureTbToken());

      _lastError = null;
      startAutoRefresh();
      notifyListeners();
      return newAccount;
    } finally {
      _setBusy(false);
    }
  }

  /// 发送「新设备登录」短信验证码。
  ///
  /// 返回距离下次可重发的秒数：`0` 表示本次已发出，正数表示处于本地冷却中
  /// （这次没有真正请求服务端）。服务端本身也有频率限制，所以不绕过冷却。
  Future<int> requestDeviceSmsCode(SmsVerificationRequired challenge) async {
    final key = '${challenge.server}|${challenge.userId}';
    final sentAt = _smsCodeSentAt[key];
    if (sentAt != null) {
      final left = smsCodeCooldown - DateTime.now().difference(sentAt);
      if (!left.isNegative) return left.inSeconds + 1;
    }
    if (challenge.userId <= 0) {
      throw ApiException('服务端没有返回用户 id，无法发送短信验证码');
    }
    await AuthApi.sendNewDeviceSmsCode(
      server: challenge.server,
      userId: challenge.userId,
    );
    _smsCodeSentAt[key] = DateTime.now();
    _pendingSmsChallenge = challenge;
    return 0;
  }

  /// 每日上报一次登录（并做封禁检查）。
  ///
  /// 规则：当天首次调用才真正请求服务器；当天内重复调用直接跳过。
  /// 触发点统一在 [login]（手动登录 / 自动重登 / 401 恢复都会经过），
  /// 因此「只要用户当天用了 App」就会在登录成功时上报一次，且每天不超过一次。
  static const String _kLastLoginReport = 'zy_last_login_report';

  Future<void> _logUsageDaily() async {
    final account = currentAccount;
    if (account == null) return;
    final today = _todayKey();
    if (LocalStore.instance.getString(_kLastLoginReport) == today) return;
    try {
      await TbApi.logUsage(
        code: account.schoolCode,
        username: account.userName,
        userId: session.userId,
      );
      await LocalStore.instance.setString(_kLastLoginReport, today);
    } catch (_) {
      /* 上报失败不影响主流程 */
    }
  }

  static String _todayKey() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  /// 用当前中育令牌换 TB 令牌（10 分钟），失败返回空串。
  Future<String> ensureTbToken() async {
    final account = currentAccount;
    if (account == null) return '';
    if (_tbToken.isNotEmpty &&
        _tbTokenExpire != null &&
        DateTime.now().isBefore(_tbTokenExpire!)) {
      return _tbToken;
    }
    final zyToken = session.token;
    if (zyToken.isEmpty) {
      _tbTokenError = '本地登录令牌为空，请重新登录';
      return '';
    }
    try {
      final data = await TbApi.getTbToken(
        code: account.schoolCode,
        zytoken: zyToken,
        // 客户端已经把学校 API 解析好了，直接告诉后端，省掉它去 hagateway 的往返
        server: session.apiBaseUrl,
      );
      _tbToken = (data['tbtoken'] ?? '').toString();
      final seconds = (data['expiresIn'] as num?)?.toInt() ?? 600;
      _tbTokenExpire = DateTime.now().add(
        Duration(seconds: seconds > 60 ? seconds - 60 : seconds),
      );
      _tbTokenError = '';
      return _tbToken;
    } on TbApiException catch (error) {
      _tbTokenError = error.message;
      debugPrint('[TB] GetTbToken 失败：${error.code} ${error.message}');
      return '';
    } catch (error) {
      _tbTokenError = '$error';
      debugPrint('[TB] GetTbToken 异常：$error');
      return '';
    }
  }

  /// 我的账号信息（使用总时长等）；拿不到令牌或请求失败返回 null。
  Future<Map<String, dynamic>?> fetchTbInfo() async {
    _tbInfoError = '';
    final token = await ensureTbToken();
    if (token.isEmpty) {
      _tbInfoError = _tbTokenError.isEmpty ? '无法获取 TB 令牌' : _tbTokenError;
      return null;
    }
    try {
      return await TbApi.getTbInfo(token);
    } on TbApiException catch (error) {
      _tbInfoError = error.message;
      debugPrint('[TB] GetTbInfo 失败：${error.code} ${error.message}');
      return null;
    } catch (error) {
      _tbInfoError = '$error';
      debugPrint('[TB] GetTbInfo 异常：$error');
      return null;
    }
  }

  String _resolveSchoolName({
    required String code,
    required String discoverName,
    required String fallback,
  }) {
    final lower = discoverName.toLowerCase();
    final meaningful =
        discoverName.isNotEmpty &&
        lower != 'unknown' &&
        lower != code.toLowerCase();
    if (meaningful) return discoverName;
    if (fallback.isNotEmpty) return fallback;
    return code.toUpperCase();
  }

  Future<Map<String, dynamic>> _fetchUserInfo(String server) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/User/GetInfoAsync',
      baseUrl: server,
      skipRecover: true,
    );
    final result = data is Map ? data['result'] : null;
    return result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
  }

  void _applyToken(LoginResponse attempt) {
    session
      ..token = attempt.accessToken
      ..refreshToken = attempt.refreshToken
      ..tokenExpire = DateTime.now().add(
        Duration(seconds: attempt.expireInSeconds),
      )
      ..refreshExpire = DateTime.now().add(
        Duration(seconds: attempt.refreshExpireInSeconds),
      );
  }

  /// 用本地凭据自动登录（打开应用 / 切换用户 / token 失效）
  Future<bool> autoLogin({String smsVerificationCode = ''}) async {
    final account = currentAccount;
    if (account == null) return false;
    _pendingSmsChallenge = null;
    try {
      await login(
        schoolCode: account.schoolCode,
        schoolName: account.schoolName,
        userName: account.userName,
        password: account.password,
        webServer: account.webServer,
        smsVerificationCode: smsVerificationCode,
        silent: true,
      );
      return true;
    } on SmsVerificationRequired catch (challenge) {
      // 后台自动登录不主动发短信：交给用户点击账号后在验证码弹窗里发送。
      _pendingSmsChallenge = challenge;
      _lastError = _smsChallengeText(challenge);
      notifyListeners();
      return false;
    } catch (e) {
      _lastError = errorText(e);
      notifyListeners();
      return false;
    }
  }

  String _smsChallengeText(SmsVerificationRequired challenge) =>
      '${challenge.message}（验证码会发送到 ${challenge.mobileLabel}）';

  /// 用插件登录提供方创建账号，并直接写入主账号列表/会话。
  Future<Account> loginWithProvider(
    RegisteredPluginProvider registration, {
    Map<String, Object?> input = const <String, Object?>{},
  }) async {
    _setBusy(true, '正在登录插件账号…');
    try {
      final auth = await PluginManager.instance.requestAuth(
        registration,
        input,
      );
      final token = (auth['token'] ?? '').toString();
      if (token.isEmpty) throw ApiException('插件没有返回 token');
      final now = DateTime.now();
      final displayName =
          (auth['displayName'] ??
                  auth['userName'] ??
                  registration.provider.name)
              .toString();
      session
        ..clear()
        ..token = token
        ..apiBaseUrl = (auth['apiBaseUrl'] ?? '').toString()
        ..webServer = ''
        ..userName = (auth['userName'] ?? registration.provider.name).toString()
        ..realName = displayName
        ..userId = (auth['userId'] ?? '').toString()
        ..schoolCode = 'plugin:${registration.plugin.manifest.id}'
        ..schoolName = registration.provider.name
        ..tokenExpire = now.add(const Duration(hours: 1));

      final account = Account(
        schoolCode: session.schoolCode,
        schoolName: session.schoolName,
        userName: session.userName,
        password: '',
        apiBaseUrl: session.apiBaseUrl,
        realName: session.realName,
        userId: session.userId,
        providerPluginId: registration.plugin.manifest.id,
        providerId: registration.provider.id,
        providerInput: Map<String, Object?>.from(input),
        lastLoginAt: now,
      );
      final index = accounts.indexWhere((item) => item.id == account.id);
      if (index >= 0) {
        accounts[index] = account;
      } else {
        accounts = [account, ...accounts];
      }
      currentAccount = account;
      await _persistAccounts();
      await _persistSession();
      startAutoRefresh();
      notifyListeners();
      return account;
    } catch (error) {
      _lastError = errorText(error);
      notifyListeners();
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  /// 重新向插件要 token/apiHost，并更新当前会话。
  Future<bool> refreshPluginAccount(Account account) async {
    if (!account.isPluginProvider) return false;
    final registration = PluginManager.instance.authProviders
        .where(
          (item) =>
              item.plugin.manifest.id == account.providerPluginId &&
              item.provider.id == account.providerId,
        )
        .firstOrNull;
    if (registration == null) {
      _lastError = '插件或登录提供方已不存在';
      notifyListeners();
      return false;
    }
    try {
      final auth = await PluginManager.instance.requestAuth(
        registration,
        account.providerInput,
      );
      final token = (auth['token'] ?? '').toString();
      if (token.isEmpty) throw ApiException('插件没有返回 token');
      final displayName =
          (auth['displayName'] ?? auth['userName'] ?? account.displayName)
              .toString();
      final updated = account.copyWith(
        realName: displayName,
        userId: (auth['userId'] ?? account.userId).toString(),
      );
      final index = accounts.indexWhere((item) => item.id == account.id);
      if (index >= 0) {
        accounts[index] = updated;
      }
      if (currentAccount?.id == account.id) {
        currentAccount = updated;
        session
          ..token = token
          ..apiBaseUrl = (auth['apiBaseUrl'] ?? session.apiBaseUrl).toString()
          ..realName = displayName
          ..userId = updated.userId
          ..tokenExpire = DateTime.now().add(const Duration(hours: 1));
        await _persistSession();
      }
      await _persistAccounts();
      startAutoRefresh();
      notifyListeners();
      return true;
    } catch (error) {
      _lastError = errorText(error);
      notifyListeners();
      return false;
    }
  }

  Future<bool> _autoLoginPlugin(Account account) async {
    return refreshPluginAccount(account);
  }

  Future<bool> switchAccount(
    Account account, {
    String smsVerificationCode = '',
  }) async {
    final ok = await autoLoginFor(
      account,
      smsVerificationCode: smsVerificationCode,
    );
    return ok;
  }

  Future<bool> autoLoginFor(
    Account account, {
    String smsVerificationCode = '',
  }) async {
    currentAccount = account;
    notifyListeners();
    return autoLogin(smsVerificationCode: smsVerificationCode);
  }

  Future<Account?> editAccount(
    Account account, {
    String? realName,
    String? photo,
  }) async {
    final index = accounts.indexWhere((e) => e.id == account.id);
    if (index < 0) return null;
    final updated = accounts[index].copyWith(realName: realName, photo: photo);
    accounts[index] = updated;
    if (currentAccount?.id == updated.id) currentAccount = updated;
    if (currentAccount?.id == updated.id) {
      session
        ..realName = realName ?? session.realName
        ..photo = photo ?? session.photo;
      await _persistSession();
    }
    await _persistAccounts();
    notifyListeners();
    return updated;
  }

  /// 改密成功后把新密码写回本机账号。
  ///
  /// 账号列表里的密码是自动登录与 401 恢复用的，不同步的话改完密码
  /// 下一次自动登录就会拿旧密码登录失败。
  Future<void> updateSavedPassword(String password) async {
    final account = currentAccount;
    if (account == null) return;
    final index = accounts.indexWhere((e) => e.id == account.id);
    if (index < 0) return;
    final updated = accounts[index].copyWith(password: password);
    accounts[index] = updated;
    currentAccount = updated;
    await _persistAccounts();
    notifyListeners();
  }

  Future<void> removeAccount(Account account) async {
    accounts = accounts.where((e) => e.id != account.id).toList();
    if (currentAccount?.id == account.id) {
      currentAccount = accounts.isNotEmpty ? accounts.first : null;
      await clearSession();
    }
    await _persistAccounts();
    notifyListeners();
  }

  /// 刷新 token
  Future<bool> refreshSession() async {
    if (session.refreshToken.isEmpty) return false;
    try {
      final data = await ApiClient.instance.request(
        '/api/TokenAuth/RefreshToken',
        method: 'POST',
        baseUrl: session.apiBaseUrl,
        skipAuth: true,
        skipRecover: true,
        headers: {
          'refreshtoken': session.refreshToken,
          'Authorization': 'Bearer ${session.token}',
        },
      );
      final attempt = AuthApi.parseLoginResponse(data);
      if (!attempt.hasToken) return false;
      _applyToken(attempt);
      await _persistSession();
      notifyListeners();
      return true;
    } catch (_) {
      /* 交给上层兜底重登 */
    }
    return false;
  }

  /// 插件打开页面前调用：确保交给插件的是当前最新且有效的 token。
  Future<bool> ensureValidSession() async {
    if (session.isTokenValid && !session.shouldRefresh) return true;
    if (session.canRefresh && await refreshSession()) return true;
    if (currentAccount != null) return autoLogin();
    return session.isTokenValid;
  }

  /// 401 恢复：先刷新，再自动重登（并发只执行一次）
  Future<bool> recoverSession() async {
    final running = _recovering;
    if (running != null) return running;
    final future = _doRecover();
    _recovering = future;
    try {
      return await future;
    } finally {
      _recovering = null;
    }
  }

  Future<bool> _doRecover() async {
    if (await refreshSession()) return true;
    final account = currentAccount;
    if (account == null) return false;
    _pendingSmsChallenge = null;
    try {
      await login(
        schoolCode: account.schoolCode,
        schoolName: account.schoolName,
        userName: account.userName,
        password: account.password,
        webServer: account.webServer,
        silent: true,
      );
      return true;
    } on SmsVerificationRequired catch (challenge) {
      _pendingSmsChallenge = challenge;
      _lastError = _smsChallengeText(challenge);
      return false;
    } catch (e) {
      _lastError = errorText(e);
      return false;
    }
  }

  Future<void> clearSession() async {
    session.clear();
    _pendingSmsChallenge = null;
    _stopAutoRefresh();
    await LocalStore.instance.deleteSecret(LocalStore.keySession);
    notifyListeners();
  }

  /// 退出登录（保留账号，便于下次一键切换）
  Future<void> logout() async {
    await clearSession();
  }

  void startAutoRefresh() {
    _stopAutoRefresh();
    _refreshTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (session.token.isEmpty) return;
      if (session.shouldRefresh && session.canRefresh) {
        refreshSession();
      }
    });
  }

  void _stopAutoRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  void _setBusy(bool value, [String text = '']) {
    _busy = value;
    _busyText = text;
    notifyListeners();
  }

  void clearError() {
    _lastError = null;
    notifyListeners();
  }

  void clearBlock() {
    if (_blockMessage == null) return;
    _blockMessage = null;
    notifyListeners();
  }
}
