import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/lesson.dart';

void main() {
  test('公开课程列表字段解析', () {
    final course = LessonCourse.fromJson(<String, dynamic>{
      'id': 422,
      'userId': '859bf3c692a845d393523471421d2f9f',
      'userName': '魏安彬',
      'title': '《社会观察》',
      'levelName': '高中',
      'level': 3,
      'gradeName': '',
      'grade': 0,
      'subjectName': '政治',
      'subject': 24,
      'isPublic': true,
      'learning': 2220,
      'likes': 0,
      'cover': 'http://example.com/cover.png',
      'status': 0,
    });

    expect(course.id, 422);
    expect(course.title, '《社会观察》');
    expect(course.userName, '魏安彬');
    expect(course.levelName, '高中');
    expect(course.isPublic, isTrue);
    expect(course.learning, 2220);
    expect(course.progress, 0);
    expect(course.subjectName, '政治');
  });

  test('课程详情解析章节、订阅和老师绑定状态', () {
    final detail = LessonCourseDetail.fromJson(<String, dynamic>{
      'id': 600,
      'userId': 'sxz_32296',
      'userName': 'Loshop Wu',
      'title': '学测Python入门',
      'description': '为江苏高二学测准备的 Python 复习。',
      'levelName': '高中',
      'level': 3,
      'gradeName': '高二',
      'grade': 14,
      'subjectName': '信息技术',
      'subject': 26,
      'isPublic': true,
      'isLearning': true,
      'isSupervised': true,
      'isSuperviser': false,
      'learning': 47,
      'likes': 0,
      'cover': 'http://example.com/cover.png',
      'status': 1,
      'catalogs': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 20062,
          'title': '一行一行学 Python',
          'isLeaf': true,
          'progress': 100,
          'sort': 1,
          'status': 1,
          'locked': 0,
        },
        <String, dynamic>{
          'id': 20063,
          'title': '第一章',
          'isLeaf': false,
          'children': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 20064,
              'title': '1.1 变量',
              'isLeaf': true,
              'status': 1,
            },
          ],
        },
      ],
    });

    expect(detail.title, '学测Python入门');
    expect(detail.isLearning, isTrue);
    expect(detail.isSupervised, isTrue);
    expect(detail.isPublic, isTrue);
    expect(detail.locked, isFalse);
    expect(detail.metaText, '高中 · 高二 · 信息技术');
    expect(detail.catalogs, hasLength(2));
    expect(detail.catalogs.first.title, '一行一行学 Python');
    expect(detail.catalogs.last.children.single.title, '1.1 变量');

    final preview = detail.copyWith(isLearning: false);
    expect(preview.locked, isTrue);
    expect(preview.isSupervised, isTrue);
  });
}
