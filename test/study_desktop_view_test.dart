import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/column.dart';
import 'package:zhongyu_toolbox/features/study/article_engagement_controller.dart';
import 'package:zhongyu_toolbox/features/study/study_article_source.dart';
import 'package:zhongyu_toolbox/features/study/study_article_list.dart';
import 'package:zhongyu_toolbox/features/study/study_desktop_view.dart';
import 'package:zhongyu_toolbox/features/study/study_page.dart';

/// 测试里不发给真实接口：互动数据走内存假实现。
class _FakeEngagementApi extends ArticleEngagementApi {
  bool liked = false;
  bool collected = false;
  int stars = 42;
  int collects = 3;

  @override
  Future<ColumnPageDetail> loadDetail(int pageId) async {
    return ColumnPageDetail(
      id: pageId,
      title: '函数与极限：从直观到 ε-δ 语言',
      content: '',
      lastModificationTime: '2026-11-20 09:12:00',
      stars: stars,
      collects: collects,
      comments: 5,
      hits: 1280,
      publisher: '测试老师',
      hasStar: liked,
      specialColId: 11,
      collectUsers: collected
          ? const <ColumnPageCollectUser>[
              ColumnPageCollectUser(
                collectionId: 1115640,
                studentUserId: 30875,
                studentName: '测试用户',
              ),
            ]
          : const <ColumnPageCollectUser>[],
    );
  }

  @override
  Future<List<ColumnCatalog>> loadCatalogs() async {
    return <ColumnCatalog>[
      ColumnCatalog(id: 0, name: '默认收藏夹', collectCount: 12),
    ];
  }

  @override
  Future<void> addStar(int pageId) async {
    liked = true;
    stars += 1;
  }

  @override
  Future<void> removeStar(int pageId) async {
    liked = false;
    stars -= 1;
  }

  @override
  Future<void> collect({required int catalogId, required int pageId}) async {
    collected = true;
    collects += 1;
  }

  @override
  Future<void> uncollect(int collectionId) async {
    collected = false;
    collects -= 1;
  }
}

ArticleEngagementController _fakeEngagement(int pageId) {
  return ArticleEngagementController(pageId: pageId, api: _FakeEngagementApi());
}

class _FakeSource extends StudyArticleSource {
  _FakeSource(this.kind, this.id, this.title);

  @override
  final StudySourceKind kind;
  @override
  final int id;
  @override
  final String title;

  @override
  bool get supportsSearch => kind == StudySourceKind.column;

  static final List<StudyArticleItem> _all = <StudyArticleItem>[
    StudyArticleItem(
      pageId: 101,
      title: '函数与极限：从直观到 ε-δ 语言',
      time: '2026-11-20 09:12:00',
      hits: 1280,
      stars: 42,
      collects: 0,
      isRead: false,
      isTop: true,
      isFavorite: false,
    ),
    StudyArticleItem(
      pageId: 102,
      title: '导数与微分：那些容易踩坑的细节',
      time: '2026-11-18 14:30:00',
      hits: 936,
      stars: 28,
      collects: 0,
      isRead: true,
      isTop: false,
      isFavorite: false,
    ),
  ];

  @override
  Future<StudyArticlePage> load({
    String keyword = '',
    int skipCount = 0,
    int maxResultCount = 20,
  }) async {
    final filtered = keyword.isEmpty
        ? _all
        : _all.where((item) => item.title.contains(keyword)).toList();
    return (
      items: filtered.skip(skipCount).take(maxResultCount).toList(),
      total: filtered.length,
    );
  }
}

Widget _host({
  required StudySourceKind source,
  required List<TopicSpecial> topics,
  List<ColumnCatalog> favorites = const <ColumnCatalog>[],
  void Function(StudySourceKind)? onSourceChanged,
  VoidCallback? onEditFavorites,
}) {
  return MaterialApp(
    home: Scaffold(
      body: StudyDesktopView(
        source: source,
        onSourceChanged: onSourceChanged ?? (_) {},
        topics: topics,
        favorites: favorites,
        topicsLoading: false,
        topicsError: null,
        favoritesLoading: false,
        favoritesError: null,
        onReloadTopics: () async {},
        onReloadFavorites: () async {},
        articleSourceBuilder: (kind, id, title) => _FakeSource(kind, id, title),
        previewBuilder: (pageId, colId, colName) =>
            Center(child: Text('preview-$pageId')),
        engagementBuilder: _fakeEngagement,
        onEditFavorites: onEditFavorites,
      ),
    ),
  );
}

/// 让左栏 tab 真正切换数据源，验证 tab 与双栏状态的联动。
class _SourceHost extends StatefulWidget {
  const _SourceHost({required this.topics, required this.favorites});

  final List<TopicSpecial> topics;
  final List<ColumnCatalog> favorites;

  @override
  State<_SourceHost> createState() => _SourceHostState();
}

class _SourceHostState extends State<_SourceHost> {
  StudySourceKind _source = StudySourceKind.column;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: StudyDesktopView(
          source: _source,
          onSourceChanged: (value) => setState(() => _source = value),
          topics: widget.topics,
          favorites: widget.favorites,
          topicsLoading: false,
          topicsError: null,
          favoritesLoading: false,
          favoritesError: null,
          onReloadTopics: () async {},
          onReloadFavorites: () async {},
          articleSourceBuilder: (kind, id, title) =>
              _FakeSource(kind, id, title),
          previewBuilder: (pageId, colId, colName) =>
              Center(child: Text('preview-$pageId')),
          engagementBuilder: _fakeEngagement,
        ),
      ),
    );
  }
}

/// 可外部替换收藏夹列表，用来验证编辑收藏夹后右栏的联动。
class _FavoritesHost extends StatefulWidget {
  const _FavoritesHost({super.key, required this.topics});

  final List<TopicSpecial> topics;

  @override
  State<_FavoritesHost> createState() => _FavoritesHostState();
}

class _FavoritesHostState extends State<_FavoritesHost> {
  List<ColumnCatalog> _favorites = <ColumnCatalog>[
    ColumnCatalog(id: 31, name: '期末复习', collectCount: 2),
  ];

  void updateFavorites(List<ColumnCatalog> favorites) {
    setState(() => _favorites = favorites);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: StudyDesktopView(
          source: StudySourceKind.favorite,
          onSourceChanged: (_) {},
          topics: widget.topics,
          favorites: _favorites,
          topicsLoading: false,
          topicsError: null,
          favoritesLoading: false,
          favoritesError: null,
          onReloadTopics: () async {},
          onReloadFavorites: () async {},
          articleSourceBuilder: (kind, id, title) =>
              _FakeSource(kind, id, title),
          previewBuilder: (pageId, colId, colName) =>
              Center(child: Text('preview-$pageId')),
          engagementBuilder: _fakeEngagement,
        ),
      ),
    );
  }
}

void main() {
  final topics = <TopicSpecial>[
    TopicSpecial(
      topicId: 1,
      topicName: '数学',
      cols: <ColumnSummary>[
        ColumnSummary(id: 11, name: '高等数学'),
        ColumnSummary(id: 12, name: '线性代数'),
      ],
    ),
    TopicSpecial(
      topicId: 2,
      topicName: '物理',
      cols: <ColumnSummary>[ColumnSummary(id: 21, name: '大学物理')],
    ),
  ];

  testWidgets('桌面双栏：选专栏 → 文章列表 → 预览 → 返回', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(source: StudySourceKind.column, topics: topics),
    );
    await tester.pumpAndSettle();

    // 初始：右栏占位，搜索默认隐藏。
    expect(find.text('从左侧选择一个专栏'), findsOneWidget);
    expect(find.byType(SearchBar), findsNothing);

    // 搜索按需展开。
    await tester.tap(find.byTooltip('搜索专栏'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchBar), findsOneWidget);
    await tester.enterText(find.byType(TextField), '物理');
    await tester.pumpAndSettle();
    expect(find.text('大学物理'), findsOneWidget);
    expect(find.text('高等数学'), findsNothing);
    await tester.tap(find.byTooltip('收起搜索'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchBar), findsNothing);
    expect(find.text('高等数学'), findsOneWidget);

    // 选专栏后，右栏出文章列表。
    await tester.tap(find.text('高等数学'));
    await tester.pumpAndSettle();
    expect(find.text('共 2 篇'), findsOneWidget);
    expect(find.text('函数与极限：从直观到 ε-δ 语言'), findsOneWidget);
    // 未读文章有一个红点。
    expect(find.byIcon(Icons.circle), findsOneWidget);

    // 文章搜索走服务端关键词，结果数量同步刷新。
    await tester.tap(find.byTooltip('搜索文章'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '导数');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('共 1 篇'), findsOneWidget);
    expect(find.text('导数与微分：那些容易踩坑的细节'), findsOneWidget);
    expect(find.text('函数与极限：从直观到 ε-δ 语言'), findsNothing);
    await tester.tap(find.byTooltip('收起搜索'));
    await tester.pumpAndSettle();

    // 选文章后整组左移：文章列表出现返回按钮，右栏挂载预览。
    await tester.tap(find.text('函数与极限：从直观到 ε-δ 语言'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回文章列表'), findsOneWidget);
    expect(find.text('preview-101'), findsOneWidget);
    // 打开文章后，未读红点立即移除。
    expect(find.byIcon(Icons.circle), findsNothing);

    // 原生顶栏接管点赞 / 收藏 / 评论，数字来自并行的详情接口。
    final engagement = find.byKey(
      const ValueKey<String>('article-engagement-actions'),
    );
    expect(find.byTooltip('点赞'), findsOneWidget);
    expect(find.byTooltip('收藏'), findsOneWidget);
    expect(find.byTooltip('评论'), findsOneWidget);
    expect(
      find.descendant(of: engagement, matching: find.text('42')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: engagement, matching: find.text('3')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: engagement, matching: find.text('5')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('点赞'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('取消点赞'), findsOneWidget);
    expect(
      find.descendant(of: engagement, matching: find.text('43')),
      findsOneWidget,
    );

    // 桌面端收藏弹 modal，列出收藏夹；选中后按钮变成已收藏。
    await tester.tap(find.byTooltip('收藏'));
    await tester.pumpAndSettle();
    expect(find.text('收藏到'), findsOneWidget);
    await tester.tap(find.text('默认收藏夹'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('取消收藏'), findsOneWidget);

    await tester.tap(find.byTooltip('返回文章列表'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回文章列表'), findsNothing);
    expect(find.text('preview-101'), findsNothing);
    expect(find.text('从左侧选择一个专栏'), findsNothing);
    expect(find.text('函数与极限：从直观到 ε-δ 语言'), findsOneWidget);
    // 返回列表后红点不会重新出现。
    expect(find.byIcon(Icons.circle), findsNothing);
  });

  testWidgets('桌面双栏：收藏夹也能走同一条流程', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var editTapped = false;
    await tester.pumpWidget(
      _host(
        source: StudySourceKind.favorite,
        topics: topics,
        favorites: <ColumnCatalog>[
          ColumnCatalog(id: 31, name: '期末复习', collectCount: 2),
        ],
        onEditFavorites: () => editTapped = true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('从左侧选择一个收藏夹'), findsOneWidget);
    expect(find.byTooltip('搜索专栏'), findsNothing);

    // 收藏夹 pane 有「编辑收藏夹」入口。
    expect(find.byTooltip('编辑收藏夹'), findsOneWidget);
    await tester.tap(find.byTooltip('编辑收藏夹'));
    expect(editTapped, isTrue);

    await tester.tap(find.text('期末复习'));
    await tester.pumpAndSettle();
    expect(find.text('函数与极限：从直观到 ε-δ 语言'), findsOneWidget);
    // 收藏接口不支持搜索，标题栏不出现搜索按钮。
    expect(find.byTooltip('搜索文章'), findsNothing);

    await tester.tap(find.text('函数与极限：从直观到 ε-δ 语言'));
    await tester.pumpAndSettle();
    expect(find.text('preview-101'), findsOneWidget);
    expect(find.byTooltip('返回文章列表'), findsOneWidget);
  });

  testWidgets('编辑收藏夹后右栏标题跟随更新，删除后收起', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final hostKey = GlobalKey<_FavoritesHostState>();
    await tester.pumpWidget(_FavoritesHost(key: hostKey, topics: topics));
    await tester.pumpAndSettle();

    await tester.tap(find.text('期末复习'));
    await tester.pumpAndSettle();
    expect(find.text('函数与极限：从直观到 ε-δ 语言'), findsOneWidget);

    // 重命名：左栏列表和右栏标题都换成新名字。
    hostKey.currentState!.updateFavorites(<ColumnCatalog>[
      ColumnCatalog(id: 31, name: '期末复习（改）', collectCount: 2),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('期末复习'), findsNothing);
    expect(find.text('期末复习（改）'), findsNWidgets(2));

    // 删除：右栏回到占位。
    hostKey.currentState!.updateFavorites(<ColumnCatalog>[]);
    await tester.pumpAndSettle();
    expect(find.text('从左侧选择一个收藏夹'), findsOneWidget);
  });

  testWidgets('桌面学习页占满可用宽度', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: StudyPage(
          topicsLoader: () async => topics,
          favoritesLoader: () async => <ColumnCatalog>[],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final size = tester.getSize(find.byType(StudyDesktopView));
    expect(size.width, 1600);
    expect(size.height, greaterThan(700));
  });

  testWidgets('桌面左栏用 tab 切换专栏/收藏', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _SourceHost(
        topics: topics,
        favorites: <ColumnCatalog>[
          ColumnCatalog(id: 31, name: '期末复习', collectCount: 2),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byType(SegmentedButton<StudySourceKind>), findsNothing);
    expect(find.text('从左侧选择一个专栏'), findsOneWidget);

    await tester.tap(find.text('我的收藏'));
    await tester.pumpAndSettle();
    expect(find.text('从左侧选择一个收藏夹'), findsOneWidget);
    expect(find.text('期末复习'), findsOneWidget);

    await tester.tap(find.text('在线专栏'));
    await tester.pumpAndSettle();
    expect(find.text('从左侧选择一个专栏'), findsOneWidget);
  });

  testWidgets('移动端学习页只剩两个 tab', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: StudyPage(
          topicsLoader: () async => topics,
          favoritesLoader: () async => <ColumnCatalog>[
            ColumnCatalog(id: 31, name: '期末复习', collectCount: 2),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('在线专栏'), findsOneWidget);
    expect(find.text('我的收藏'), findsOneWidget);
    expect(find.text('我的消息'), findsNothing);

    await tester.tap(find.text('我的收藏'));
    await tester.pumpAndSettle();
    expect(find.text('期末复习'), findsOneWidget);
  });

  testWidgets('拖动分界线自定义左右栏宽度', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(source: StudySourceKind.column, topics: topics),
    );
    await tester.pumpAndSettle();

    const key = Key('master-detail-divider');
    expect(find.byKey(key), findsOneWidget);
    expect(tester.getCenter(find.byKey(key)).dx, closeTo(600, 1));

    await tester.drag(find.byKey(key), const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byKey(key)).dx, greaterThan(650));
    final leftWidth = tester.getCenter(find.byKey(key)).dx;

    // 文章列表在右栏时铺满右栏；左移后收缩为左栏宽度。
    await tester.tap(find.text('高等数学'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(StudyArticleList)).width,
      closeTo(1200 - leftWidth, 2),
    );

    await tester.tap(find.textContaining('函数与极限'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(StudyArticleList)).width,
      closeTo(leftWidth, 2),
    );

    // 往左拖到底会停在最小左栏宽度。
    await tester.drag(find.byKey(key), const Offset(-2000, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byKey(key)).dx, closeTo(300, 1));
  });
}
