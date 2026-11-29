import '../../data/api/column_api.dart';
import '../../data/models/column.dart';

/// 学习页的两个内容源：在线专栏 / 我的收藏。
enum StudySourceKind {
  column,
  favorite;

  String get label => switch (this) {
    StudySourceKind.column => '在线专栏',
    StudySourceKind.favorite => '我的收藏',
  };
}

/// 文章列表的统一条目。
///
/// 专栏文章与收藏文章字段并不完全一致（发布时间 / 收藏时间、是否已读等），
/// 这里收敛成一份视图模型，让移动端列表和桌面端列表共用同一套渲染。
class StudyArticleItem {
  const StudyArticleItem({
    required this.pageId,
    required this.title,
    required this.time,
    required this.hits,
    required this.stars,
    required this.collects,
    required this.isRead,
    required this.isTop,
    required this.isFavorite,
  });

  /// 真正用于打开文章详情的 pageId。
  final int pageId;
  final String title;
  final String time;
  final int hits;
  final int stars;
  final int collects;
  final bool isRead;
  final bool isTop;

  /// 收藏文章没有服务端已读状态，不展示未读圆点。
  final bool isFavorite;

  factory StudyArticleItem.fromColumn(ColumnPageItem item) {
    return StudyArticleItem(
      pageId: item.id,
      title: item.title,
      time: item.publishTime,
      hits: item.hits,
      stars: item.stars,
      collects: 0,
      isRead: item.isRead,
      isTop: item.isTop,
      isFavorite: false,
    );
  }

  factory StudyArticleItem.fromCatalog(CatalogPageItem item) {
    return StudyArticleItem(
      pageId: item.specialPageId,
      title: item.title,
      time: item.collectTime,
      hits: item.hits,
      stars: item.stars,
      collects: item.collects,
      isRead: true,
      isTop: false,
      isFavorite: true,
    );
  }
}

/// 一页文章数据。
typedef StudyArticlePage = ({List<StudyArticleItem> items, int total});

/// 文章列表的数据源。
///
/// 桌面端把「专栏 / 收藏夹」的列表嵌在右栏时，直接复用 [StudyArticleList]，
/// 由这里决定调哪个接口、是否支持搜索。
abstract class StudyArticleSource {
  const StudyArticleSource();

  StudySourceKind get kind;

  /// 专栏 id / 收藏夹 id。
  int get id;

  /// 列表标题（专栏名 / 收藏夹名）。
  String get title;

  bool get supportsSearch;

  Future<StudyArticlePage> load({
    String keyword = '',
    int skipCount = 0,
    int maxResultCount = 20,
  });

  /// 用于判断「是不是同一个列表」：重建 Widget 时按它决定要不要重新拉数据。
  String get identity => '${kind.name}:$id';
}

/// 在线专栏：支持按标题搜索。
class ColumnArticleSource extends StudyArticleSource {
  const ColumnArticleSource({required this.colId, required this.name});

  final int colId;
  final String name;

  @override
  StudySourceKind get kind => StudySourceKind.column;

  @override
  int get id => colId;

  @override
  String get title => name;

  @override
  bool get supportsSearch => true;

  @override
  Future<StudyArticlePage> load({
    String keyword = '',
    int skipCount = 0,
    int maxResultCount = 20,
  }) async {
    final result = await ColumnApi.searchPagesByColId(
      colId,
      pageTitle: keyword,
      skipCount: skipCount,
      maxResultCount: maxResultCount,
    );
    return (
      items: [
        for (final item in result.items) StudyArticleItem.fromColumn(item),
      ],
      total: result.total,
    );
  }
}

/// 我的收藏夹：接口不支持关键词，因此不显示搜索按钮。
class FavoriteArticleSource extends StudyArticleSource {
  const FavoriteArticleSource({required this.catalogId, required this.name});

  final int catalogId;
  final String name;

  @override
  StudySourceKind get kind => StudySourceKind.favorite;

  @override
  int get id => catalogId;

  @override
  String get title => name;

  @override
  bool get supportsSearch => false;

  @override
  Future<StudyArticlePage> load({
    String keyword = '',
    int skipCount = 0,
    int maxResultCount = 20,
  }) async {
    final result = await ColumnApi.getMyCatalogPages(
      catalogId,
      skipCount: skipCount,
      maxResultCount: maxResultCount,
    );
    return (
      items: [
        for (final item in result.items) StudyArticleItem.fromCatalog(item),
      ],
      total: result.total,
    );
  }
}
