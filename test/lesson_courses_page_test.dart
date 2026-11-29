import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/api/lesson_api.dart';
import 'package:zhongyu_toolbox/data/models/lesson.dart';
import 'package:zhongyu_toolbox/features/study/lesson_course_controller.dart';
import 'package:zhongyu_toolbox/features/study/lesson_pages.dart';

class _FakeLessonApi extends LessonCourseApi {
  bool isLearning = false;
  int learnCalls = 0;
  int unlearnCalls = 0;

  @override
  Future<LessonCourseDetail> loadDetail(
    int courseId, {
    required bool isVerify,
  }) async {
    if (isVerify && !isLearning) {
      throw LessonUnauthorizedException('请先订阅课程');
    }
    return LessonCourseDetail(
      id: courseId,
      title: '《社会观察》',
      cover: '',
      userName: '魏安彬',
      description: '在深度观察中锻炼理性思辨力',
      subjectName: '政治',
      levelName: '高中',
      gradeName: '',
      progress: 0,
      learning: 2220,
      likes: 0,
      status: 1,
      isPublic: true,
      isLearning: isLearning,
      isSupervised: false,
      isSuperviser: false,
      catalogs: <LessonCatalog>[
        LessonCatalog(
          id: 'c1',
          title: '共产党宣言',
          isLeaf: true,
          children: const <LessonCatalog>[],
        ),
      ],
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

LessonCourse _course(int id) {
  return LessonCourse(
    id: id,
    title: '公开课 $id',
    cover: '',
    progress: 0,
    subjectName: '政治',
    status: 1,
    userName: '魏老师',
    isPublic: true,
    learning: 100 + id,
  );
}

void main() {
  testWidgets('移动端课程页：公开课程 tab 按需加载并滚动翻页', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final channelPages = <int>[];
    Future<List<LessonCourse>> channelLoader(int page) async {
      channelPages.add(page);
      if (page == 1) {
        return [for (var i = 1; i <= 12; i++) _course(i)];
      }
      if (page == 2) {
        return [for (var i = 13; i <= 16; i++) _course(i)];
      }
      return <LessonCourse>[];
    }

    await tester.pumpWidget(
      MaterialApp(
        home: LessonCoursesPage(
          learningLoader: () async => <LessonCourse>[_course(99)],
          channelLoader: channelLoader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 默认在学课程；公开课程没有切过去之前不请求（懒加载）。
    expect(find.text('在学课程'), findsOneWidget);
    expect(find.text('公开课程'), findsOneWidget);
    expect(channelPages, isEmpty);

    await tester.tap(find.text('公开课程'));
    await tester.pumpAndSettle();
    expect(channelPages, <int>[1]);
    expect(find.text('公开课 1'), findsOneWidget);

    // 滚动到接近底部时追加第二页。
    await tester.drag(find.byType(ListView), const Offset(0, -1600));
    await tester.pumpAndSettle();
    expect(channelPages, contains(2));

    // 继续滚到新加载的内容。
    await tester.drag(find.byType(ListView), const Offset(0, -1600));
    await tester.pumpAndSettle();
    expect(find.text('公开课 16'), findsOneWidget);
  });

  testWidgets('公开课程不足一屏时自动继续加载下一页', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final channelPages = <int>[];
    Future<List<LessonCourse>> channelLoader(int page) async {
      channelPages.add(page);
      if (page == 1) return [for (var i = 1; i <= 2; i++) _course(i)];
      if (page == 2) return [for (var i = 3; i <= 4; i++) _course(i)];
      return <LessonCourse>[];
    }

    await tester.pumpWidget(
      MaterialApp(
        home: LessonCoursesPage(
          learningLoader: () async => <LessonCourse>[],
          channelLoader: channelLoader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('公开课程'));
    await tester.pumpAndSettle();

    // 两页课程都撑不满一屏：自动继续请求，直到空页为止。
    expect(channelPages, <int>[1, 2, 3]);
    expect(find.text('公开课 1'), findsOneWidget);
    expect(find.text('公开课 4'), findsOneWidget);
  });

  testWidgets('公开课程翻页失败后显示重试且不会反复自动请求', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var failNextPage = true;
    final channelPages = <int>[];
    Future<List<LessonCourse>> channelLoader(int page) async {
      channelPages.add(page);
      if (page == 1) {
        return [for (var i = 1; i <= 12; i++) _course(i)];
      }
      if (page == 2) {
        if (failNextPage) {
          failNextPage = false;
          throw Exception('网络错误');
        }
        return [for (var i = 13; i <= 16; i++) _course(i)];
      }
      return <LessonCourse>[];
    }

    await tester.pumpWidget(
      MaterialApp(
        home: LessonCoursesPage(
          learningLoader: () async => <LessonCourse>[],
          channelLoader: channelLoader,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('公开课程'));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -1600));
    await tester.pumpAndSettle();
    expect(channelPages.where((page) => page == 2), hasLength(1));
    expect(find.text('加载失败，点击重试'), findsOneWidget);

    // 失败后不会被自动补页逻辑反复触发。
    await tester.pumpAndSettle();
    expect(channelPages.where((page) => page == 2), hasLength(1));

    // 点重试后重新请求下一页。
    await tester.ensureVisible(find.text('加载失败，点击重试'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('加载失败，点击重试'));
    await tester.pumpAndSettle();
    expect(channelPages.where((page) => page == 2), hasLength(2));
    expect(find.text('加载失败，点击重试'), findsNothing);
  });

  testWidgets('移动端目录页：订阅后解锁，取消订阅后重新锁定', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final api = _FakeLessonApi();
    await tester.pumpWidget(
      MaterialApp(
        home: LessonCatalogPage(
          courseId: 422,
          title: '《社会观察》',
          initialVerify: false,
          api: api,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('订阅课程后才能学习'), findsOneWidget);
    expect(find.text('订阅'), findsOneWidget);
    expect(find.text('共产党宣言'), findsOneWidget);

    await tester.tap(find.text('订阅'));
    await tester.pumpAndSettle();
    expect(api.learnCalls, 1);
    expect(find.text('取消订阅'), findsOneWidget);
    expect(find.text('订阅课程后才能学习'), findsNothing);

    await tester.tap(find.text('取消订阅'));
    await tester.pumpAndSettle();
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
  });
}
