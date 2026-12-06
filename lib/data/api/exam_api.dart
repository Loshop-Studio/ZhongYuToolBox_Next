import 'dart:convert';

import '../../core/network/api_client.dart';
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
    final data = await ApiClient.instance
        .request('/api/services/app/Task/GetExamTaskAsync', query: {'id': examId});
    final result = _unwrap(data);
    return result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> getOverview(int examId) async {
    if (examId <= 0) throw ApiException('无效的测评编号');
    final data = await ApiClient.instance.request(
      '/api/services/app/LearningSituations/GetExamOverviewAsync',
      query: {'examId': examId},
      headers: _webHeaders,
    );
    final result = _unwrap(data);
    return result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> getQuestionAnalysis(int examId) async {
    if (examId <= 0) throw ApiException('无效的测评编号');
    final data = await ApiClient.instance.request(
      '/api/services/app/LearningSituations/GetQuestionAnalysisAsync',
      query: {'examId': examId},
      headers: _webHeaders,
    );
    final result = _unwrap(data);
    return result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
  }

  /// 单题 HTML（含解析）
  static Future<String> getQuestionHtml(int qstId) async {
    if (qstId <= 0) throw ApiException('无效的题目编号');
    return ApiClient.instance
        .getText('/Question/View/$qstId?showAnalysis=true');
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
            result.addAll(questions.whereType<Map>().map(
                  (e) => ExamQuestion.fromJson(Map<String, dynamic>.from(e)),
                ));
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
  }) async {
    await ApiClient.instance.request(
      '/api/services/app/Task/ExamAnswerAsync',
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
