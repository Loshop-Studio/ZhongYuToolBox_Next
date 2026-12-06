import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/storage/session_manager.dart';
import '../../core/network/api_exception.dart';
import '../models/exam.dart';
import '../models/exam_filter.dart';

/// 测评接口（复刻 src/api/exam.ts）
class ExamApi {
  ExamApi._();

  static const int pageSize = 20;

  static const Map<String, String> _webHeaders = {
    'AppName': 'WebClient',
    'AppVersion': '0',
  };

  static dynamic _unwrap(dynamic data) {
    if (data is Map && data.containsKey('result')) return data['result'];
    return data;
  }

  /// 学生测评任务列表
  /// taskListType：4 已完成作业 / 1 待处理作业 / 2 全部作业
  ///
  /// `items` 已剔除 `examState == 2`（作废）的任务；`fetched` 是服务端本页返回的
  /// 原始条数（过滤前），列表靠它判断还有没有下一页。
  static Future<({List<ExamTask> items, int total, int fetched})> getTasks(
    int page, {
    int taskListType = 4,
    ExamFilter? filter,
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Task/GetStudentTaskListAsync',
      method: 'POST',
      data: jsonEncode({
        'maxResultCount': pageSize,
        'skipCount': (page - 1) * pageSize,
        'taskListType': taskListType,
        ...?filter?.toQuery(),
      }),
    );
    final result = _unwrap(data);
    if (result is! Map) {
      return (items: <ExamTask>[], total: 0, fetched: 0);
    }
    final items = result['items'];
    final tasks = items is List
        ? items
              .whereType<Map>()
              .map((e) => ExamTask.fromJson(Map<String, dynamic>.from(e)))
              .toList()
        : <ExamTask>[];
    return (
      items: tasks.where((task) => !task.isQuashed).toList(),
      total: (result['totalCount'] as num?)?.toInt() ?? 0,
      fetched: tasks.length,
    );
  }

  /// 测评详情（含 groups[].questions[]）
  static Future<Map<String, dynamic>> getTask(int examId) async {
    if (examId <= 0) throw ApiException('无效的测评编号');
    final data = await ApiClient.instance.request(
      '/api/services/app/Task/GetExamTaskAsync',
      query: {'id': examId},
    );
    final result = _unwrap(data);
    return result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> getOverview(int examId) async {
    if (examId <= 0) throw ApiException('无效的测评编号');
    final data = await ApiClient.instance.request(
      '/api/services/app/LearningSituations/GetExamOverviewAsync',
      query: {'examId': examId},
      headers: _webHeaders,
    );
    final result = _unwrap(data);
    return result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> getQuestionAnalysis(int examId) async {
    if (examId <= 0) throw ApiException('无效的测评编号');
    final data = await ApiClient.instance.request(
      '/api/services/app/LearningSituations/GetQuestionAnalysisAsync',
      query: {'examId': examId},
      headers: _webHeaders,
    );
    final result = _unwrap(data);
    return result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
  }

  /// 单题 HTML（含解析）
  static Future<String> getQuestionHtml(int qstId) async {
    if (qstId <= 0) throw ApiException('无效的题目编号');
    return ApiClient.instance.getText(
      '/Question/View/$qstId?showAnalysis=true',
    );
  }

  /// 从任务详情中拍平题目
  static List<ExamQuestion> questionsOf(Map<String, dynamic> task) {
    final groups = task['groups'];
    final result = <ExamQuestion>[];
    if (groups is List) {
      for (final group in groups) {
        if (group is Map) {
          final questions = group['questions'];
          if (questions is List) {
            result.addAll(
              questions.whereType<Map>().map(
                (e) => ExamQuestion.fromJson(Map<String, dynamic>.from(e)),
              ),
            );
          }
        }
      }
    }
    return result.where((e) => e.id > 0).toList();
  }

  /// 科目字典：`User/GetMyTopics`，科目名在 `content` 字段。
  static Future<List<({int id, String name})>> getTopics() async {
    final data = await ApiClient.instance.request(
      '/api/services/app/User/GetMyTopics',
    );
    final result = _unwrap(data);
    if (result is! List) return const [];
    return [
      for (final item in result.whereType<Map>())
        if (((item['isActive'] ?? true) == true) &&
            ((item['id'] as num?)?.toInt() ?? 0) > 0)
          (
            id: (item['id'] as num).toInt(),
            name: (item['content'] ?? item['name'] ?? '').toString(),
          ),
    ];
  }

  /// 年级字典：`Grade/GetAllInCurrentStageAsync`。
  static Future<List<({int id, String name})>> getGrades() async {
    final data = await ApiClient.instance.request(
      '/api/services/app/Grade/GetAllInCurrentStageAsync',
    );
    final result = _unwrap(data);
    if (result is! List) return const [];
    return [
      for (final item in result.whereType<Map>())
        if (((item['id'] as num?)?.toInt() ?? 0) > 0)
          (
            id: (item['id'] as num).toInt(),
            name: (item['name'] ?? '').toString(),
          ),
    ];
  }

  /// 单题作答：`POST Task/ExamAnswerAsync?taskId=`，`draft` 先传空串。
  static Future<void> answerQuestion({
    required int taskId,
    required int questionId,
    required List<({String uuid, List<String> answers})> answers,
    bool revising = false,
  }) async {
    await ApiClient.instance.request(
      revising
          ? '/api/services/app/Task/RevisingAnswerAsync'
          : '/api/services/app/Task/ExamAnswerAsync',
      method: 'POST',
      query: {'taskId': taskId},
      data: jsonEncode({
        'answers': [
          for (final item in answers)
            {'uuid': item.uuid, 'answers': item.answers},
        ],
        'draft': '',
        'questionId': questionId,
      }),
    );
  }

  /// 学生答卷详情（按题给作答 / 标准答案 / 批改）：
  /// `GET LearningSituations/GetStudentTestPaperDetailAsync?examId=&studentId=`
  static Future<Map<String, dynamic>> getStudentPaperDetail({
    required int examId,
    required int studentId,
  }) async {
    if (examId <= 0 || studentId <= 0) return <String, dynamic>{};
    final data = await ApiClient.instance.request(
      '/api/services/app/LearningSituations/GetStudentTestPaperDetailAsync',
      query: {'examId': examId, 'studentId': studentId},
      headers: _webHeaders,
    );
    final result = _unwrap(data);
    return result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
  }

  /// 从「学生答卷详情」里取每题的标准答案：questionId → [{uuid, answers}]。
  ///
  /// 注意：`GetStudentTestPaperDetailAsync` 目前**老师账号**才有数据，
  /// 学生账号返回 `groupDetails: []`，所以调用方要准备兜底来源。
  static Map<int, List<({String uuid, List<String> answers})>> paperAnswers(
    Map<String, dynamic> paper,
  ) {
    final result = <int, List<({String uuid, List<String> answers})>>{};
    final groups = (paper['groupDetails'] as List?) ?? const [];
    for (final group in groups.whereType<Map>()) {
      final questions = (group['questionDetails'] as List?) ?? const [];
      for (final question in questions.whereType<Map>()) {
        final id = (question['questionId'] as num?)?.toInt() ?? 0;
        if (id <= 0) continue;
        final list = <({String uuid, List<String> answers})>[];
        for (final item
            in ((question['standardAnswers'] as List?) ?? const [])) {
          if (item is! Map) continue;
          final uuid = item['uuid']?.toString() ?? '';
          final raw = item['answers'];
          if (uuid.isEmpty || raw is! List) continue;
          final answers = raw
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList();
          if (answers.isNotEmpty) list.add((uuid: uuid, answers: answers));
        }
        if (list.isNotEmpty) result[id] = list;
      }
    }
    return result;
  }

  /// 用导出的试卷答案（`【答案】D` 这种）拼出客观题作答。
  ///
  /// 用于**未批改**的测评：此时 `GetQuestionViewAsync` 的 `answerList` 是空的，
  /// 但 `ExportWordAsync?showAnswer=true` 的 docx 里带标准答案。
  static List<({String uuid, List<String> answers})> answersFromDoc(
    Map<String, dynamic> detail,
    String docAnswer,
  ) {
    String normalize(String value) {
      final v = value.trim().toUpperCase();
      switch (v) {
        case '正确':
        case '√':
        case '✓':
        case '对':
        case 'T':
        case 'TRUE':
          return '对';
        case '错误':
        case '×':
        case '✗':
        case '错':
        case 'F':
        case 'FALSE':
          return '错';
        default:
          return v;
      }
    }

    final tokens = <String>{};
    for (final char in docAnswer.split('')) {
      final value = normalize(char);
      if (RegExp(r'^[A-H]$').hasMatch(value) || value == '对' || value == '错') {
        tokens.add(value);
      }
    }
    if (tokens.isEmpty) return const [];

    final flows = (detail['qstFlows'] as List?) ?? const [];
    final result = <({String uuid, List<String> answers})>[];
    for (final flow in flows) {
      if (flow is! Map) continue;
      final options = (flow['options'] as List?)
          ?.map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
      if (options == null || options.isEmpty) continue;
      final optionByKey = {
        for (final option in options) normalize(option): option,
      };
      final matched = tokens
          .map((token) => optionByKey[token])
          .whereType<String>()
          .toSet()
          .toList();
      if (matched.isEmpty) continue;
      final uuid = _answerUuidOf(flow);
      if (uuid.isEmpty) continue;
      result.add((uuid: uuid, answers: matched));
    }
    return result;
  }

  /// 作答提交用的 uuid：解答题挂在 `subQuestions[].uuid`，取第一个子题。
  static String _answerUuidOf(Map flow) {
    final subs = flow['subQuestions'];
    if (subs is List) {
      for (final sub in subs) {
        if (sub is! Map) continue;
        final uuid = sub['uuid']?.toString() ?? '';
        if (uuid.isNotEmpty) return uuid;
      }
    }
    return flow['uuid']?.toString() ?? '';
  }

  /// 收藏 / 取消收藏：`POST Task/SetExamTaskCollectAsync`。
  /// 收藏夹列表用 `GetStudentTaskListAsync` 的 `taskListType = 3`。
  static Future<void> setCollect({
    required int examTaskId,
    required bool isCollect,
  }) async {
    await ApiClient.instance.request(
      '/api/services/app/Task/SetExamTaskCollectAsync',
      method: 'POST',
      data: jsonEncode({'examTaskId': examTaskId, 'isCollect': isCollect}),
    );
  }

  /// 从题目视图里挑出**客观题**的标准答案。
  ///
  /// 只处理 `qstFlows[].options` 非空的空（单选 / 多选 / 判断），
  /// 标准答案取 `answerList[].examComments`，按 options 归一化后匹配。
  static List<({String uuid, List<String> answers})> objectiveAnswers(
    Map<String, dynamic> detail,
  ) {
    final flows = (detail['qstFlows'] as List?) ?? const [];
    final answerList = (detail['answerList'] as List?) ?? const [];
    final byUuid = <String, Map<String, dynamic>>{
      for (final item in answerList)
        if (item is Map)
          item['uuid']?.toString() ?? '': Map<String, dynamic>.from(item),
    };
    String normalize(String value) {
      final v = value.trim().toUpperCase();
      switch (v) {
        case '正确':
        case '√':
        case '✓':
        case '对':
        case 'T':
        case 'TRUE':
          return '对';
        case '错误':
        case '×':
        case '✗':
        case '错':
        case 'F':
        case 'FALSE':
          return '错';
        default:
          return v;
      }
    }

    final result = <({String uuid, List<String> answers})>[];
    for (final flow in flows) {
      if (flow is! Map) continue;
      final options = (flow['options'] as List?)
          ?.map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
      if (options == null || options.isEmpty) continue;
      final entry = byUuid[flow['uuid']?.toString() ?? ''];
      final comments = (entry?['examComments'] as List?) ?? const [];
      // 归一化后映射回原始选项文案（判断题要提交 √ / ×，不是 对 / 错）
      final optionByKey = {
        for (final option in options) normalize(option): option,
      };
      final correct = comments
          .map((e) => optionByKey[normalize(e.toString())])
          .whereType<String>()
          .toSet()
          .toList();
      if (correct.isEmpty) continue;
      final uuid =
          (flow['subQuestions'] is List &&
              (flow['subQuestions'] as List).isNotEmpty &&
              (flow['subQuestions'] as List).first is Map &&
              ((flow['subQuestions'] as List).first as Map)['uuid'] != null)
          ? ((flow['subQuestions'] as List).first as Map)['uuid'].toString()
          : (flow['uuid']?.toString() ?? '');
      if (uuid.isEmpty) continue;
      result.add((uuid: uuid, answers: correct));
    }
    return result;
  }

  /// 导出试卷 Word（`Test/ExportWordAsync`），`showAnswer` 决定是否带答案。
  static Future<Uint8List> exportWord({
    required int testPaperId,
    required bool showAnswer,
  }) async {
    if (testPaperId <= 0) throw ApiException('无效的试卷编号');
    final token = SessionManager.instance.session.token;
    final res = await Dio().get<List<int>>(
      ApiClient.instance.resolveUrl(
        '/api/services/app/Test/ExportWordAsync',
        null,
      ),
      queryParameters: {'showAnswer': showAnswer, 'testPaperId': testPaperId},
      options: Options(
        responseType: ResponseType.bytes,
        headers: {
          'AppName': 'com.zykj.evaluation',
          'AppVersion': '20408',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        validateStatus: (_) => true,
      ),
    );
    final status = res.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw ApiException('试卷导出失败($status)');
    }
    return Uint8List.fromList(res.data ?? const <int>[]);
  }

  /// 订正任务详情：`GET Task/GetRevisingTaskAsync`，结构与 `GetExamTaskAsync`
  /// 相同，每道题多一个 `needRevise`。
  static Future<Map<String, dynamic>> getRevisingTask(int taskId) async {
    if (taskId <= 0) throw ApiException('无效的测评编号');
    final data = await ApiClient.instance.request(
      '/api/services/app/Task/GetRevisingTaskAsync',
      query: {'id': taskId},
    );
    final result = _unwrap(data);
    return result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
  }

  /// 求讲解：`POST Task/AskForHelpAsync`，交卷前后都能反复改。
  static Future<void> askForHelp({
    required int examTaskId,
    required int questionId,
    required bool value,
  }) async {
    await ApiClient.instance.request(
      '/api/services/app/Task/AskForHelpAsync',
      method: 'POST',
      data: jsonEncode({
        'askForHelp': value,
        'examTaskId': examTaskId,
        'questionId': questionId,
      }),
    );
  }

  /// 交卷：`POST Task/CompleteAsync?id=&isRevising=`。
  static Future<void> completeTask({
    required int taskId,
    bool isRevising = false,
  }) async {
    await ApiClient.instance.request(
      '/api/services/app/Task/CompleteAsync',
      method: 'POST',
      query: {'id': taskId, 'isRevising': isRevising},
    );
  }

  /// 从 `GetQuestionViewAsync` 的结果里取**标准答案**。
  ///
  /// 接口把批改参考答案放在 `answerList[].examComments`（兜底 `revisingComments`），
  /// 只认字母 / √ ×；解答题的图片作答返回 null。
  static String? standardAnswerLabel(Map<String, dynamic> detail) {
    final list = detail['answerList'];
    if (list is! List || list.isEmpty) return null;
    final first = list.first;
    if (first is! Map) return null;
    final comments = first['examComments'];
    final revising = first['revisingComments'];
    final raw = comments is List && comments.isNotEmpty ? comments : revising;
    if (raw is! List) return null;
    final values = raw
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (values.isEmpty) return null;
    const judge = {'√', '×', '✓', '✗', '对', '错'};
    final isChoice = values.every(
      (value) => RegExp(r'^[A-H]$').hasMatch(value) || judge.contains(value),
    );
    return isChoice ? values.join('、') : null;
  }

  /// 按大题分组（保留 `groups[].questions[]` 的结构），空大题会被丢掉。
  static List<ExamGroup> groupsOf(Map<String, dynamic> task) {
    final groups = task['groups'];
    if (groups is! List) return const <ExamGroup>[];
    return groups
        .whereType<Map>()
        .map((e) => ExamGroup.fromJson(Map<String, dynamic>.from(e)))
        .where((group) => group.questions.isNotEmpty)
        .toList();
  }
}
