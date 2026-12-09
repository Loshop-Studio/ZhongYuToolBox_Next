import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/storage/session_manager.dart';
import '../../core/util/formatters.dart';
import '../../data/api/exam_api.dart';
import '../../data/api/note_api.dart';
import '../../data/api/quora_api.dart';
import '../../data/api/teacher_share_api.dart';
import '../../data/models/column.dart';
import '../../data/models/exam_filter.dart';
import '../../data/models/lesson.dart';
import '../../data/models/linspirer.dart';
import '../../data/models/mistake_v2.dart';
import '../../data/models/quora.dart';
import '../qa/qa_navigation.dart';
import '../study/teacher_share_opener.dart';
import 'app_feature_catalog.dart';
import 'global_search_index.dart';
import 'global_search_models.dart';

/// 全局搜索的状态机。
///
/// 分两类数据源：
/// - **本地索引**：官方没有搜索接口的实体（功能、专栏、文章、错题、随身答分类、
///   专栏收藏夹、优客畅学课程 / 章节、领创应用），由 [GlobalSearchIndex]
///   后台每 5 分钟刷新，搜索时只做内存过滤，不调接口。
/// - **官方搜索接口**：笔记、随身答问题、测评、教师分享，停止输入 180ms 后
///   并发请求，用 [generation] 丢弃过期结果。
class GlobalSearchController extends ChangeNotifier {
  GlobalSearchController._() {
    GlobalSearchIndex.instance.addListener(_onIndexChanged);
  }

  static final GlobalSearchController instance = GlobalSearchController._();

  static const Duration debounceDuration = Duration(milliseconds: 180);

  static const int maxPerCategory = 20;
  static const int maxArticleResults = 30;
  static const int maxLessonArticleResults = 30;
  static const int maxFeatureResults = 40;

  /// 走官方搜索接口的分类。
  static const List<GlobalSearchCategory> remoteCategories =
      <GlobalSearchCategory>[
        GlobalSearchCategory.note,
        GlobalSearchCategory.quoraSession,
        GlobalSearchCategory.exam,
        GlobalSearchCategory.teacherShare,
      ];

  final GlobalSearchIndex _index = GlobalSearchIndex.instance;

  bool _open = false;
  bool get isOpen => _open;

  String _query = '';
  String get query => _query;

  int _generation = 0;
  Timer? _debounce;

  final Map<GlobalSearchCategory, List<GlobalSearchResult>> _results =
      <GlobalSearchCategory, List<GlobalSearchResult>>{};
  final Map<GlobalSearchCategory, String?> _errors =
      <GlobalSearchCategory, String?>{};
  final Map<GlobalSearchCategory, String?> _status =
      <GlobalSearchCategory, String?>{};
  final Set<GlobalSearchCategory> _remotePending = <GlobalSearchCategory>{};

  List<GlobalSearchResult> resultsOf(GlobalSearchCategory category) =>
      _results[category] ?? const <GlobalSearchResult>[];

  String? errorOf(GlobalSearchCategory category) => _errors[category];

  String? statusOf(GlobalSearchCategory category) => _status[category];

  bool isPending(GlobalSearchCategory category) =>
      _remotePending.contains(category) || _index.isPending(category);

  int get totalCount =>
      _results.values.fold<int>(0, (sum, list) => sum + list.length);

  /// 打开搜索：清空上一次的输入与结果。本地部分来自后台索引，不在这里请求。
  void open() {
    // 账号切换后（万一后台还没重建）先清掉旧账号的索引。
    _index.resetForAccount(SessionManager.instance.accountKey);
    _open = true;
    _query = '';
    _generation++;
    _debounce?.cancel();
    _remotePending.clear();
    _results.clear();
    _errors.clear();
    _status.clear();
    _recomputeLocal();
    notifyListeners();
  }

  void close() {
    if (!_open) return;
    _open = false;
    _generation++;
    _debounce?.cancel();
    _remotePending.clear();
    notifyListeners();
  }

  /// 输入变化：本地部分立即过滤，官方搜索接口防抖后再查。
  void updateQuery(String value) {
    if (value == _query) return;
    _query = value;
    final trimmed = value.trim();
    final generation = ++_generation;
    _debounce?.cancel();
    _resetRemoteResults();
    _recomputeLocal();

    if (trimmed.isEmpty) {
      notifyListeners();
      return;
    }

    notifyListeners();
    _debounce = Timer(debounceDuration, () {
      if (generation != _generation) return;
      unawaited(_runRemote(trimmed, generation));
    });
  }

  void _resetRemoteResults() {
    for (final category in remoteCategories) {
      _results.remove(category);
      _errors.remove(category);
      _status.remove(category);
      _remotePending.remove(category);
    }
  }

  void _onIndexChanged() {
    if (!_open) return;
    _recomputeLocal();
    notifyListeners();
  }

  // ------------------------------------------------------------ 本地索引层

  void _recomputeLocal() {
    final query = normalizeSearchText(_query);
    final index = _index;

    _recomputeFeatures(query);
    _recomputeColumns(query, index);
    _recomputeArticles(query, index);
    _recomputeMistakes(query, index);
    _recomputeQuoraCatalogs(query, index);
    _recomputeCourses(query, index);
    _recomputeLessonArticles(query, index);
    _recomputeFavorites(query, index);
    _recomputeLinspirerApps(query, index);
  }

  void _recomputeFeatures(String query) {
    final matches = query.isEmpty
        ? appFeatureEntries
        : appFeatureEntries.where((entry) => entry.matches(query)).toList();
    _results[GlobalSearchCategory.feature] = [
      for (final entry in matches.take(maxFeatureResults)) entry.toResult(),
    ];
    _setLocalMeta(GlobalSearchCategory.feature, matches.length, maxFeatureResults);
  }

  void _recomputeColumns(String query, GlobalSearchIndex index) {
    final matched = <({int score, GlobalSearchResult result})>[];
    if (query.isNotEmpty) {
      for (final topic in index.topics) {
        for (final column in topic.cols) {
          final nameScore = _matchScore(column.name, query);
          final topicScore = _matchScore(topic.topicName, query);
          final int score;
          if (nameScore < _noMatch) {
            score = nameScore;
          } else if (topicScore < _noMatch) {
            // 只命中科目名的专栏排在名字命中之后
            score = _noMatch + topicScore;
          } else {
            continue;
          }
          matched.add((
            score: score,
            result: GlobalSearchResult(
              category: GlobalSearchCategory.column,
              title: column.name,
              subtitle: topic.topicName,
              route:
                  '/column/${column.id}?name=${Uri.encodeQueryComponent(column.name)}',
            ),
          ));
        }
      }
      matched.sort((a, b) => a.score.compareTo(b.score));
    }
    _results[GlobalSearchCategory.column] = _take(
      [for (final item in matched) item.result],
      maxPerCategory,
    );
    _setLocalMeta(GlobalSearchCategory.column, matched.length, maxPerCategory);
  }

  void _recomputeArticles(String query, GlobalSearchIndex index) {
    final matched = <SearchColumnArticle>[];
    if (query.isNotEmpty) {
      for (final entry in index.articleEntries) {
        if (matchesSearchQuery(entry.title, query)) matched.add(entry);
      }
      matched.sort((a, b) {
        final byScore = _matchScore(a.title, query).compareTo(
          _matchScore(b.title, query),
        );
        if (byScore != 0) return byScore;
        return b.publishTime.compareTo(a.publishTime);
      });
    }
    _results[GlobalSearchCategory.article] = [
      for (final entry in matched.take(maxArticleResults))
        GlobalSearchResult(
          category: GlobalSearchCategory.article,
          title: entry.title,
          subtitle: [entry.columnName, entry.topicName]
              .where((value) => value.isNotEmpty)
              .join(' · '),
          route:
              '/article/${entry.pageId}'
              '?colId=${entry.columnId}'
              '&colName=${Uri.encodeQueryComponent(entry.columnName)}',
        ),
    ];
    _setLocalMeta(GlobalSearchCategory.article, matched.length, maxArticleResults);
  }

  void _recomputeMistakes(String query, GlobalSearchIndex index) {
    final matched = <MistakeItemV2>[];
    if (query.isNotEmpty) {
      for (final item in index.mistakes) {
        if (_mistakeMatches(item, query)) matched.add(item);
      }
    }
    _results[GlobalSearchCategory.mistake] = [
      for (final item in matched.take(maxPerCategory)) _mistakeResult(item),
    ];
    _setLocalMeta(GlobalSearchCategory.mistake, matched.length, maxPerCategory);
  }

  bool _mistakeMatches(MistakeItemV2 item, String query) {
    final haystack = [
      item.displayTitle,
      item.topicName,
      item.examName ?? '',
      item.source ?? '',
    ].join('\n');
    return matchesSearchQuery(haystack, query);
  }

  GlobalSearchResult _mistakeResult(MistakeItemV2 item) {
    final topicId = (item.raw['topicId'] as num?)?.toInt();
    final params = <String, String>{
      'custom': item.isCustom.toString(),
      'stem': item.stemShoot,
      if (topicId != null) 'topic': '$topicId',
      if ((item.title ?? '').trim().isNotEmpty) 'title': item.title!.trim(),
    };
    return GlobalSearchResult(
      category: GlobalSearchCategory.mistake,
      title: item.displayTitle,
      subtitle: [item.topicName, item.examName ?? '']
          .where((value) => value.isNotEmpty)
          .join(' · '),
      route: Uri(
        path: '/mistake-v2/item/${item.id}',
        queryParameters: params,
      ).toString(),
    );
  }

  void _recomputeQuoraCatalogs(String query, GlobalSearchIndex index) {
    final matched = <QuoraCatalog>[];
    if (query.isNotEmpty) {
      for (final catalog in index.quoraCatalogs) {
        if (matchesSearchQuery(catalog.displayName, query)) {
          matched.add(catalog);
        }
      }
      matched.sort(
        (a, b) => _matchScore(
          a.displayName,
          query,
        ).compareTo(_matchScore(b.displayName, query)),
      );
    }
    _results[GlobalSearchCategory.quoraCatalog] = [
      for (final catalog in matched.take(maxPerCategory))
        GlobalSearchResult(
          category: GlobalSearchCategory.quoraCatalog,
          title: catalog.displayName,
          subtitle: '随身答分类',
          open: (context) {
            QaCatalogRequest.request(catalog.numericId);
            context.go('/qa');
          },
        ),
    ];
    _setLocalMeta(
      GlobalSearchCategory.quoraCatalog,
      matched.length,
      maxPerCategory,
    );
  }

  void _recomputeCourses(String query, GlobalSearchIndex index) {
    final matched = <LessonCourse>[];
    if (query.isNotEmpty) {
      for (final course in index.courses) {
        if (matchesSearchQuery(course.title, query) ||
            matchesSearchQuery(course.subjectName, query)) {
          matched.add(course);
        }
      }
      matched.sort((a, b) {
        final aScore = matchesSearchQuery(a.title, query)
            ? _matchScore(a.title, query)
            : _noMatch;
        final bScore = matchesSearchQuery(b.title, query)
            ? _matchScore(b.title, query)
            : _noMatch;
        return aScore.compareTo(bScore);
      });
    }
    _results[GlobalSearchCategory.lessonCourse] = [
      for (final course in matched.take(maxPerCategory))
        GlobalSearchResult(
          category: GlobalSearchCategory.lessonCourse,
          title: course.title,
          subtitle: [course.subjectName, course.userName]
              .where((value) => value.isNotEmpty)
              .join(' · '),
          route:
              '/lesson/${course.id}?title=${Uri.encodeQueryComponent(course.title)}',
        ),
    ];
    _setLocalMeta(
      GlobalSearchCategory.lessonCourse,
      matched.length,
      maxPerCategory,
    );
  }

  void _recomputeLessonArticles(String query, GlobalSearchIndex index) {
    final matched = <SearchLessonCatalogEntry>[];
    if (query.isNotEmpty) {
      for (final entry in index.lessonEntries) {
        if (matchesSearchQuery(entry.title, query)) matched.add(entry);
      }
      matched.sort((a, b) {
        final byScore = _matchScore(a.title, query).compareTo(
          _matchScore(b.title, query),
        );
        if (byScore != 0) return byScore;
        return a.courseTitle.compareTo(b.courseTitle);
      });
    }
    _results[GlobalSearchCategory.lessonArticle] = [
      for (final entry in matched.take(maxLessonArticleResults))
        GlobalSearchResult(
          category: GlobalSearchCategory.lessonArticle,
          title: entry.title,
          subtitle: [
            entry.courseTitle,
            if (entry.parentPath.isNotEmpty) entry.parentPath,
          ].join(' · '),
          route:
              '/lesson/${entry.courseId}/${entry.catalogId}'
              '?title=${Uri.encodeQueryComponent(entry.title)}',
        ),
    ];
    _setLocalMeta(
      GlobalSearchCategory.lessonArticle,
      matched.length,
      maxLessonArticleResults,
    );
  }

  void _recomputeFavorites(String query, GlobalSearchIndex index) {
    final matched = <ColumnCatalog>[];
    if (query.isNotEmpty) {
      for (final catalog in index.favorites) {
        if (matchesSearchQuery(catalog.name, query)) matched.add(catalog);
      }
      matched.sort(
        (a, b) => _matchScore(
          a.name,
          query,
        ).compareTo(_matchScore(b.name, query)),
      );
    }
    _results[GlobalSearchCategory.columnFavorite] = [
      for (final catalog in matched.take(maxPerCategory))
        GlobalSearchResult(
          category: GlobalSearchCategory.columnFavorite,
          title: catalog.name,
          subtitle: '${catalog.collectCount} 篇文章',
          route:
              '/favorites/${catalog.id}?name=${Uri.encodeQueryComponent(catalog.name)}',
        ),
    ];
    _setLocalMeta(
      GlobalSearchCategory.columnFavorite,
      matched.length,
      maxPerCategory,
    );
  }

  void _recomputeLinspirerApps(String query, GlobalSearchIndex index) {
    final matched = <LinspirerApp>[];
    if (query.isNotEmpty) {
      for (final app in index.linspirerApps) {
        if (matchesSearchQuery(app.name, query) ||
            matchesSearchQuery(app.packageName, query)) {
          matched.add(app);
        }
      }
    }
    _results[GlobalSearchCategory.linspirerApp] = [
      for (final app in matched.take(maxPerCategory))
        GlobalSearchResult(
          category: GlobalSearchCategory.linspirerApp,
          title: app.name,
          subtitle: [app.packageName, app.source]
              .where((value) => value.isNotEmpty)
              .join(' · '),
          route: '/linspirer',
        ),
    ];
    _setLocalMeta(
      GlobalSearchCategory.linspirerApp,
      matched.length,
      maxPerCategory,
    );
  }

  // ---------------------------------------------------------- 官方搜索接口

  Future<void> _runRemote(String query, int generation) async {
    _remotePending.addAll(remoteCategories);
    for (final category in remoteCategories) {
      _results[category] = const <GlobalSearchResult>[];
      _errors[category] = null;
      _status[category] = null;
    }
    notifyListeners();
    await Future.wait<void>([
      _searchNotes(query, generation),
      _searchQuoraSessions(query, generation),
      _searchExams(query, generation),
      _searchTeacherShare(query, generation),
    ]);
  }

  Future<void> _searchNotes(String query, int generation) async {
    try {
      final notes = await NoteApi.search(query);
      if (generation != _generation) return;
      final items = [
        for (final note in notes.take(maxPerCategory))
          GlobalSearchResult(
            category: GlobalSearchCategory.note,
            title: note.fileName.isEmpty ? '未命名笔记' : note.fileName,
            subtitle: note.createTime.isEmpty
                ? '云笔记'
                : '创建于 ${formatDateTime(note.createTime)}',
            route:
                '/note/${Uri.encodeComponent(note.fileId)}'
                '?name=${Uri.encodeQueryComponent(note.fileName)}',
          ),
      ];
      _results[GlobalSearchCategory.note] = items;
      _status[GlobalSearchCategory.note] = notes.length > maxPerCategory
          ? '共 ${notes.length} 条，仅显示前 $maxPerCategory 条'
          : (notes.isEmpty ? null : '共 ${notes.length} 条');
    } catch (error) {
      if (generation != _generation) return;
      _errors[GlobalSearchCategory.note] = errorText(error);
    } finally {
      if (generation == _generation) {
        _remotePending.remove(GlobalSearchCategory.note);
        notifyListeners();
      }
    }
  }

  Future<void> _searchQuoraSessions(String query, int generation) async {
    try {
      final sessions = await QuoraApi.getSessions(
        keyword: query,
        take: maxPerCategory,
      );
      if (generation != _generation) return;
      _results[GlobalSearchCategory.quoraSession] = [
        for (final session in sessions)
          GlobalSearchResult(
            category: GlobalSearchCategory.quoraSession,
            title: session.summary.trim().isEmpty
                ? '（无摘要的提问）'
                : session.summary.trim(),
            subtitle: [
              session.topicName,
              session.className,
              session.askUserName,
            ].where((value) => value.isNotEmpty).join(' · '),
            route: '/qa/${Uri.encodeComponent(session.id)}',
          ),
      ];
      _status[GlobalSearchCategory.quoraSession] =
          sessions.length >= maxPerCategory
          ? '结果较多，仅显示前 $maxPerCategory 条'
          : (sessions.isEmpty ? null : '共 ${sessions.length} 条');
    } catch (error) {
      if (generation != _generation) return;
      _errors[GlobalSearchCategory.quoraSession] = errorText(error);
    } finally {
      if (generation == _generation) {
        _remotePending.remove(GlobalSearchCategory.quoraSession);
        notifyListeners();
      }
    }
  }

  Future<void> _searchExams(String query, int generation) async {
    try {
      final page = await ExamApi.getTasks(
        1,
        taskListType: 2,
        filter: ExamFilter(keyword: query),
      );
      if (generation != _generation) return;
      final items = [
        for (final task in page.items.take(maxPerCategory))
          GlobalSearchResult(
            category: GlobalSearchCategory.exam,
            title: task.name,
            subtitle: [
              (task.raw['topicName'] ?? '').toString(),
              task.finished ? '已结束' : '进行中',
              if (task.createTime.trim().isNotEmpty)
                formatDateTime(task.createTime),
            ].where((value) => value.isNotEmpty).join(' · '),
            route:
                '/exam/${task.id}?name=${Uri.encodeQueryComponent(task.name)}',
          ),
      ];
      _results[GlobalSearchCategory.exam] = items;
      _status[GlobalSearchCategory.exam] = page.total > items.length
          ? '共 ${page.total} 个测评，仅显示前 ${items.length} 个'
          : (items.isEmpty ? null : '共 ${page.total} 个测评');
    } catch (error) {
      if (generation != _generation) return;
      _errors[GlobalSearchCategory.exam] = errorText(error);
    } finally {
      if (generation == _generation) {
        _remotePending.remove(GlobalSearchCategory.exam);
        notifyListeners();
      }
    }
  }

  Future<void> _searchTeacherShare(String query, int generation) async {
    try {
      final result = await TeacherShareApi.sharedToMe(query);
      if (generation != _generation) return;
      final files = result.files.where((file) => !file.isFolder).toList();
      _results[GlobalSearchCategory.teacherShare] = [
        for (final file in files.take(maxPerCategory))
          GlobalSearchResult(
            category: GlobalSearchCategory.teacherShare,
            title: file.fileName.trim().isEmpty
                ? file.kind.label
                : file.fileName.trim(),
            subtitle: [file.ownerName, file.kind.label]
                .where((value) => value.isNotEmpty)
                .join(' · '),
            open: (context) => openTeacherShareFile(context, file),
          ),
      ];
      _status[GlobalSearchCategory.teacherShare] =
          files.length > maxPerCategory
          ? '共 ${files.length} 个文件，仅显示前 $maxPerCategory 个'
          : (files.isEmpty ? null : '共 ${files.length} 个文件');
    } catch (error) {
      if (generation != _generation) return;
      _errors[GlobalSearchCategory.teacherShare] = errorText(error);
    } finally {
      if (generation == _generation) {
        _remotePending.remove(GlobalSearchCategory.teacherShare);
        notifyListeners();
      }
    }
  }

  // ------------------------------------------------------------------ 工具

  List<GlobalSearchResult> _take(List<GlobalSearchResult> items, int max) =>
      items.length <= max ? items : items.sublist(0, max);

  /// 本地分类的元信息：索引刷新中显示进度；匹配数超上限时提示截断；
  /// 其余情况显示索引规模。
  void _setLocalMeta(
    GlobalSearchCategory category,
    int matchedCount,
    int cap,
  ) {
    _errors[category] = _index.errorOf(category);
    if (_index.isPending(category)) {
      _status[category] = _index.statusOf(category);
      return;
    }
    if (matchedCount > cap) {
      _status[category] = '匹配 $matchedCount 条，仅显示前 $cap 条';
      return;
    }
    _status[category] = _index.statusOf(category);
  }

  static const int _noMatch = 100;

  static int _matchScore(String text, String query) {
    final value = text.trim().toLowerCase();
    if (value.isEmpty) return _noMatch;
    if (value == query) return 0;
    if (value.startsWith(query)) return 1;
    final index = value.indexOf(query);
    if (index >= 0) return index == 0 ? 1 : 2;
    return _noMatch;
  }
}
