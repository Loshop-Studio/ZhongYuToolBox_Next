import 'dart:convert';

import '../../core/storage/local_store.dart';
import '../../core/storage/session_manager.dart';

/// 单题作答的本地草稿。
///
/// `/Question/View` 在交卷前不一定把刚提交的答案带回来，所以这里按
/// 「账号 + taskId + questionId」存一份，重新打开题目时先把草稿填回去。
class ExamAnswerDraftStore {
  ExamAnswerDraftStore._();

  static final ExamAnswerDraftStore instance = ExamAnswerDraftStore._();

  final Map<String, List<String>> _cache = <String, List<String>>{};

  String _accountKey() {
    try {
      final session = SessionManager.instance.session;
      final origin = Uri.tryParse(session.apiBaseUrl)?.origin ?? '';
      return '${origin}_${session.userId}';
    } catch (_) {
      // 未登录 / 测试环境没有会话时退化成公共 key
      return 'anon';
    }
  }

  String _safe(String value) => value.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  String _key(int taskId, int questionId) =>
      'exam_answer_${_safe(_accountKey())}_${taskId}_$questionId';

  Future<List<String>?> read(int taskId, int questionId) async {
    final key = _key(taskId, questionId);
    final cached = _cache[key];
    if (cached != null) return cached;
    try {
      final raw = await LocalStore.instance.readSecret(key);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      final answers = decoded.map((e) => e.toString()).toList();
      _cache[key] = answers;
      return answers;
    } catch (_) {
      return null;
    }
  }

  Future<void> save(int taskId, int questionId, List<String> answers) async {
    final key = _key(taskId, questionId);
    _cache[key] = answers;
    await LocalStore.instance.writeSecret(key, jsonEncode(answers));
  }

  Future<void> clear(int taskId, int questionId) async {
    final key = _key(taskId, questionId);
    _cache.remove(key);
    await LocalStore.instance.writeSecret(key, '');
  }
}
