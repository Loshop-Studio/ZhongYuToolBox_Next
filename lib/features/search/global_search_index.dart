import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import '../../core/storage/session_manager.dart';
import '../../data/api/column_api.dart';
import '../../data/api/lesson_api.dart';
import '../../data/api/linspirer_api.dart';
import '../../data/api/mistake_v2_api.dart';
import '../../data/api/quora_api.dart';
import '../../data/models/column.dart';
import '../../data/models/lesson.dart';
import '../../data/models/linspirer.dart';
import '../../data/models/mistake_v2.dart';
import '../../data/models/quora.dart';
import '../linspirer/linspirer_binding_store.dart';
import 'global_search_models.dart';

/// 专栏文章索引条目（全站文章标题，用于本地即时过滤）。
class SearchColumnArticle {
  const SearchColumnArticle({
    required this.pageId,
    required this.title,
    required this.columnId,
    required this.columnName,
    required this.topicName,
    required this.publishTime,
  });

  final int pageId;
  final String title;
  final int columnId;
  final String columnName;
  final String topicName;
  final String publishTime;
}

/// 优客畅学章节（课程目录里的文章标题）索引条目。
class SearchLessonCatalogEntry {
  const SearchLessonCatalogEntry({
    required this.courseId,
    required this.courseTitle,
    required this.catalogId,
    required this.title,
    required this.parentPath,
    required this.isLeaf,
  });

  final int courseId;
  final String courseTitle;
  final String catalogId;
  final String title;

  /// 上级章节标题（「单元 A / 第一章」），展示为副标题。
  final String parentPath;
  final bool isLeaf;
}

/// 全局搜索的**本地索引**。
///
/// 只索引官方没有搜索接口的实体：功能（静态）、专栏、文章、错题、
/// 随身答分类、专栏收藏夹、优客畅学课程 / 章节、领创应用。
/// 有官方搜索接口的实体（笔记、随身答问题、测评、教师分享）不在索引里，
/// 由搜索时实时调用接口。
///
/// 索引由 [startAutoRefresh] 启动的后台任务每 5 分钟整体刷新一次；
/// 刷新期间旧数据继续可用，新数据准备好后一次性替换，不会出现结果闪空。
/// 索引按账号隔离，切账号会整体重置；刷新任务在未登录时直接跳过。
class GlobalSearchIndex extends ChangeNotifier {
  GlobalSearchIndex._();

  static final GlobalSearchIndex instance = GlobalSearchIndex._();

  /// 后台刷新间隔。
  static const Duration refreshInterval = Duration(minutes: 5);

  /// 启动后的首次刷新稍等一下，避开登录、检查更新等启动请求。
  static const Duration _initialRefreshDelay = Duration(seconds: 2);

  /// 每个专栏最多索引的文章数（分两页，每页 100）。
  static const int _articlePageSize = 100;

  /// 错题最多扫描的条数（3 页 × 100）。
  static const int _mistakePageSize = 100;
  static const int _mistakeMaxPages = 3;

  String _accountKey = '';
  Timer? _refreshTimer;
  bool _refreshing = false;
  DateTime? _lastRefreshAt;

  /// 建索引 / 刷新期间切账号时，用 token 丢弃旧账号的结果。
  int _articleBuildToken = 0;
  int _lessonBuildToken = 0;

  // ---------------------------------------------------------------- 基础列表
  final List<TopicSpecial> topics = <TopicSpecial>[];
  final List<ColumnCatalog> favorites = <ColumnCatalog>[];
  final List<QuoraCatalog> quoraCatalogs = <QuoraCatalog>[];
  final List<LessonCourse> courses = <LessonCourse>[];
  final List<LinspirerApp> linspirerApps = <LinspirerApp>[];
  final List<MistakeItemV2> mistakes = <MistakeItemV2>[];

  bool topicsLoading = false;
  bool favoritesLoading = false;
  bool quoraCatalogsLoading = false;
  bool coursesLoading = false;
  bool linspirerLoading = false;
  bool mistakesLoading = false;

  bool linspirerBound = false;
  bool mistakesTruncated = false;

  // ------------------------------------------------------------ 专栏文章索引
  final List<SearchColumnArticle> articleEntries = <SearchColumnArticle>[];
  bool articlesBuilding = false;
  bool articlesBuilt = false;
  int articleColumnsDone = 0;
  int articleColumnsTotal = 0;
  int articleColumnFailures = 0;
  String? articleError;
  DateTime? _articlesBuiltAt;

  // ---------------------------------------------------------- 优课章节索引
  final List<SearchLessonCatalogEntry> lessonEntries =
      <SearchLessonCatalogEntry>[];
  bool lessonsBuilding = false;
  bool lessonsBuilt = false;
  int lessonCoursesDone = 0;
  int lessonCoursesTotal = 0;
  int lessonCourseFailures = 0;
  String? lessonError;
  DateTime? _lessonsBuiltAt;

  final Map<GlobalSearchCategory, String> _errors =
      <GlobalSearchCategory, String>{};

  Future<void>? _baseFuture;
  DateTime? _baseLoadedAt;

  /// 最近一次完整刷新完成的时间。
  DateTime? get lastRefreshAt => _lastRefreshAt;

  /// 是否正在后台刷新索引。
  bool get refreshing => _refreshing;

  /// 已索引的专栏总数（所有科目的合计）。
  int get columnCount =>
      topics.fold<int>(0, (sum, topic) => sum + topic.cols.length);

  String? errorOf(GlobalSearchCategory category) => _errors[category];

  bool isPending(GlobalSearchCategory category) {
    switch (category) {
      case GlobalSearchCategory.column:
        return topicsLoading;
      case GlobalSearchCategory.article:
        return topicsLoading ||
            articlesBuilding ||
            (!articlesBuilt &&
                articleColumnsTotal > 0 &&
                articleError == null);
      case GlobalSearchCategory.mistake:
        return mistakesLoading;
      case GlobalSearchCategory.quoraCatalog:
        return quoraCatalogsLoading;
      case GlobalSearchCategory.lessonCourse:
        return coursesLoading;
      case GlobalSearchCategory.lessonArticle:
        return coursesLoading ||
            lessonsBuilding ||
            (!lessonsBuilt && lessonCoursesTotal > 0 && lessonError == null);
      case GlobalSearchCategory.columnFavorite:
        return favoritesLoading;
      case GlobalSearchCategory.linspirerApp:
        return linspirerLoading;
      // 下面这些走官方搜索接口，不参与本地索引。
      case GlobalSearchCategory.feature:
      case GlobalSearchCategory.note:
      case GlobalSearchCategory.quoraSession:
      case GlobalSearchCategory.exam:
      case GlobalSearchCategory.teacherShare:
        return false;
    }
  }

  String? statusOf(GlobalSearchCategory category) {
    switch (category) {
      case GlobalSearchCategory.feature:
        return null;
      case GlobalSearchCategory.column:
        return topicsLoading ? '正在读取专栏…' : '$columnCount 个专栏';
      case GlobalSearchCategory.article:
        if (topicsLoading) return '正在读取专栏…';
        if (articlesBuilding) {
          return '已索引 $articleColumnsDone/$articleColumnsTotal 个专栏';
        }
        if (articlesBuilt) return '${articleEntries.length} 篇文章';
        return null;
      case GlobalSearchCategory.mistake:
        if (mistakesLoading) return '正在读取错题…';
        return mistakesTruncated
            ? '最近 ${mistakes.length} 道错题'
            : '${mistakes.length} 道错题';
      case GlobalSearchCategory.quoraCatalog:
        return quoraCatalogsLoading ? '正在读取分类…' : '${quoraCatalogs.length} 个分类';
      case GlobalSearchCategory.lessonCourse:
        return coursesLoading ? '正在读取课程…' : '${courses.length} 门课程';
      case GlobalSearchCategory.lessonArticle:
        if (coursesLoading) return '正在读取课程…';
        if (lessonsBuilding) {
          return '已索引 $lessonCoursesDone/$lessonCoursesTotal 门课程';
        }
        if (lessonsBuilt) return '${lessonEntries.length} 个章节';
        return null;
      case GlobalSearchCategory.columnFavorite:
        return favoritesLoading ? '正在读取收藏夹…' : '${favorites.length} 个收藏夹';
      case GlobalSearchCategory.linspirerApp:
        if (linspirerLoading) return '正在读取领创应用…';
        if (!linspirerBound) return '未绑定领创设备';
        return '${linspirerApps.length} 个应用';
      // 有官方搜索接口的实体，状态由搜索请求自己维护。
      case GlobalSearchCategory.note:
      case GlobalSearchCategory.quoraSession:
      case GlobalSearchCategory.exam:
      case GlobalSearchCategory.teacherShare:
        return null;
    }
  }

  // ------------------------------------------------------------ 后台刷新

  /// 启动后台索引刷新（登录后调用；重复调用无副作用）。
  void startAutoRefresh() {
    if (_refreshTimer != null) return;
    _refreshTimer = Timer.periodic(
      refreshInterval,
      (_) => unawaited(refreshAll()),
    );
    unawaited(Future<void>.delayed(_initialRefreshDelay, () => refreshAll()));
  }

  /// 退出登录时停掉后台刷新。
  void stopAutoRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  /// 完整刷新一次本地索引：基础列表 + 错题 + 文章 / 课程目录。
  ///
  /// 同一时间只跑一份；刷新途中打开搜索看到的还是上一份数据。
  Future<void> refreshAll() async {
    if (_refreshing) return;
    if (!SessionManager.instance.isLoggedIn) return;
    _refreshing = true;
    notifyListeners();
    try {
      await ensureBase(force: true);
      if (!SessionManager.instance.isLoggedIn) return;
      await _refreshMistakes();
      if (!SessionManager.instance.isLoggedIn) return;
      await ensureArticleIndex(force: true);
      if (!SessionManager.instance.isLoggedIn) return;
      await ensureLessonIndex(force: true);
      _lastRefreshAt = DateTime.now();
    } catch (error, stack) {
      debugPrint('[GlobalSearchIndex] 刷新失败: $error\n$stack');
    } finally {
      _refreshing = false;
      notifyListeners();
    }
  }

  /// 账号切换后索引必须重建，否则会串数据。
  void resetForAccount(String accountKey) {
    if (accountKey == _accountKey) return;
    _accountKey = accountKey;
    _clearAll();
    notifyListeners();
  }

  void _clearAll() {
    // 让仍在飞行中的索引任务丢弃结果。
    _articleBuildToken++;
    _lessonBuildToken++;

    topics.clear();
    favorites.clear();
    quoraCatalogs.clear();
    courses.clear();
    linspirerApps.clear();
    mistakes.clear();
    _errors.clear();
    _baseFuture = null;
    _baseLoadedAt = null;
    topicsLoading = false;
    favoritesLoading = false;
    quoraCatalogsLoading = false;
    coursesLoading = false;
    linspirerLoading = false;
    mistakesLoading = false;
    linspirerBound = false;
    mistakesTruncated = false;

    articleEntries.clear();
    articlesBuilding = false;
    articlesBuilt = false;
    articleColumnsDone = 0;
    articleColumnsTotal = 0;
    articleColumnFailures = 0;
    articleError = null;
    _articlesBuiltAt = null;

    lessonEntries.clear();
    lessonsBuilding = false;
    lessonsBuilt = false;
    lessonCoursesDone = 0;
    lessonCoursesTotal = 0;
    lessonCourseFailures = 0;
    lessonError = null;
    _lessonsBuiltAt = null;

    _lastRefreshAt = null;
  }

  bool _isStale(DateTime? at, Duration ttl) =>
      at == null || DateTime.now().difference(at) > ttl;

  // ---------------------------------------------------------------- 基础数据

  Future<void> ensureBase({bool force = false}) async {
    final key = SessionManager.instance.accountKey;
    resetForAccount(key);
    if (_baseFuture != null) return _baseFuture!;
    if (!force &&
        _baseLoadedAt != null &&
        !_isStale(_baseLoadedAt, refreshInterval)) {
      return;
    }
    final future = _loadBase();
    _baseFuture = future;
    try {
      await future;
    } finally {
      if (identical(_baseFuture, future)) _baseFuture = null;
    }
  }

  Future<void> _loadBase() async {
    final key = _accountKey;
    _errors.clear();
    // 领创接口走的是外部云服务，偶尔会很慢；不阻塞其它基础数据。
    unawaited(_loadLinspirerApps(key));
    await Future.wait<void>([
      _loadTopics(key),
      _loadFavorites(key),
      _loadQuoraCatalogs(key),
      _loadCourses(key),
    ]);
    if (key != _accountKey) return;
    _baseLoadedAt = DateTime.now();
    notifyListeners();
  }

  Future<void> _loadTopics(String key) async {
    topicsLoading = true;
    notifyListeners();
    try {
      final list = await ColumnApi.getTopicSpecial();
      if (key != _accountKey) return;
      topics
        ..clear()
        ..addAll(list);
      _errors.remove(GlobalSearchCategory.column);
      _errors.remove(GlobalSearchCategory.article);
    } catch (error) {
      if (key != _accountKey) return;
      _errors[GlobalSearchCategory.column] = errorText(error);
    } finally {
      if (key == _accountKey) {
        topicsLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadFavorites(String key) async {
    favoritesLoading = true;
    notifyListeners();
    try {
      final list = await ColumnApi.getSpecialCatalog();
      if (key != _accountKey) return;
      favorites
        ..clear()
        ..addAll(list);
      _errors.remove(GlobalSearchCategory.columnFavorite);
    } catch (error) {
      if (key != _accountKey) return;
      _errors[GlobalSearchCategory.columnFavorite] = errorText(error);
    } finally {
      if (key == _accountKey) {
        favoritesLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadQuoraCatalogs(String key) async {
    quoraCatalogsLoading = true;
    notifyListeners();
    try {
      final list = await QuoraApi.getCatalogs();
      if (key != _accountKey) return;
      quoraCatalogs
        ..clear()
        ..addAll(list.orderedForDisplay());
      _errors.remove(GlobalSearchCategory.quoraCatalog);
    } catch (error) {
      if (key != _accountKey) return;
      _errors[GlobalSearchCategory.quoraCatalog] = errorText(error);
    } finally {
      if (key == _accountKey) {
        quoraCatalogsLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadCourses(String key) async {
    coursesLoading = true;
    notifyListeners();
    try {
      final list = await LessonApi.getLearningCourses();
      if (key != _accountKey) return;
      courses
        ..clear()
        ..addAll(list);
      _errors.remove(GlobalSearchCategory.lessonCourse);
      _errors.remove(GlobalSearchCategory.lessonArticle);
    } catch (error) {
      if (key != _accountKey) return;
      _errors[GlobalSearchCategory.lessonCourse] = errorText(error);
    } finally {
      if (key == _accountKey) {
        coursesLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadLinspirerApps(String key) async {
    if (linspirerLoading) return;
    linspirerLoading = true;
    notifyListeners();
    try {
      final binding = await LinspirerBindingStore.instance.load(key);
      if (key != _accountKey) return;
      if (!binding.isBound) {
        linspirerApps.clear();
        linspirerBound = false;
        _errors.remove(GlobalSearchCategory.linspirerApp);
        return;
      }
      linspirerBound = true;
      final account = SessionManager.instance.session.userName;
      final apps = await LinspirerApi.getAllApps(
        binding.swdid,
        account,
        binding.model,
      );
      if (key != _accountKey) return;
      linspirerApps
        ..clear()
        ..addAll(apps);
      _errors.remove(GlobalSearchCategory.linspirerApp);
    } catch (error) {
      if (key != _accountKey) return;
      _errors[GlobalSearchCategory.linspirerApp] = errorText(error);
    } finally {
      if (key == _accountKey) {
        linspirerLoading = false;
        notifyListeners();
      }
    }
  }

  // ------------------------------------------------------------ 专栏文章索引

  List<({ColumnSummary column, String topicName})> get _allColumns => [
    for (final topic in topics)
      for (final column in topic.cols) (
        column: column,
        topicName: topic.topicName,
      ),
  ];

  Future<void> ensureArticleIndex({bool force = false}) async {
    if (articlesBuilding) return;
    if (!force &&
        articlesBuilt &&
        !_isStale(_articlesBuiltAt, refreshInterval)) {
      return;
    }
    await ensureBase();
    final columns = _allColumns.where((item) => item.column.id > 0).toList();
    // 专栏还没加载出来（多半是网络失败）时不标记「已建好」，下次刷新会再试。
    if (columns.isEmpty) return;

    final key = _accountKey;
    final token = ++_articleBuildToken;
    final collected = <SearchColumnArticle>[];
    articlesBuilding = true;
    articleError = null;
    articleColumnFailures = 0;
    articleColumnsDone = 0;
    articleColumnsTotal = columns.length;
    notifyListeners();

    try {
      await _runLimited(columns, 4, (item) async {
        try {
          final entries = await _fetchColumnArticles(
            item.column,
            item.topicName,
          );
          if (token == _articleBuildToken) collected.addAll(entries);
        } catch (_) {
          if (token == _articleBuildToken) articleColumnFailures++;
        } finally {
          if (token == _articleBuildToken) {
            articleColumnsDone++;
            // 每完成几个专栏就刷新一次进度。
            if (articleColumnsDone.isEven) notifyListeners();
          }
        }
      });
      if (token != _articleBuildToken || key != _accountKey) return;
      collected.sort((a, b) => b.publishTime.compareTo(a.publishTime));
      articleEntries
        ..clear()
        ..addAll(collected);
      if (articleEntries.isEmpty && articleColumnFailures > 0) {
        articleError = '专栏文章索引失败，请稍后重试';
      }
      articlesBuilt = true;
      _articlesBuiltAt = DateTime.now();
    } finally {
      if (token == _articleBuildToken) {
        articlesBuilding = false;
        notifyListeners();
      }
    }
  }

  Future<List<SearchColumnArticle>> _fetchColumnArticles(
    ColumnSummary column,
    String topicName,
  ) async {
    final entries = <SearchColumnArticle>[];
    void add(ColumnPageItem page) {
      final title = page.title.trim();
      if (title.isEmpty || page.id <= 0) return;
      entries.add(
        SearchColumnArticle(
          pageId: page.id,
          title: title,
          columnId: column.id,
          columnName: column.name.trim(),
          topicName: topicName,
          publishTime: page.publishTime,
        ),
      );
    }

    final first = await ColumnApi.searchPagesByColId(
      column.id,
      maxResultCount: _articlePageSize,
    );
    first.items.forEach(add);
    if (first.total > first.items.length &&
        first.items.length >= _articlePageSize) {
      final second = await ColumnApi.searchPagesByColId(
        column.id,
        skipCount: first.items.length,
        maxResultCount: _articlePageSize,
      );
      second.items.forEach(add);
    }
    return entries;
  }

  // ---------------------------------------------------------- 优课章节索引

  Future<void> ensureLessonIndex({bool force = false}) async {
    if (lessonsBuilding) return;
    if (!force &&
        lessonsBuilt &&
        !_isStale(_lessonsBuiltAt, refreshInterval)) {
      return;
    }
    await ensureBase();
    if (courses.isEmpty) return;

    final key = _accountKey;
    final token = ++_lessonBuildToken;
    final collected = <SearchLessonCatalogEntry>[];
    lessonsBuilding = true;
    lessonError = null;
    lessonCourseFailures = 0;
    lessonCoursesDone = 0;
    lessonCoursesTotal = courses.length;
    notifyListeners();

    try {
      await _runLimited(courses, 3, (course) async {
        try {
          final detail = await LessonApi.getCourseDetail(
            course.id,
            isVerify: false,
          );
          final title = detail.title.trim().isNotEmpty
              ? detail.title.trim()
              : course.title.trim();
          _collectLessonCatalogs(
            target: collected,
            courseId: course.id,
            courseTitle: title,
            catalogs: detail.catalogs,
          );
        } catch (_) {
          if (token == _lessonBuildToken) lessonCourseFailures++;
        } finally {
          if (token == _lessonBuildToken) {
            lessonCoursesDone++;
            if (lessonCoursesDone % 2 == 0) notifyListeners();
          }
        }
      });
      if (token != _lessonBuildToken || key != _accountKey) return;
      lessonEntries
        ..clear()
        ..addAll(collected);
      if (lessonEntries.isEmpty && lessonCourseFailures > 0) {
        lessonError = '课程目录索引失败，请稍后重试';
      }
      lessonsBuilt = true;
      _lessonsBuiltAt = DateTime.now();
    } finally {
      if (token == _lessonBuildToken) {
        lessonsBuilding = false;
        notifyListeners();
      }
    }
  }

  void _collectLessonCatalogs({
    required List<SearchLessonCatalogEntry> target,
    required int courseId,
    required String courseTitle,
    required List<LessonCatalog> catalogs,
    String parentPath = '',
  }) {
    for (final catalog in catalogs) {
      final title = catalog.title.trim();
      if (title.isNotEmpty && catalog.id.isNotEmpty) {
        target.add(
          SearchLessonCatalogEntry(
            courseId: courseId,
            courseTitle: courseTitle,
            catalogId: catalog.id,
            title: title,
            parentPath: parentPath,
            isLeaf: catalog.isLeaf,
          ),
        );
      }
      if (catalog.children.isEmpty) continue;
      final nextPath = title.isEmpty
          ? parentPath
          : (parentPath.isEmpty ? title : '$parentPath / $title');
      _collectLessonCatalogs(
        target: target,
        courseId: courseId,
        courseTitle: courseTitle,
        catalogs: catalog.children,
        parentPath: nextPath,
      );
    }
  }

  // ------------------------------------------------------------------ 错题

  Future<void> _refreshMistakes() async {
    final key = _accountKey;
    mistakesLoading = true;
    notifyListeners();
    try {
      final items = <MistakeItemV2>[];
      var truncated = false;
      for (var page = 0; page < _mistakeMaxPages; page++) {
        final result = await MistakeV2Api.search(
          skipCount: page * _mistakePageSize,
          maxResultCount: _mistakePageSize,
        );
        if (key != _accountKey) return;
        items.addAll(result.items);
        if (result.items.length < _mistakePageSize) break;
        if (page == _mistakeMaxPages - 1 && result.total > items.length) {
          truncated = true;
        }
      }
      if (key != _accountKey) return;
      mistakes
        ..clear()
        ..addAll(items);
      mistakesTruncated = truncated;
      _errors.remove(GlobalSearchCategory.mistake);
    } catch (error) {
      if (key != _accountKey) return;
      _errors[GlobalSearchCategory.mistake] = errorText(error);
    } finally {
      if (key == _accountKey) {
        mistakesLoading = false;
        notifyListeners();
      }
    }
  }

  /// 有限并发地跑一批任务（每个任务内部自己处理异常）。
  static Future<void> _runLimited<T>(
    List<T> items,
    int limit,
    Future<void> Function(T item) body,
  ) async {
    if (items.isEmpty) return;
    var next = 0;
    Future<void> worker() async {
      while (true) {
        final index = next++;
        if (index >= items.length) return;
        await body(items[index]);
      }
    }

    await Future.wait<void>([
      for (var i = 0; i < limit && i < items.length; i++) worker(),
    ]);
  }
}
