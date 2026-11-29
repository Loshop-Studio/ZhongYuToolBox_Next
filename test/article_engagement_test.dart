import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/network/api_exception.dart';
import 'package:zhongyu_toolbox/core/util/formatters.dart';
import 'package:zhongyu_toolbox/core/web/webview_prefs.dart';
import 'package:zhongyu_toolbox/data/models/column.dart';
import 'package:zhongyu_toolbox/features/study/article_engagement_actions.dart';
import 'package:zhongyu_toolbox/features/study/article_engagement_controller.dart';
import 'package:zhongyu_toolbox/shared/widgets/web_view_browser_button.dart';

ColumnPageDetail _detail({
  bool hasStar = false,
  int stars = 1,
  int collects = 10,
  int comments = 0,
  List<ColumnPageCollectUser> collectUsers = const <ColumnPageCollectUser>[],
}) {
  return ColumnPageDetail(
    id: 184564,
    title: '必修一4-6章',
    content: '<p></p>',
    lastModificationTime: '2025-01-04 10:27:00',
    stars: stars,
    collects: collects,
    comments: comments,
    hits: 604,
    publisher: '庄红英',
    hasStar: hasStar,
    specialColId: 10733,
    collectUsers: collectUsers,
  );
}

class _FakeEngagementApi extends ArticleEngagementApi {
  _FakeEngagementApi({
    required this.detail,
    this.catalogs = const <ColumnCatalog>[],
  });

  ColumnPageDetail detail;
  List<ColumnCatalog> catalogs;

  int loadCount = 0;
  int addStarCalls = 0;
  int removeStarCalls = 0;
  int? collectCatalogId;
  int? uncollectId;
  Object? loadError;
  Object? starError;
  Object? collectError;

  @override
  Future<ColumnPageDetail> loadDetail(int pageId) async {
    loadCount += 1;
    final error = loadError;
    if (error != null) throw error;
    return detail;
  }

  @override
  Future<List<ColumnCatalog>> loadCatalogs() async => catalogs;

  @override
  Future<void> addStar(int pageId) async {
    final error = starError;
    if (error != null) throw error;
    addStarCalls += 1;
  }

  @override
  Future<void> removeStar(int pageId) async {
    final error = starError;
    if (error != null) throw error;
    removeStarCalls += 1;
  }

  @override
  Future<void> collect({required int catalogId, required int pageId}) async {
    final error = collectError;
    if (error != null) throw error;
    collectCatalogId = catalogId;
    detail = _detail(
      hasStar: detail.hasStar,
      stars: detail.stars,
      collects: detail.collects + 1,
      comments: detail.comments,
      collectUsers: const <ColumnPageCollectUser>[
        ColumnPageCollectUser(
          collectionId: 1115640,
          studentUserId: 30875,
          studentName: '吴翌轩',
        ),
      ],
    );
  }

  @override
  Future<void> uncollect(int collectionId) async {
    final error = collectError;
    if (error != null) throw error;
    uncollectId = collectionId;
    detail = _detail(
      hasStar: detail.hasStar,
      stars: detail.stars,
      collects: detail.collects - 1,
      comments: detail.comments,
      collectUsers: const <ColumnPageCollectUser>[],
    );
  }
}

void main() {
  test('解析文章详情的互动字段', () {
    final detail = ColumnPageDetail.fromJson({
      'hasStar': false,
      'collectUsers': [
        {'collectionId': 1115640, 'studentUserId': 30875, 'studentName': '吴翌轩'},
      ],
      'id': 184564,
      'specialColId': 10733,
      'title': '必修一4-6章',
      'comments': 0,
      'stars': 1,
      'collects': 10,
      'hits': 604,
      'creatorUser': {'fullName': '庄红英'},
    });

    expect(detail.hasStar, isFalse);
    expect(detail.isCollected, isTrue);
    expect(detail.collectUsers.single.collectionId, 1115640);
    expect(detail.collectionIdFor(30875), 1115640);
    expect(detail.collectionIdFor(99999), 1115640);
    expect(detail.stars, 1);
    expect(detail.collects, 10);
    expect(detail.comments, 0);
    expect(detail.specialColId, 10733);
    expect(detail.publisher, '庄红英');
  });

  test('collectUsers 为空表示未收藏', () {
    final detail = ColumnPageDetail.fromJson({'id': 1, 'collectUsers': []});
    expect(detail.isCollected, isFalse);
    expect(detail.collectionIdFor(30875), 0);
  });

  test('控制器加载点赞 / 收藏 / 评论数', () async {
    final api = _FakeEngagementApi(detail: _detail());
    final controller = ArticleEngagementController(pageId: 184564, api: api);
    addTearDown(controller.dispose);

    await controller.load();

    expect(controller.loaded, isTrue);
    expect(controller.title, '必修一4-6章');
    expect(controller.liked, isFalse);
    expect(controller.stars, 1);
    expect(controller.collects, 10);
    expect(controller.comments, 0);
    expect(controller.collected, isFalse);
  });

  test('点赞 / 取消点赞走对应接口并维护计数', () async {
    final api = _FakeEngagementApi(detail: _detail());
    final controller = ArticleEngagementController(pageId: 184564, api: api);
    addTearDown(controller.dispose);
    await controller.load();

    await controller.toggleLike();
    expect(api.addStarCalls, 1);
    expect(controller.liked, isTrue);
    expect(controller.stars, 2);

    await controller.toggleLike();
    expect(api.removeStarCalls, 1);
    expect(controller.liked, isFalse);
    expect(controller.stars, 1);
  });

  test('收藏后用 collectUsers 里的 collectionId 取消收藏', () async {
    final api = _FakeEngagementApi(
      detail: _detail(),
      catalogs: <ColumnCatalog>[
        ColumnCatalog(id: 0, name: '默认收藏夹', collectCount: 12),
      ],
    );
    final controller = ArticleEngagementController(pageId: 184564, api: api);
    addTearDown(controller.dispose);
    await controller.load();

    expect(await controller.loadCatalogs(), hasLength(1));

    await controller.collect(0);
    expect(api.collectCatalogId, 0);
    expect(controller.collected, isTrue);
    expect(controller.collects, 11);

    await controller.uncollect();
    expect(api.uncollectId, 1115640);
    expect(controller.collected, isFalse);
    expect(controller.collects, 10);
  });

  test('点赞失败时抛异常且状态不变', () async {
    final api = _FakeEngagementApi(detail: _detail())
      ..starError = ApiException('网络开小差了');
    final controller = ArticleEngagementController(pageId: 184564, api: api);
    addTearDown(controller.dispose);
    await controller.load();

    await expectLater(controller.toggleLike(), throwsA(isA<ApiException>()));
    expect(controller.liked, isFalse);
    expect(controller.stars, 1);
    expect(controller.starBusy, isFalse);
  });

  test('详情加载失败后记录错误，互动操作会再次尝试', () async {
    final api = _FakeEngagementApi(detail: _detail())
      ..loadError = ApiException('加载失败');
    final controller = ArticleEngagementController(pageId: 184564, api: api);
    addTearDown(controller.dispose);

    await controller.load();
    expect(controller.error, '加载失败');
    expect(controller.loaded, isFalse);

    api.loadError = null;
    await controller.toggleLike();
    expect(api.loadCount, 2);
    expect(controller.liked, isTrue);
  });

  test('互动计数紧凑格式', () {
    expect(formatCompactCount(0), '0');
    expect(formatCompactCount(9999), '9999');
    expect(formatCompactCount(10000), '1万');
    expect(formatCompactCount(12345), '1.2万');
  });

  testWidgets('手机宽度下顶栏三个按钮不溢出，收藏走底部抽屉', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final api = _FakeEngagementApi(
      detail: _detail(stars: 12345, collects: 10, comments: 12),
      catalogs: <ColumnCatalog>[
        ColumnCatalog(id: 0, name: '默认收藏夹', collectCount: 12),
      ],
    );
    final controller = ArticleEngagementController(pageId: 184564, api: api);
    addTearDown(controller.dispose);
    await controller.load();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            title: const Text('必修一4-6章'),
            actions: [
              ArticleEngagementActions(
                controller: controller,
                onComment: () {},
              ),
              WebViewBrowserButton(
                target: WebViewBrowserTarget.article,
                onPressed: () {},
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('点赞'), findsOneWidget);
    expect(find.text('1.2万'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 移动端收藏弹底部抽屉。
    await tester.tap(find.byTooltip('收藏'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('收藏到'), findsOneWidget);
    expect(find.text('默认收藏夹'), findsOneWidget);
  });
}
