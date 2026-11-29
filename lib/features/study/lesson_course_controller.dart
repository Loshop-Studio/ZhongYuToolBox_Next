import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import '../../data/api/lesson_api.dart';
import '../../data/models/lesson.dart';

/// 课程详情数据源。抽一层方便测试 / 复用其它接口，默认落在 [LessonApi]。
class LessonCourseApi {
  const LessonCourseApi();

  Future<LessonCourseDetail> loadDetail(
    int courseId, {
    required bool isVerify,
  }) => LessonApi.getCourseDetail(courseId, isVerify: isVerify);

  Future<void> learn(int courseId) => LessonApi.learnCourse(courseId);

  Future<void> unlearn(int courseId) => LessonApi.unlearnCourse(courseId);
}

/// 优客畅学课程详情 + 订阅状态。
///
/// 公开课程先用 `isVerify=false` 预览；服务端表明已经订阅时再补一次
/// `isVerify=true` 的校验请求。订阅 / 取消订阅先在本地乐观更新，再后台
/// 同步服务端数据，按钮点完立刻有反馈。
class LessonCourseController extends ChangeNotifier {
  LessonCourseController({
    required this.courseId,
    bool isVerify = true,
    LessonCourseApi api = const LessonCourseApi(),
  }) : _isVerify = isVerify,
       _api = api;

  final int courseId;
  final LessonCourseApi _api;

  LessonCourseDetail? _detail;
  List<LessonCatalog>? _catalogs;

  bool _loading = false;
  bool _loaded = false;
  bool _disposed = false;
  String? _error;
  bool _busy = false;
  bool _isVerify;

  /// 正在进行中的详情请求：重复调用 [load] 复用同一个请求。
  Future<void>? _inFlight;

  /// 详情请求序号：后发的请求才能覆盖状态，避免旧响应回写。
  int _requestSeq = 0;

  LessonCourseDetail? get detail => _detail;
  List<LessonCatalog> get catalogs => _catalogs ?? const <LessonCatalog>[];

  bool get loading => _loading;
  bool get loaded => _loaded;
  bool get busy => _busy;
  String? get error => _error;

  /// 是否已经用 `isVerify=true` 校验过学习权限。
  bool get isVerify => _isVerify;

  bool get isLearning => _detail?.isLearning ?? false;
  bool get isSupervised => _detail?.isSupervised ?? false;
  bool get isPublic => _detail?.isPublic ?? false;

  /// 公开课程未订阅：章节可见但不可进入，需要先订阅。
  bool get locked => _detail?.locked ?? false;

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> load() {
    final running = _inFlight;
    if (running != null) return running;
    return _startFetch();
  }

  Future<void> _startFetch() {
    final future = _fetch();
    _inFlight = future;
    future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
    return future;
  }

  Future<void> _fetch() async {
    if (_disposed) return;
    final seq = ++_requestSeq;
    // 已有内容时后台刷新不切成整页 loading。
    _loading = _detail == null;
    _error = null;
    _notify();
    try {
      final detail = await _loadDetail();
      if (_disposed || seq != _requestSeq) return;
      _detail = detail;
      _catalogs = detail.catalogs;
      _loaded = true;
      _error = null;
    } catch (e) {
      if (_disposed || seq != _requestSeq) return;
      // 后台刷新失败时保留旧数据，避免把正在看的页面切成错误态。
      if (_detail == null) _error = errorText(e);
    } finally {
      if (!_disposed && seq == _requestSeq) {
        _loading = false;
        _notify();
      }
    }
  }

  /// 取详情，并处理公开课程的订阅校验：
  /// - `isVerify=true` 但服务端返回 1022：退回 `isVerify=false` 预览；
  /// - `isVerify=false` 但服务端表示已订阅：补一次 `isVerify=true` 校验。
  Future<LessonCourseDetail> _loadDetail() async {
    LessonCourseDetail detail;
    try {
      detail = await _api.loadDetail(courseId, isVerify: _isVerify);
    } on LessonUnauthorizedException {
      if (!_isVerify) rethrow;
      // 在学列表里的课程可能已经失去授权：退回公开预览，让用户重新订阅。
      _isVerify = false;
      detail = await _api.loadDetail(courseId, isVerify: false);
    }
    if (!_isVerify && detail.isLearning) {
      _isVerify = true;
      try {
        detail = await _api.loadDetail(courseId, isVerify: true);
      } on LessonUnauthorizedException {
        // 服务端还没认可订阅时保留预览数据。
        _isVerify = false;
      }
    }
    return detail;
  }

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    await load();
    if (!_loaded) {
      throw ApiException(_error ?? '课程信息加载失败');
    }
  }

  /// 订阅公开课程。
  Future<void> subscribe() async {
    if (_busy) return;
    await _ensureLoaded();
    if (_disposed) return;
    final previous = _detail;
    if (previous == null || previous.isLearning) return;

    _busy = true;
    _notify();
    try {
      await _api.learn(courseId);
      if (_disposed) return;
      _isVerify = true;
      _detail = previous.copyWith(isLearning: true);
      _error = null;
      _notify();
      await _sync(expectedLearning: true);
    } catch (e) {
      if (!_disposed) {
        _detail = previous;
        _notify();
      }
      rethrow;
    } finally {
      if (!_disposed) {
        _busy = false;
        _notify();
      }
    }
  }

  /// 取消订阅。
  Future<void> unsubscribe() async {
    if (_busy) return;
    await _ensureLoaded();
    if (_disposed) return;
    final previous = _detail;
    if (previous == null || !previous.isLearning) return;

    _busy = true;
    _notify();
    try {
      await _api.unlearn(courseId);
      if (_disposed) return;
      _isVerify = false;
      _detail = previous.copyWith(isLearning: false);
      _error = null;
      _notify();
      await _sync(expectedLearning: false);
    } catch (e) {
      if (!_disposed) {
        _detail = previous;
        _notify();
      }
      rethrow;
    } finally {
      if (!_disposed) {
        _busy = false;
        _notify();
      }
    }
  }

  /// 变更后同步服务端数据；服务端还没同步或网络失败时保留乐观状态。
  Future<void> _sync({required bool expectedLearning}) async {
    final seq = ++_requestSeq;
    try {
      final detail = await _api.loadDetail(courseId, isVerify: _isVerify);
      if (_disposed || seq != _requestSeq) return;
      if (detail.isLearning != expectedLearning) return;
      _detail = detail;
      _catalogs = detail.catalogs;
      _error = null;
    } catch (_) {
      // 订阅操作本身已经成功，同步失败不回滚乐观状态。
    }
  }
}
