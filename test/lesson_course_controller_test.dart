import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/network/api_exception.dart';
import 'package:zhongyu_toolbox/data/api/lesson_api.dart';
import 'package:zhongyu_toolbox/data/models/lesson.dart';
import 'package:zhongyu_toolbox/features/study/lesson_course_controller.dart';

/// 测试里不发给真实接口：详情 / 订阅状态走内存假实现。
class _FakeApi extends LessonCourseApi {
  _FakeApi({this.isLearning = false});

  bool isLearning;
  final bool isPublic = true;
  final bool isSupervised = false;
  bool failLearn = false;

  int learnCalls = 0;
  int unlearnCalls = 0;
  final List<bool> verifyCalls = <bool>[];

  @override
  Future<LessonCourseDetail> loadDetail(
    int courseId, {
    required bool isVerify,
  }) async {
    verifyCalls.add(isVerify);
    // 模拟服务端：未订阅课程用 isVerify=true 请求时返回 1022。
    if (isVerify && !isLearning) {
      throw LessonUnauthorizedException('请先订阅课程');
    }
    return LessonCourseDetail(
      id: courseId,
      title: '《社会观察》',
      cover: '',
      userName: '魏安彬',
      description: '深度观察',
      subjectName: '政治',
      levelName: '高中',
      gradeName: '',
      progress: 0,
      learning: 2220,
      likes: 0,
      status: 1,
      isPublic: isPublic,
      isLearning: isLearning,
      isSupervised: isSupervised,
      isSuperviser: false,
      catalogs: <LessonCatalog>[
        LessonCatalog(
          id: 'c1',
          title: '第一章',
          isLeaf: true,
          children: const <LessonCatalog>[],
        ),
      ],
    );
  }

  @override
  Future<void> learn(int courseId) async {
    if (failLearn) throw ApiException('订阅失败');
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
  test('公开课程预览已订阅时补一次 isVerify=true', () async {
    final api = _FakeApi(isLearning: true);
    final controller = LessonCourseController(
      courseId: 422,
      isVerify: false,
      api: api,
    );
    await controller.load();

    expect(api.verifyCalls, <bool>[false, true]);
    expect(controller.isVerify, isTrue);
    expect(controller.isLearning, isTrue);
    expect(controller.locked, isFalse);
    expect(controller.error, isNull);
    controller.dispose();
  });

  test('未订阅的公开课程保持预览并锁定章节', () async {
    final api = _FakeApi(isLearning: false);
    final controller = LessonCourseController(
      courseId: 422,
      isVerify: false,
      api: api,
    );
    await controller.load();

    expect(api.verifyCalls, <bool>[false]);
    expect(controller.isLearning, isFalse);
    expect(controller.isPublic, isTrue);
    expect(controller.locked, isTrue);
    controller.dispose();
  });

  test('订阅成功：乐观解锁并按 isVerify=true 同步', () async {
    final api = _FakeApi(isLearning: false);
    final controller = LessonCourseController(
      courseId: 422,
      isVerify: false,
      api: api,
    );
    await controller.load();
    expect(controller.locked, isTrue);

    await controller.subscribe();

    expect(api.learnCalls, 1);
    expect(controller.isLearning, isTrue);
    expect(controller.locked, isFalse);
    expect(controller.isVerify, isTrue);
    expect(api.verifyCalls.last, isTrue);
    expect(controller.busy, isFalse);
    controller.dispose();
  });

  test('取消订阅后重新锁定并改用 isVerify=false', () async {
    final api = _FakeApi(isLearning: true);
    final controller = LessonCourseController(
      courseId: 422,
      isVerify: true,
      api: api,
    );
    await controller.load();
    expect(controller.locked, isFalse);

    await controller.unsubscribe();

    expect(api.unlearnCalls, 1);
    expect(controller.isLearning, isFalse);
    expect(controller.locked, isTrue);
    expect(controller.isVerify, isFalse);
    controller.dispose();
  });

  test('isVerify=true 返回 1022 时退回公开预览', () async {
    final api = _FakeApi(isLearning: false);
    final controller = LessonCourseController(
      courseId: 422,
      isVerify: true,
      api: api,
    );
    await controller.load();

    expect(api.verifyCalls, <bool>[true, false]);
    expect(controller.error, isNull);
    expect(controller.detail, isNotNull);
    expect(controller.locked, isTrue);
    controller.dispose();
  });

  test('订阅失败回滚状态并抛出错误', () async {
    final api = _FakeApi(isLearning: false)..failLearn = true;
    final controller = LessonCourseController(
      courseId: 422,
      isVerify: false,
      api: api,
    );
    await controller.load();

    await expectLater(controller.subscribe(), throwsA(isA<ApiException>()));
    expect(controller.locked, isTrue);
    expect(controller.busy, isFalse);
    expect(controller.isLearning, isFalse);
    controller.dispose();
  });
}
