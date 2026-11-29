import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import '../../core/storage/session_manager.dart';
import '../../data/api/column_api.dart';
import '../../data/models/column.dart';

/// 文章互动的数据接口。
///
/// 单独抽一层是为了让 [ArticleEngagementController] 可以在测试里替换数据源，
/// 默认实现直接落在 [ColumnApi] 上。
class ArticleEngagementApi {
  const ArticleEngagementApi();

  Future<ColumnPageDetail> loadDetail(int pageId) =>
      ColumnApi.getPageDetail(pageId);

  Future<List<ColumnCatalog>> loadCatalogs() => ColumnApi.getSpecialCatalog();

  Future<void> addStar(int pageId) => ColumnApi.addStar(pageId);

  Future<void> removeStar(int pageId) => ColumnApi.removeStar(pageId);

  Future<void> collect({required int catalogId, required int pageId}) =>
      ColumnApi.collectSpecialPage(catalogId: catalogId, specialPageId: pageId);

  Future<void> uncollect(int collectionId) =>
      ColumnApi.unCollectSpecialPage(collectionId);
}

/// 在线专栏文章的互动状态（点赞 / 收藏 / 评论数）。
///
/// 正文仍然由官方 webview 渲染，但官方顶栏和底栏被 JS 隐藏，点赞、收藏、
/// 评论入口改由原生顶栏接管。这里和 webview 并行拉一次 `GetPageAsync`，
/// 拿到 `hasStar`、`stars`、`collects`、`comments` 和 `collectUsers`
/// （非空即表示当前用户已收藏），并负责点赞 / 收藏的乐观更新与回滚。
class ArticleEngagementController extends ChangeNotifier {
  ArticleEngagementController({
    required this.pageId,
    ArticleEngagementApi api = const ArticleEngagementApi(),
  }) : _api = api;

  final int pageId;
  final ArticleEngagementApi _api;

  bool _loading = false;
  bool _loaded = false;
  bool _disposed = false;
  String? _error;

  String _title = '';
  bool _liked = false;
  int _stars = 0;
  int _comments = 0;
  int _collects = 0;
  bool _collected = false;
  int _collectionId = 0;

  bool _starBusy = false;
  bool _collectBusy = false;

  /// 正在进行中的详情请求：重复调用 [load] 会复用同一个请求。
  Future<void>? _inFlight;

  /// 详情请求序号：后发的请求才能覆盖状态，避免旧响应回写。
  int _requestSeq = 0;

  bool get loading => _loading;
  bool get loaded => _loaded;
  String? get error => _error;

  String get title => _title;
  bool get liked => _liked;
  int get stars => _stars;
  int get comments => _comments;
  int get collects => _collects;

  /// `collectUsers` 非空即已收藏。
  bool get collected => _collected;

  bool get starBusy => _starBusy;
  bool get collectBusy => _collectBusy;

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// 与 webview 并行加载：失败只记录 [error]，顶栏按钮仍可点击重试。
  ///
  /// 同一时刻只发一个请求；重复调用会等同一个请求完成，避免刚打开文章时
  /// 用户立刻点赞却读到“还没加载”的中间态。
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
    _loading = true;
    _notify();
    try {
      final detail = await _api.loadDetail(pageId);
      if (_disposed || seq != _requestSeq) return;
      _title = detail.title;
      _liked = detail.hasStar;
      _stars = detail.stars;
      _comments = detail.comments;
      _collects = detail.collects;
      _collected = detail.isCollected;
      _collectionId = detail.collectionIdFor(_currentUserId());
      _loaded = true;
      _error = null;
    } catch (e) {
      if (_disposed || seq != _requestSeq) return;
      _error = errorText(e);
    } finally {
      if (seq == _requestSeq) {
        _loading = false;
        _notify();
      }
    }
  }

  /// 等当前请求结束后再拉一次，保证读到的是操作之后的数据。
  Future<void> _refresh() async {
    final running = _inFlight;
    if (running != null) await running;
    if (_disposed) return;
    await _startFetch();
  }

  /// 点赞 / 取消点赞。失败时抛异常，由调用方提示，状态保持原样。
  Future<void> toggleLike() async {
    if (_starBusy) return;
    await _ensureLoaded();
    if (_disposed) return;
    _starBusy = true;
    _notify();
    try {
      if (_liked) {
        await _api.removeStar(pageId);
        if (_disposed) return;
        _liked = false;
        _stars = math.max(0, _stars - 1);
      } else {
        await _api.addStar(pageId);
        if (_disposed) return;
        _liked = true;
        _stars += 1;
      }
      _notify();
    } finally {
      _starBusy = false;
      _notify();
    }
  }

  /// 收藏到指定收藏夹；成功后后台再拉一次详情，补齐收藏记录 id。
  Future<void> collect(int catalogId) async {
    if (_collectBusy) return;
    await _ensureLoaded();
    if (_disposed) return;
    _collectBusy = true;
    _notify();
    try {
      await _api.collect(catalogId: catalogId, pageId: pageId);
      if (_disposed) return;
      final wasCollected = _collected;
      _collected = true;
      _collects = wasCollected ? _collects : _collects + 1;
      _notify();
      // 收藏接口不返回记录 id，再拉一次详情才能支持“取消收藏”。
      await _refresh();
    } finally {
      _collectBusy = false;
      _notify();
    }
  }

  /// 取消收藏；成功后重新拉一次详情，让计数回到服务端的值。
  Future<void> uncollect() async {
    if (_collectBusy) return;
    await _ensureLoaded();
    if (_disposed) return;
    if (_collectionId <= 0) {
      // 刚收藏完还没拿到记录 id 时，先补拉一次详情。
      await _refresh();
      if (_disposed) return;
    }
    if (_collectionId <= 0) {
      throw ApiException('找不到收藏记录，请刷新后重试');
    }
    _collectBusy = true;
    _notify();
    try {
      await _api.uncollect(_collectionId);
      if (_disposed) return;
      _collected = false;
      _collectionId = 0;
      _collects = math.max(0, _collects - 1);
      _notify();
      await _refresh();
    } finally {
      _collectBusy = false;
      _notify();
    }
  }

  Future<List<ColumnCatalog>> loadCatalogs() => _api.loadCatalogs();

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    await load();
    if (!_loaded) {
      throw ApiException(_error ?? '文章信息加载失败');
    }
  }

  int _currentUserId() {
    final raw = SessionManager.instance.session.userId;
    return int.tryParse(raw) ?? 0;
  }
}
