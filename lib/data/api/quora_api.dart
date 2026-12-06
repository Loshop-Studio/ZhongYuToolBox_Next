import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/quora.dart';

/// 随身答接口（复刻 src/api/quora.ts）
class QuoraApi {
  QuoraApi._();

  /// 官方学生端在拦截器里统一带上的请求头（见 APK 的 HeadInterceptor）。
  static const Map<String, String> _studentClientHeaders = {
    'AppName': 'com.zykj.student.dialogue',
    'AppVersion': '10104',
    'Content-Type': 'application/json; charset=UTF-8',
  };

  /// 删除会话回复的接口来自教师端抓包：
  /// `POST /api/services/app/Quora/RemoveSessionMessageAsync?id=消息 id`
  /// （`AppName: com.zykj.teacher.center`、`AppVersion: 10404`）；
  /// 学生 token 同样可用（JWT 里 role 仍是 Student）。
  static const Map<String, String> _teacherClientHeaders = {
    'AppName': 'com.zykj.teacher.center',
    'AppVersion': '10404',
    'Content-Type': 'application/json; charset=UTF-8',
  };

  static Future<List<QuoraCatalog>> getCatalogs() async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/GetCatalogs',
    );
    _logResponse('GetCatalogs', data);
    final result = data is Map ? data['result'] : null;
    if (result is! List) return <QuoraCatalog>[];
    return result
        .whereType<Map>()
        .map((e) => QuoraCatalog.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// 新建自定义分类，返回后端生成的分类 id。
  static Future<int> addCatalog(String name) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/AddCatalog',
      method: 'POST',
      headers: _studentClientHeaders,
      data: jsonEncode({'name': name}),
    );
    _logResponse('AddCatalog', data);
    final result = data is Map ? data['result'] : null;
    final id = result is num ? result.toInt() : int.tryParse('$result');
    if (id == null || id <= 0) {
      throw ApiException('新建分类失败，请稍后重试');
    }
    return id;
  }

  /// 修改自定义分类名称（`UpdateCatalog`，系统分类不可调用）。
  static Future<void> updateCatalog({
    required int id,
    required String name,
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/UpdateCatalog',
      method: 'POST',
      headers: _studentClientHeaders,
      data: jsonEncode({'id': id, 'name': name}),
    );
    _logResponse('UpdateCatalog', data);
  }

  /// 删除自定义分类（系统分类不可调用）。
  static Future<void> deleteCatalog(int id) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/DeleteCatalog',
      query: {'id': id},
    );
    _logResponse('DeleteCatalog', data);
  }

  /// 保存自定义分类排序；只提交自定义分类，`sort` 从 1 开始连续。
  static Future<void> alterCatalogSort(Iterable<QuoraCatalog> catalogs) async {
    final items = catalogs.where((catalog) => !catalog.isSystem).toList();
    if (items.isEmpty) return;
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/AlterQuoraCatalogSortAsync',
      method: 'POST',
      headers: _studentClientHeaders,
      data: jsonEncode([
        for (final catalog in items)
          {'id': catalog.numericId, 'sort': catalog.sort},
      ]),
    );
    _logResponse('AlterQuoraCatalogSortAsync', data);
  }

  /// 当前学生可见的学科列表；不要在客户端写死科目 id。
  static Future<List<QuoraTopic>> getStudentTopics() async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/GetQuoraStudentTopicsAsync',
    );
    _logResponse('GetQuoraStudentTopicsAsync', data);
    final result = data is Map ? data['result'] : null;
    if (result is! List) return <QuoraTopic>[];
    return result
        .whereType<Map>()
        .map((e) => QuoraTopic.fromJson(Map<String, dynamic>.from(e)))
        .where((topic) => topic.id != 0 && topic.name.isNotEmpty)
        .toList();
  }

  /// 会话列表。
  ///
  /// 筛选参数与官方 `Quora/GetSessions`（`SessionsReq`）一一对应：
  /// - [justWatch]「我的」多选，`1` 我问的 / `2` 我回复过 / `3` 我未回复 /
  ///   `4` 我未查看，`[0]` 表示不限；
  /// - [justWatchByTeacher]「教师」多选，`5` 教师发起的 / `6` 教师回复过；
  /// - [quoraState] 问答状态，`1` 进行中 / `2` 已关闭，`0` 不限；
  /// - [orderBy] 排序，`0` 更新时间 / `1` 加入时间 / `2` 评论数。
  static Future<List<QuoraSession>> getSessions({
    String keyword = '',
    int catalogId = 0,
    int topicId = 0,
    int orderBy = 0,
    int skip = 0,
    int take = 20,
    List<int> justWatch = const <int>[0],
    List<int> justWatchByTeacher = const <int>[0],
    int quoraState = 0,
    String updateStart = '',
    String updateEnd = '',
    String joinStart = '',
    String joinEnd = '',
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/GetSessions',
      method: 'POST',
      data: jsonEncode({
        'keyword': keyword,
        'catalogId': catalogId,
        'topicId': topicId,
        'orderBy': orderBy,
        'skip': skip,
        'take': take,
        'updateTime': {'start': updateStart, 'end': updateEnd},
        'joinTime': {'start': joinStart, 'end': joinEnd},
        'justWatch': justWatch,
        'justWatchByTeacher': justWatchByTeacher,
        'quoraState': quoraState,
      }),
    );
    _logResponse('GetSessions', data);
    return _sessionsFrom(data);
  }

  /// 图片搜索问题。
  static Future<List<QuoraSession>> searchQuora(String imgUrl) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/SearchQuora',
      method: 'POST',
      data: jsonEncode({'imgUrl': imgUrl}),
    );
    _logResponse('SearchQuora', data);
    return _sessionsFrom(data);
  }

  /// 收藏问题列表（懒加载）。
  static Future<List<QuoraSession>> getCollectSessions({
    String keyword = '',
    int topicId = 0,
    int skip = 0,
    int take = 20,
    String collectStart = '',
    String collectEnd = '',
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/GetCollectSessions',
      method: 'POST',
      data: jsonEncode({
        'collectTime': {'end': collectEnd, 'start': collectStart},
        'keyword': keyword,
        'skip': skip,
        'take': take,
        'topicId': topicId,
      }),
    );
    _logResponse('GetCollectSessions', data);
    return _sessionsFrom(data);
  }

  static Future<void> setCollect({
    required String sessionId,
    required bool isCollect,
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/SetQuoraCollectAsync',
      method: 'POST',
      data: jsonEncode({'isCollect': isCollect, 'sessionId': sessionId}),
    );
    _logResponse('SetQuoraCollectAsync', data);
  }

  /// 批量把问题移动到指定分类。
  ///
  /// 接口的 `sessionIds` 是数字数组（本地模型存字符串），无法转成数字的 id
  /// 会被忽略；`catalogId` 为分类 id，0 = 讨论中、-1 = 已归档。
  static Future<void> multiChangeCatalog({
    required int catalogId,
    required Iterable<String> sessionIds,
  }) async {
    final ids = sessionIds
        .map(int.tryParse)
        .whereType<int>()
        .toList(growable: false);
    if (ids.isEmpty) return;
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/MultiChangeCatalog',
      method: 'POST',
      headers: _studentClientHeaders,
      data: jsonEncode({'catalogId': catalogId, 'sessionIds': ids}),
    );
    _logResponse('MultiChangeCatalog', data);
  }

  static List<QuoraSession> _sessionsFrom(Object? data) {
    final result = data is Map ? data['result'] : null;
    if (result is! List) return <QuoraSession>[];
    return result
        .whereType<Map>()
        .map((e) => QuoraSession.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<List<QuoraMessage>> getMessages(
    String sessionId, {
    int skip = 0,
    int take = 1000,
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/GetMessages',
      method: 'POST',
      data: jsonEncode({'SessionId': sessionId, 'Skip': skip, 'Take': take}),
    );
    _logResponse('GetMessages', data);
    final result = data is Map ? data['result'] : null;
    if (result is! List) return <QuoraMessage>[];
    return result
        .whereType<Map>()
        .map((e) => QuoraMessage.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<void> resetReadState(String sessionId) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/ResetReadState',
      query: {'sessionId': sessionId},
    );
    _logResponse('ResetReadState', data);
  }

  /// 单个会话详情（用于判断是否本人发起、是否已「懂了」）。
  static Future<QuoraSessionInfo?> getSessionById(String sessionId) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/GetSessionById',
      query: {'id': sessionId},
      headers: _studentClientHeaders,
    );
    _logResponse('GetSessionById', data);
    final result = data is Map ? data['result'] : null;
    if (result is! Map) return null;
    return QuoraSessionInfo.fromJson(Map<String, dynamic>.from(result));
  }

  /// state: 1 = 普通，2 = 懂了。
  static Future<void> setSessionState({
    required String sessionId,
    required int state,
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/SetSessionState',
      method: 'POST',
      headers: _studentClientHeaders,
      data: jsonEncode({'sessionId': sessionId, 'state': state}),
    );
    _logResponse('SetSessionState', data);
  }

  /// 删除会话里的一条回复。
  ///
  /// 接口是 `POST Quora/RemoveSessionMessageAsync?id=消息 id`，成功时
  /// `result` 为 null、`success` 为 true；业务失败同样是 HTTP 200，
  /// 所以额外检查 [data] 里的 `success`。
  static Future<void> removeSessionMessage(String messageId) async {
    final id = messageId.trim();
    if (id.isEmpty) throw ApiException('缺少要删除的消息 id');
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/RemoveSessionMessageAsync',
      method: 'POST',
      query: {'id': id},
      headers: _teacherClientHeaders,
    );
    _logResponse('RemoveSessionMessageAsync', data);
    _ensureSuccess(data);
  }

  /// 批量删除会话（整个提问）。抓包来自教师端：
  /// `POST Quora/MultiRemoveSessionAsync`，body 是会话 id 的数字数组（`[1209826]`）。
  ///
  /// 本地模型的会话 id 是字符串，非数字 id 会被忽略；空列表直接返回。
  static Future<void> multiRemoveSessions(Iterable<String> sessionIds) async {
    final ids = sessionIds
        .map(int.tryParse)
        .whereType<int>()
        .toList(growable: false);
    if (ids.isEmpty) return;
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/MultiRemoveSessionAsync',
      method: 'POST',
      headers: _teacherClientHeaders,
      data: jsonEncode(ids),
    );
    _logResponse('MultiRemoveSessionAsync', data);
    _ensureSuccess(data);
  }

  static void _ensureSuccess(Object? data) {
    if (data is! Map || data['success'] != false) return;
    final error = data['error'];
    String? message;
    if (error is Map) {
      message = (error['message'] ?? error['details'] ?? '').toString();
    }
    throw ApiException(
      message != null && message.trim().isNotEmpty ? message : '操作失败，请稍后重试',
    );
  }

  static Future<void> addMessage({
    required String content,
    required String sessionId,
    String snapshot = '',
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/AddMessage',
      method: 'POST',
      headers: _studentClientHeaders,
      data: jsonEncode({
        'content': content,
        'sessionId': sessionId,
        'snapshot': snapshot,
      }),
    );
    _logResponse('AddMessage', data);
  }

  /// 当前学生订阅的课程；提问时只保留 [QuoraCourse.canAsk]。
  static Future<List<QuoraCourse>> getSubscribedCourses() async {
    final data = await ApiClient.instance.request(
      '/api/services/app/StudentUser/CoursesSubscribed',
      method: 'POST',
      headers: _studentClientHeaders,
    );
    _logResponse('CoursesSubscribed', data);
    final result = data is Map ? data['result'] : null;
    if (result is! List) return <QuoraCourse>[];
    return result
        .whereType<Map>()
        .map((e) => QuoraCourse.fromJson(Map<String, dynamic>.from(e)))
        .where((course) => course.id.isNotEmpty)
        .toList();
  }

  /// 发起提问。`content` 是画板 ZIP 地址，`snapshot` 是预览图地址。
  /// 返回新建会话的 id。
  static Future<String> createSession({
    required String courseId,
    required String content,
    required String snapshot,
    String summary = '',
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Quora/CreateSession',
      method: 'POST',
      headers: _studentClientHeaders,
      data: jsonEncode({
        'content': content,
        'courseId': courseId,
        'snapshot': snapshot,
        'summary': summary,
      }),
    );
    _logResponse('CreateSession', data);
    final result = data is Map ? data['result'] : null;
    if (result == null) {
      throw ApiException('发起提问失败，请稍后重试');
    }
    return result.toString();
  }

  static void _logResponse(String endpoint, Object? data) {
    if (!kDebugMode) return;
    String body;
    try {
      body = const JsonEncoder.withIndent('  ').convert(data);
    } catch (_) {
      body = data.toString();
    }
    debugPrint('[QuoraApi.$endpoint] 响应:\n$body', wrapWidth: 1024);
  }
}
