import 'dart:convert';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/lesson.dart';
import '../models/quiz.dart';

/// 业务码：当前用户未订阅 / 没有该课程的学习权限。
const int lessonUnauthorizedCode = 1022;

/// 课程未授权（订阅）。公开课程在订阅前只允许查看目录。
class LessonUnauthorizedException extends ApiException {
  LessonUnauthorizedException(super.message)
    : super(statusCode: lessonUnauthorizedCode);
}

/// 优客畅学接口（复刻 src/api/lesson.ts）
class LessonApi {
  LessonApi._();

  static dynamic _unwrapData(dynamic data) {
    if (data is Map && data.containsKey('data')) {
      final inner = data['data'];
      if (inner is Map) {
        return inner.containsKey('data') ? inner['data'] : inner;
      }
      return inner;
    }
    if (data is Map && data.containsKey('result')) return data['result'];
    return data;
  }

  static void _ensureSuccess(dynamic data) {
    if (data is! Map) return;
    final rawCode = data['code'];
    final code = rawCode is num
        ? rawCode.toInt()
        : int.tryParse(rawCode?.toString() ?? '');
    if (code == null || code == 0) return;
    final message = (data['msg'] ?? data['message'])?.toString().trim() ?? '';
    if (code == lessonUnauthorizedCode) {
      throw LessonUnauthorizedException(
        message.isNotEmpty ? message : '订阅课程后才能学习',
      );
    }
    throw ApiException(message.isNotEmpty ? message : '操作失败，请稍后重试');
  }

  /// 在学课程（循环分页直到空）
  static Future<List<LessonCourse>> getLearningCourses() async {
    final all = <LessonCourse>[];
    for (var page = 1; page <= 50; page++) {
      final data = await ApiClient.instance.request(
        '/SelfStudy/api/Learn/LearningCourses',
        query: {'page': page},
      );
      _ensureSuccess(data);
      final list = _unwrapData(data);
      if (list is! List || list.isEmpty) break;
      all.addAll(
        list.whereType<Map>().map(
          (e) => LessonCourse.fromJson(Map<String, dynamic>.from(e)),
        ),
      );
      if (list.length < 10) break;
    }
    return all;
  }

  /// 公开课程列表（`Channel/All`）。
  ///
  /// 服务端按页返回，空页表示没有更多。分页大小不固定，不做假设。
  static Future<List<LessonCourse>> getChannelCourses(int page) async {
    final data = await ApiClient.instance.request(
      '/SelfStudy/api/Channel/All',
      query: {'page': page},
    );
    _ensureSuccess(data);
    final list = _unwrapData(data);
    if (list is! List) return <LessonCourse>[];
    return list
        .whereType<Map>()
        .map((e) => LessonCourse.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// 课程详情。
  ///
  /// - 公开课程预览用 `isVerify=false`；
  /// - 已订阅课程用 `isVerify=true`，让服务端校验学习权限（未订阅时返回 1022）。
  static Future<LessonCourseDetail> getCourseDetail(
    int courseId, {
    bool isVerify = true,
  }) async {
    final data = await ApiClient.instance.request(
      '/SelfStudy/api/Learn/CourseDetail',
      query: {'id': courseId, 'isVerify': isVerify},
    );
    _ensureSuccess(data);
    final inner = _unwrapData(data);
    if (inner is! Map) throw ApiException('课程详情返回格式异常');
    return LessonCourseDetail.fromJson(Map<String, dynamic>.from(inner));
  }

  /// 订阅课程（公开课程订阅后才能学习）。
  static Future<void> learnCourse(int courseId) async {
    final data = await ApiClient.instance.request(
      '/SelfStudy/api/Learn/LearnCourse',
      method: 'POST',
      data: jsonEncode({'id': courseId}),
    );
    _ensureSuccess(data);
  }

  /// 取消订阅（绑定老师的课程由老师统一管理，不支持取消）。
  static Future<void> unlearnCourse(int courseId) async {
    final data = await ApiClient.instance.request(
      '/SelfStudy/api/Learn/UnLearnCourse',
      method: 'POST',
      data: jsonEncode({'id': courseId}),
    );
    _ensureSuccess(data);
  }

  /// 章节内容（HTML）
  static Future<String> readContent(String catalogId, int courseId) async {
    final data = await ApiClient.instance.request(
      '/SelfStudy/api/learn/readContent',
      query: {'catalogId': catalogId, 'courseId': courseId},
    );
    final inner = _unwrapData(data);
    if (inner is Map) return (inner['content'] ?? '').toString();
    return '';
  }

  static Map<String, dynamic> _quizBody({
    required int courseId,
    required int catalogId,
    required int groupId,
  }) {
    return <String, dynamic>{
      'catalogId': catalogId,
      'courseId': courseId,
      'groupId': groupId,
    };
  }

  static QuizDetail _parseQuizDetail(dynamic data) {
    _ensureSuccess(data);
    final inner = _unwrapData(data);
    if (inner is! Map) throw ApiException('习题数据格式异常');
    return QuizDetail.fromJson(Map<String, dynamic>.from(inner));
  }

  /// 开始 / 继续做题（未做完时从第一道未答题继续）。
  static Future<QuizDetail> startQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
  }) async {
    final data = await ApiClient.instance.request(
      '/SelfStudy/api/learn/startQuiz',
      method: 'POST',
      data: jsonEncode(
        _quizBody(courseId: courseId, catalogId: catalogId, groupId: groupId),
      ),
    );
    return _parseQuizDetail(data);
  }

  /// 查看已完成的习题（含每题作答、正确答案和解析）。
  static Future<QuizDetail> showQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
  }) async {
    final data = await ApiClient.instance.request(
      '/SelfStudy/api/learn/showQuiz',
      method: 'POST',
      data: jsonEncode(
        _quizBody(courseId: courseId, catalogId: catalogId, groupId: groupId),
      ),
    );
    return _parseQuizDetail(data);
  }

  /// 提交单题。选择题传 [answer]，大题传画板图片 [answerEx]；
  /// [correct] 由客户端判定（大题是学生对照参考答案后的自评）。
  static Future<void> updateQuiz({
    required int quizId,
    required int groupId,
    required String questionId,
    required bool correct,
    String? answer,
    String? answerEx,
  }) async {
    final data = await ApiClient.instance.request(
      '/SelfStudy/api/learn/updateQuiz',
      method: 'POST',
      data: jsonEncode(<String, dynamic>{
        'correct': correct,
        'quizId': quizId,
        'groupId': groupId,
        'questionId': questionId,
        'answer': ?answer,
        'answerEx': ?answerEx,
      }),
    );
    _ensureSuccess(data);
  }

  /// 完成习题（可保留未作答题），返回完成度和每题最终状态。
  static Future<QuizProgress> completeQuiz({
    required int courseId,
    required int catalogId,
    required int groupId,
    required int quizId,
  }) async {
    final data = await ApiClient.instance.request(
      '/SelfStudy/api/learn/CompleteQuiz',
      method: 'POST',
      data: jsonEncode(<String, dynamic>{
        'catalogId': catalogId,
        'courseId': courseId,
        'QuizId': quizId,
        'groupId': groupId,
      }),
    );
    _ensureSuccess(data);
    final inner = _unwrapData(data);
    if (inner is! Map) throw ApiException('习题完成状态格式异常');
    return QuizProgress.fromJson(Map<String, dynamic>.from(inner));
  }
}
