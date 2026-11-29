import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/api/lesson_api.dart';
import 'package:zhongyu_toolbox/data/models/lesson.dart';
import 'package:zhongyu_toolbox/features/study/lesson_course_controller.dart';
import 'package:zhongyu_toolbox/features/study/lesson_desktop_view.dart';
import 'package:zhongyu_toolbox/features/study/lesson_pages.dart';
import 'package:zhongyu_toolbox/features/study/lesson_widgets.dart';

/// 测试里不发给真实接口：课程详情 / 订阅状态走内存假实现。
class _FakeLessonApi extends LessonCourseApi {
  _FakeLessonApi({
    this.isPublic = false,
    this.isLearning = true,
    this.isSupervised = false,
    this.catalogs,
  });

  bool isPublic;
  bool isLearning;
  bool isSupervised;

  /// 详情返回的章节目录，测试可以替换。
  final List<LessonCatalog>? catalogs;

  int learnCalls = 0;
  int unlearnCalls = 0;
  final List<bool> verifyCalls = <bool>[];

  static final List<LessonCatalog> defaultCatalogs = <LessonCatalog>[
    LessonCatalog(
      id: 'c1',
      title: '1.1 函数的概念',
      isLeaf: true,
      children: const <LessonCatalog>[],
    ),
  ];

  @override
  Future<LessonCourseDetail> loadDetail(
    int courseId, {
    required bool isVerify,
  }) async {
    verifyCalls.add(isVerify);
    if (isVerify && !isLearning) {
      throw LessonUnauthorizedException('请先订阅课程');
    }
    return LessonCourseDetail(
      id: courseId,
      title: '高等数学',
      cover: '',
      userName: '测试老师',
      description: '测试课程简介',
      subjectName: '数学',
      levelName: '高中',
      gradeName: '',
      progress: 0.4,
      learning: 12,
      likes: 0,
      status: 1,
      isPublic: isPublic,
      isLearning: isLearning,
      isSupervised: isSupervised,
      isSuperviser: false,
      catalogs: catalogs ?? defaultCatalogs,
    );
  }

  @override
  Future<void> learn(int courseId) async {
    learnCalls += 1;
    isLearning = true;
  }

  @override
  Future<void> unlearn(int courseId) async {
    unlearnCalls += 1;
    isLearning = false;
  }
}

void main() {
  final courses = <LessonCourse>[
    LessonCourse(
      id: 1,
      title: '高等数学',
      cover: '',
      progress: 0.42,
      subjectName: '数学',
      status: 1,
    ),
    LessonCourse(
      id: 2,
      title: '大学物理',
      cover: '',
      progress: 0.1,
      subjectName: '物理',
      status: 1,
    ),
  ];

  final catalogs = <LessonCatalog>[
    LessonCatalog(
      id: 'g1',
      title: '第一章 函数',
      isLeaf: false,
      children: <LessonCatalog>[
        LessonCatalog(
          id: 'c1',
          title: '1.1 函数的概念',
          isLeaf: true,
          children: const <LessonCatalog>[],
        ),
        LessonCatalog(
          id: 'c2',
          title: '1.2 极限',
          isLeaf: true,
          children: const <LessonCatalog>[],
        ),
      ],
    ),
    LessonCatalog(
      id: 'c3',
      title: '第二章 导数',
      isLeaf: true,
      children: const <LessonCatalog>[],
    ),
  ];

  final channelCourses = <LessonCourse>[
    LessonCourse(
      id: 422,
      title: '《社会观察》',
      cover: '',
      progress: 0,
      subjectName: '政治',
      status: 1,
      userName: '魏安彬',
      isPublic: true,
      learning: 2220,
    ),
  ];

  Widget host({
    required LessonCourseTab source,
    required _FakeLessonApi api,
    List<LessonCourse> learningCourses = const <LessonCourse>[],
    List<LessonCourse> channels = const <LessonCourse>[],
    void Function(LessonCourseTab)? onSourceChanged,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: LessonDesktopView(
          courses: learningCourses,
          coursesLoading: false,
          coursesError: null,
          onReloadCourses: () async {},
          source: source,
          onSourceChanged: onSourceChanged ?? (_) {},
          channels: channels,
          channelsLoading: false,
          channelsLoadingMore: false,
          channelsLoadMoreFailed: false,
          channelsError: null,
          onReloadChannels: () async {},
          onLoadMoreChannels: () {},
          onRetryLoadMoreChannels: () {},
          api: api,
          previewBuilder: (courseId, catalogId, title) =>
              Center(child: Text('preview-$catalogId')),
        ),
      ),
    );
  }

  testWidgets('优客畅学桌面端：课程 → 章节目录 → 章节预览', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      host(
        source: LessonCourseTab.learning,
        api: _FakeLessonApi(isLearning: true, catalogs: catalogs),
        learningCourses: courses,
      ),
    );
    await tester.pumpAndSettle();

    // 未选课程：右栏占位。
    expect(find.text('从左侧选择一个课程'), findsOneWidget);
    expect(find.text('共 2 门'), findsOneWidget);

    // 选课程后，右栏显示章节目录。
    await tester.tap(find.text('高等数学'));
    await tester.pumpAndSettle();
    expect(find.text('共 3 节'), findsOneWidget);
    expect(find.text('第一章 函数'), findsOneWidget);
    expect(find.text('第二章 导数'), findsOneWidget);
    expect(find.text('从左侧选择一个课程'), findsNothing);
    // 已订阅且未绑定老师的课程显示取消订阅。
    expect(find.text('取消订阅'), findsOneWidget);

    // 展开分组，打开叶子章节。
    await tester.tap(find.text('第一章 函数'));
    await tester.pumpAndSettle();
    expect(find.text('1.1 函数的概念'), findsOneWidget);
    await tester.tap(find.text('1.1 函数的概念'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回章节目录'), findsOneWidget);
    expect(find.text('preview-c1'), findsOneWidget);
    // 章节标题同时出现在左栏列表和右栏预览标题。
    expect(find.text('1.1 函数的概念'), findsNWidgets(2));

    // 返回章节目录。
    await tester.tap(find.byTooltip('返回章节目录'));
    await tester.pumpAndSettle();
    expect(find.text('preview-c1'), findsNothing);
    expect(find.text('第一章 函数'), findsOneWidget);
    expect(find.text('1.1 函数的概念'), findsOneWidget);
  });

  testWidgets('公开课程未订阅时章节锁定，订阅后解锁', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final api = _FakeLessonApi(isPublic: true, isLearning: false);
    await tester.pumpWidget(
      host(source: LessonCourseTab.channel, api: api, channels: channelCourses),
    );
    await tester.pumpAndSettle();

    // 公开课列表显示老师和学习人数，不显示进度。
    expect(find.text('魏安彬 · 政治'), findsOneWidget);
    expect(find.text('2220'), findsOneWidget);

    await tester.tap(find.text('《社会观察》'));
    await tester.pumpAndSettle();
    expect(find.text('订阅课程后才能学习'), findsOneWidget);
    expect(find.text('订阅'), findsOneWidget);
    expect(find.text('1.1 函数的概念'), findsOneWidget);
    // 公开课程预览走 isVerify=false。
    expect(api.verifyCalls, <bool>[false]);

    // 未订阅时点章节不会打开内容。
    await tester.tap(find.text('1.1 函数的概念'));
    await tester.pumpAndSettle();
    expect(find.text('preview-c1'), findsNothing);

    // 订阅成功后乐观解锁，并按约定用 isVerify=true 同步。
    await tester.tap(find.text('订阅'));
    await tester.pumpAndSettle();
    expect(api.learnCalls, 1);
    expect(find.text('取消订阅'), findsOneWidget);
    expect(find.text('订阅课程后才能学习'), findsNothing);
    expect(api.verifyCalls.last, isTrue);

    await tester.tap(find.text('1.1 函数的概念'));
    await tester.pumpAndSettle();
    expect(find.text('preview-c1'), findsOneWidget);

    // 取消订阅后重新锁定。
    await tester.tap(find.text('取消订阅'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, '取消订阅'),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.unlearnCalls, 1);
    expect(find.text('订阅课程后才能学习'), findsOneWidget);
    expect(find.text('订阅'), findsOneWidget);
    expect(find.text('preview-c1'), findsNothing);
  });

  testWidgets('绑定老师的课程显示徽章，不提供取消订阅', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      host(
        source: LessonCourseTab.channel,
        api: _FakeLessonApi(
          isPublic: true,
          isLearning: true,
          isSupervised: true,
        ),
        channels: channelCourses,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('《社会观察》'));
    await tester.pumpAndSettle();
    expect(find.text('已绑定课程老师'), findsOneWidget);
    expect(find.text('取消订阅'), findsNothing);

    // 绑定老师的课程仍在学，可以直接进入章节。
    await tester.tap(find.text('1.1 函数的概念'));
    await tester.pumpAndSettle();
    expect(find.text('preview-c1'), findsOneWidget);
  });

  testWidgets('桌面端 tab 切换在学课程 / 公开课程', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final api = _FakeLessonApi(isLearning: true);
    var source = LessonCourseTab.learning;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => host(
          source: source,
          api: api,
          learningCourses: courses,
          channels: channelCourses,
          onSourceChanged: (value) => setState(() => source = value),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('在学课程'), findsOneWidget);
    expect(find.text('公开课程'), findsOneWidget);
    expect(find.text('高等数学'), findsOneWidget);

    await tester.tap(find.text('公开课程'));
    await tester.pumpAndSettle();
    expect(find.text('《社会观察》'), findsOneWidget);
    expect(find.text('高等数学'), findsNothing);
  });

  testWidgets('打开章节时收起优客畅学顶栏，二级返回后恢复', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: LessonCoursesPage(
          learningLoader: () async => courses,
          channelLoader: (page) async => const <LessonCourse>[],
          api: _FakeLessonApi(isLearning: true, catalogs: catalogs),
          previewBuilder: (courseId, catalogId, title) =>
              Center(child: Text('preview-$catalogId')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 一级：页面顶栏（返回 + 优客畅学）还在。
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('优客畅学'), findsOneWidget);

    await tester.tap(find.text('高等数学'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('第一章 函数'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.1 函数的概念'));
    await tester.pumpAndSettle();

    // 二级：章节内容打开、左栏出现「返回章节目录」，页面顶栏隐藏。
    expect(find.byTooltip('返回章节目录'), findsOneWidget);
    expect(find.text('preview-c1'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('优客畅学'), findsNothing);

    // 二级返回后顶栏恢复。
    await tester.tap(find.byTooltip('返回章节目录'));
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('优客畅学'), findsOneWidget);
  });
}
