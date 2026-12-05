import 'dart:convert';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../data/models/mistake_filter.dart';
import '../../data/models/mistake_review.dart';
import '../../data/models/mistake_v2.dart';

class MistakeV2Api {
  MistakeV2Api._();

  /// 取出 ABP 响应里的 `result`；`success: false` 时抛出可展示的错误。
  static Map<String, dynamic> _result(dynamic data) {
    if (data is! Map) throw ApiException('响应格式异常');
    if (data['success'] == false) {
      final error = data['error'];
      final message = error is Map ? error['message'] : null;
      throw ApiException((message ?? data['message'] ?? '请求失败').toString());
    }
    final result = data['result'];
    if (result is! Map) throw ApiException('响应缺少 result');
    return Map<String, dynamic>.from(result);
  }

  static Future<List<MistakeTopic>> getTopics() async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeBook/GetMistakeBookFilterOptionsAsync',
    );
    final result = data is Map ? data['result'] : null;
    final topics = result is Map ? result['topics'] : null;
    if (topics is! List) return const [];
    return topics
        .whereType<Map>()
        .map((e) => MistakeTopic.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// 当前账号的全部科目（含还没有错题的科目），用于新建错题。
  static Future<List<MistakeTopic>> getMyTopics() async {
    final data = await ApiClient.instance.request(
      '/api/services/app/User/GetMyTopics',
    );
    final result = data is Map ? data['result'] : null;
    if (result is! List) return const [];
    return result.whereType<Map>().where((e) => e['isActive'] != false).map((
      e,
    ) {
      final map = Map<String, dynamic>.from(e);
      return MistakeTopic(
        id: (map['id'] as num?)?.toInt() ?? 0,
        name: (map['content'] ?? '').toString(),
        count: 0,
      );
    }).toList();
  }

  static Future<List<MistakeTag>> getMyTags() async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeBook/GetMyTags',
    );
    final result = data is Map ? data['result'] : null;
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((e) => MistakeTag.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<({List<MistakeItemV2> items, int total})> search({
    List<int> topicIds = const [],
    int skipCount = 0,
    int maxResultCount = 30,
    List<int> diff = const [],
    List<int> attainedLevel = const [],
    List<int> errorReason = const [],
    List<int> tagIdList = const [],
    bool haveNoTag = false,
    int timeType = 0,
    String? startTime,
    String? endTime,
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeBook/SearchMistakeQstItemsAsync',
      method: 'POST',
      data: jsonEncode({
        'attainedLevel': attainedLevel,
        'diff': diff,
        'errorReason': errorReason,
        'haveNoTag': haveNoTag,
        'maxResultCount': maxResultCount,
        'skipCount': skipCount,
        'tagIdList': tagIdList,
        'timeType': timeType,
        if (timeType == 3 && startTime != null) 'startTime': startTime,
        if (timeType == 3 && endTime != null) 'endTime': endTime,
        'topicIds': topicIds,
      }),
    );
    final result = data is Map ? data['result'] : null;
    if (result is! Map) return (items: const <MistakeItemV2>[], total: 0);
    final rows = result['items'];
    return (
      items: rows is List
          ? rows
                .whereType<Map>()
                .map(
                  (e) => MistakeItemV2.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const <MistakeItemV2>[],
      total: (result['totalCount'] as num?)?.toInt() ?? 0,
    );
  }

  /// 新建自定义错题，返回新错题的 itemId。
  static Future<int> addCustomMistake({
    required String title,
    required int topicId,
    required List<String> extraStems,
    List<String> extraAnswers = const [],
    int? diff,
    int? attainedLevel,
    int? errorReason,
    List<int> tagIds = const [],
  }) async {
    if (extraStems.isEmpty) throw ApiException('请至少上传一张题干图片');
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeBook/AddCustomMistakeQstItemAsync',
      method: 'POST',
      data: jsonEncode({
        'title': title,
        'topicId': topicId,
        'stemShoot': extraStems.first,
        'extraStems': extraStems.take(2).toList(),
        'extraAnswers': extraAnswers.take(2).toList(),
        'diff': ?diff,
        'attainedLevel': ?attainedLevel,
        'errorReason': ?errorReason,
        if (tagIds.isNotEmpty) 'tagIdList': tagIds,
      }),
    );
    if (data is! Map) throw ApiException('响应格式异常');
    if (data['success'] == false) {
      final error = data['error'];
      final message = error is Map ? error['message'] : null;
      throw ApiException((message ?? '创建错题失败').toString());
    }
    return (data['result'] as num?)?.toInt() ?? 0;
  }

  /// 编辑自定义错题（图片 + 标题/科目/可选标签）。
  static Future<void> updateCustomMistake({
    required int id,
    required String title,
    required int topicId,
    required List<String> extraStems,
    List<String> extraAnswers = const [],
    int? diff,
    int? attainedLevel,
    int? errorReason,
    List<int> tagIds = const [],
  }) async {
    if (extraStems.isEmpty) throw ApiException('请至少保留一张题干图片');
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeBook/UpdateCustomMistakeQstItemAsync',
      method: 'POST',
      data: jsonEncode({
        'id': id,
        'title': title,
        'topicId': topicId,
        'stemShoot': extraStems.first,
        'extraStems': extraStems.take(2).toList(),
        'extraAnswers': extraAnswers.take(2).toList(),
        'diff': diff,
        'attainedLevel': attainedLevel,
        'errorReason': errorReason,
        'tagIdList': tagIds,
      }),
    );
    if (data is Map && data['success'] == false) {
      final error = data['error'];
      final message = error is Map ? error['message'] : null;
      throw ApiException((message ?? '保存错题失败').toString());
    }
  }

  /// 编辑普通错题（只改标题/科目/可选属性与标签）。
  static Future<void> updateMistake({
    required int id,
    required String title,
    required int topicId,
    int? diff,
    int? attainedLevel,
    int? errorReason,
    List<int> tagIds = const [],
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeBook/UpdateMistakeQstItemAsync',
      method: 'POST',
      data: jsonEncode({
        'id': id,
        'title': title,
        'topicId': topicId,
        'diff': diff,
        'attainedLevel': attainedLevel,
        'errorReason': errorReason,
        'tagIdList': tagIds,
      }),
    );
    if (data is Map && data['success'] == false) {
      final error = data['error'];
      final message = error is Map ? error['message'] : null;
      throw ApiException((message ?? '保存错题失败').toString());
    }
  }

  /// 新建或重命名标签；id 为空表示新建。
  static Future<int> createOrUpdateTag({int? id, required String name}) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeBook/CreateOrUpdateTagAsync',
      method: 'POST',
      data: jsonEncode({'id': ?id, 'name': name}),
    );
    if (data is! Map) throw ApiException('响应格式异常');
    if (data['success'] == false) {
      final error = data['error'];
      final message = error is Map ? error['message'] : null;
      throw ApiException((message ?? '保存标签失败').toString());
    }
    return (data['result'] as num?)?.toInt() ?? 0;
  }

  /// 删除错题（会从所有错题集移除，不可恢复）。
  static Future<void> removeMistakeItems({
    required int bookId,
    required List<int> itemIds,
  }) async {
    if (bookId <= 0 || itemIds.isEmpty) return;
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeBook/MultiRemoveMistakeItemsAsync',
      method: 'POST',
      data: jsonEncode({'bookId': bookId, 'itemIds': itemIds}),
    );
    if (data is Map && data['success'] == false) {
      final error = data['error'];
      final message = error is Map ? error['message'] : null;
      throw ApiException((message ?? '删除错题失败').toString());
    }
  }

  static Future<Map<String, dynamic>?> getDetail(
    String itemId, {
    required bool custom,
  }) async {
    final data = await ApiClient.instance.request(
      custom
          ? '/api/services/app/MistakeBook/GetCustomMistakeQstItemDetailInfoAsync'
          : '/api/services/app/MistakeBook/GetMistakeQstItemDetailInfoAsync',
      query: {'itemId': itemId},
    );
    final result = data is Map ? data['result'] : null;
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  static Future<ReviewHome> getReviewHome() async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeReview/GetReviewHomeAsync',
    );
    return ReviewHome.fromJson(_result(data));
  }

  /// 开始一次复习：mode 1 推荐练习 / 2 待加强 / 3 巩固中 / 4 已掌握。
  static Future<ReviewSession> startReviewSession(int mode) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeReview/StartReviewSessionAsync',
      method: 'POST',
      data: jsonEncode({'mode': mode}),
    );
    return ReviewSession.fromJson(_result(data));
  }

  /// 取下一题；一轮做完但还有剩余时传 `continueNextRound: true` 进入下一轮。
  static Future<ReviewQuestion> getNextReviewQuestion(
    int sessionId, {
    bool continueNextRound = false,
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeReview/GetNextReviewQuestionAsync',
      query: {'sessionId': sessionId, 'continueNextRound': continueNextRound},
    );
    return ReviewQuestion.fromJson(_result(data));
  }

  /// 提交自评结果（答对 / 答错）。
  static Future<ReviewSubmitResult> submitReviewResult({
    required int sessionId,
    required int itemId,
    required bool isCorrect,
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeReview/SubmitReviewResultAsync',
      method: 'POST',
      data: jsonEncode({
        'sessionId': sessionId,
        'itemId': itemId,
        'isCorrect': isCorrect,
      }),
    );
    return ReviewSubmitResult.fromJson(_result(data));
  }

  /// 结束练习（退出或全部完成），返回本次汇总。
  static Future<ReviewFinishResult> finishReviewSession(int sessionId) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeReview/FinishReviewSessionAsync',
      method: 'POST',
      query: {'sessionId': sessionId},
    );
    return ReviewFinishResult.fromJson(_result(data));
  }

  static Future<List<Map<String, dynamic>>> getCollections() async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeCollection/GetMyCollectionsAsync',
    );
    final result = data is Map ? data['result'] : null;
    final rows = result is Map ? result['items'] : null;
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  static Future<({List<MistakeItemV2> items, int total})> getCollectionItems(
    String collectionId, {
    int skipCount = 0,
    int maxResultCount = 30,
  }) async {
    final data = await ApiClient.instance.request(
      '/api/services/app/MistakeCollection/GetCollectionItemsAsync',
      method: 'POST',
      data: jsonEncode({
        'collectionId': int.tryParse(collectionId) ?? 0,
        'maxResultCount': maxResultCount,
        'skipCount': skipCount,
        'sortDirection': 1,
        'sortType': 0,
      }),
    );
    final result = data is Map ? data['result'] : null;
    if (result is! Map) return (items: const <MistakeItemV2>[], total: 0);
    final rows = result['items'];
    return (
      items: rows is List
          ? rows
                .whereType<Map>()
                .map(
                  (e) => MistakeItemV2.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const <MistakeItemV2>[],
      total: (result['totalCount'] as num?)?.toInt() ?? 0,
    );
  }

  static Future<void> createCollection(String name) async {
    await ApiClient.instance.request(
      '/api/services/app/MistakeCollection/CreateOrUpdateAsync',
      method: 'POST',
      data: jsonEncode({'id': 0, 'name': name}),
    );
  }

  /// 重命名错题集（CreateOrUpdateAsync 传已有 id）。
  static Future<void> renameCollection(int id, String name) async {
    await ApiClient.instance.request(
      '/api/services/app/MistakeCollection/CreateOrUpdateAsync',
      method: 'POST',
      data: jsonEncode({'id': id, 'name': name}),
    );
  }

  /// 追加到错题集（不会影响错题已有的其他错题集）。
  static Future<void> addItemsToCollections({
    required List<int> collectionIds,
    required List<int> itemIds,
  }) async {
    if (collectionIds.isEmpty || itemIds.isEmpty) return;
    await ApiClient.instance.request(
      '/api/services/app/MistakeCollection/AppendItemsToCollectionAsync',
      method: 'POST',
      data: jsonEncode({'collectionIds': collectionIds, 'itemIds': itemIds}),
    );
  }

  static Future<void> removeItemsFromCollection({
    required int collectionId,
    required List<int> itemIds,
  }) async {
    if (itemIds.isEmpty) return;
    await ApiClient.instance.request(
      '/api/services/app/MistakeCollection/RemoveItemsFromCollectionAsync',
      method: 'POST',
      data: jsonEncode({'collectionId': collectionId, 'itemIds': itemIds}),
    );
  }
}
