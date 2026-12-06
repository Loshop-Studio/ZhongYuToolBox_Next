import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../data/api/exam_api.dart';
import '../../shared/widgets/common.dart';

/// 某个学生的整份答卷（二级页面）。答案直接铺在每道题下面，不再进三级页面。
///
/// 数据：`GetStudentTestPaperDetailAsync?examId=&studentId=`。
class ExamStudentPaperPage extends StatefulWidget {
  const ExamStudentPaperPage({
    super.key,
    required this.examId,
    required this.studentId,
    required this.title,
    this.initialPaper,
  });

  final int examId;
  final int studentId;
  final String title;

  /// 测试 / 预览用：直接给答卷数据，跳过网络。
  final Map<String, dynamic>? initialPaper;

  @override
  State<ExamStudentPaperPage> createState() => _ExamStudentPaperPageState();
}

class _ExamStudentPaperPageState extends State<ExamStudentPaperPage> {
  Map<String, dynamic>? _paper;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final preset = widget.initialPaper;
    if (preset != null) {
      _paper = preset;
      _loading = false;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final paper = await ExamApi.getStudentPaperDetail(
        examId: widget.examId,
        studentId: widget.studentId,
      );
      if (!mounted) return;
      setState(() {
        _paper = paper;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, overflow: TextOverflow.ellipsis)),
      body: _loading
          ? const LoadingView(text: '正在读取答卷…')
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final groups = (_paper?['groupDetails'] as List?) ?? const [];
    // 先把「组 → 题目」拍平，标题只在组的第一题前出现一次
    final sections = <({String title, List<Map<String, dynamic>> questions})>[];
    for (final group in groups.whereType<Map>()) {
      final details = ((group['questionDetails'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (details.isEmpty) continue;
      final number = (group['number'] ?? '').toString();
      final name = (group['title'] ?? '').toString();
      sections.add((
        title: number.isEmpty ? name : '$number、$name',
        questions: details,
      ));
    }
    if (sections.isEmpty) {
      return const EmptyView(
        icon: Icons.fact_check_outlined,
        text: '接口没有返回这位学生的答卷（学生账号通常无权限，需老师账号）',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        for (final section in sections) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
            child: Text(
              section.title,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final question in section.questions)
            _QuestionCard(question: question, scheme: scheme),
        ],
      ],
    );
  }
}

/// 单题：题号 + 得分，下面直接列「我的答案 / 标准答案 / 批改 / 订正答案」。
class _QuestionCard extends StatelessWidget {
  const _QuestionCard({required this.question, required this.scheme});

  final Map<String, dynamic> question;
  final ColorScheme scheme;

  static List<String> _values(Object? list, String key) {
    if (list is! List) return const [];
    final result = <String>[];
    for (final item in list.whereType<Map>()) {
      final raw = item[key];
      if (raw is List) {
        result.addAll(raw.map((e) => e.toString()).where((e) => e.isNotEmpty));
      }
    }
    return result;
  }

  static bool _isImage(String value) {
    final lower = value.toLowerCase().split('?').first;
    return lower.startsWith('http') &&
        (lower.endsWith('.webp') ||
            lower.endsWith('.png') ||
            lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg') ||
            lower.endsWith('.gif'));
  }

  static String _scoreText(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final score = (question['score'] as num?)?.toDouble() ?? 0;
    final got = (question['gotScore'] as num?)?.toDouble() ?? 0;
    final mine = _values(question['studentAnswers'], 'answers');
    final comments = _values(question['studentAnswers'], 'comments');
    final standard = _values(question['standardAnswers'], 'answers');
    final revised = _values(question['revisingAnswers'], 'answers');
    final full = score > 0 && got >= score;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '第 ${question['number'] ?? ''} 题',
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '${_scoreText(got)} / ${_scoreText(score)}',
                style: textTheme.labelSmall?.copyWith(
                  color: full ? scheme.primary : scheme.error,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _AnswerRow(label: '我的答案', values: mine, empty: '未作答'),
          if (comments.isNotEmpty)
            _AnswerRow(label: '批改', values: comments),
          if (standard.isNotEmpty)
            _AnswerRow(label: '标准答案', values: standard),
          if (revised.isNotEmpty)
            _AnswerRow(label: '订正答案', values: revised),
        ],
      ),
    );
  }
}

class _AnswerRow extends StatelessWidget {
  const _AnswerRow({
    required this.label,
    required this.values,
    this.empty = '—',
  });

  final String label;
  final List<String> values;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: values.isEmpty
                ? Text(
                    empty,
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final value in values)
                        _QuestionCard._isImage(value)
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  value,
                                  width: 140,
                                  fit: BoxFit.fitWidth,
                                  errorBuilder: (_, _, _) => Container(
                                    width: 140,
                                    height: 80,
                                    color: scheme.surfaceContainerHighest,
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.broken_image_outlined,
                                    ),
                                  ),
                                ),
                              )
                            : Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  value,
                                  style: textTheme.bodySmall,
                                ),
                              ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
