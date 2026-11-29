import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/util/urls.dart';
import '../../data/api/oss_api.dart';
import '../../data/models/quiz.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/image_preview.dart';
import 'quiz_answer_board_page.dart';
import 'quiz_controller.dart';
import 'quiz_widgets.dart';

/// 优客畅学习题页面。
///
/// 两种模式：
/// - [QuizMode.practice]：做题（`startQuiz`），每题单独提交，答案可显示 / 隐藏；
/// - [QuizMode.review]：查看已完成的习题（`showQuiz`），展开参考答案和解析。
class QuizPage extends StatefulWidget {
  const QuizPage({
    super.key,
    required this.courseId,
    required this.catalogId,
    required this.groupId,
    this.initialMode = QuizMode.practice,
    this.statistic = false,
    this.api = const QuizApi(),
    this.onCompleted,
  });

  final int courseId;
  final int catalogId;
  final int groupId;
  final QuizMode initialMode;

  /// 「查看分析」入口：复用查看页，标题显示为习题分析。
  final bool statistic;

  final QuizApi api;
  final ValueChanged<QuizCompletion>? onCompleted;

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  late final QuizController _controller;

  /// 画板答题先留在本地，点提交时才上传，重画不会产生多余文件。
  final Map<String, Uint8List> _drafts = <String, Uint8List>{};
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _controller = QuizController(
      courseId: widget.courseId,
      catalogId: widget.catalogId,
      groupId: widget.groupId,
      mode: widget.initialMode,
      api: widget.api,
    );
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _refreshQuiz() async {
    await _controller.load();
    if (!mounted) return;
    final error = _controller.error;
    if (error != null) showToast(context, error);
  }

  Future<void> _submitChoice(QuizQuestion question) async {
    try {
      final correct = await _controller.submitChoice(question);
      if (!mounted) return;
      showToast(context, correct ? '回答正确' : '回答错误，看看参考答案吧');
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  Future<void> _drawAnswer(QuizQuestion question) async {
    final bytes = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const QuizAnswerBoardPage(),
      ),
    );
    if (bytes == null || !mounted) return;
    setState(() => _drafts[question.id] = bytes);
  }

  Future<void> _submitEssay(QuizQuestion question) async {
    final bytes = _drafts[question.id];
    if (bytes == null) {
      showToast(context, '请先在画板上作答');
      return;
    }
    setState(() => _uploading = true);
    try {
      final userId = await OssApi.fetchUserId();
      final fileName =
          'quiz_${question.id}_${DateTime.now().millisecondsSinceEpoch}.png';
      final url = await OssApi.uploadBytes(
        bytes: bytes,
        fileName: fileName,
        userId: userId,
        fc: 'study_v2',
        mime: 'image/png',
      );
      if (!mounted) return;
      await _controller.submitEssay(
        question,
        answerEx: url,
        correct: _controller.essayCorrectFor(question),
      );
      if (!mounted) return;
      setState(() => _drafts.remove(question.id));
      showToast(context, '作答已提交');
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _resetQuestion(QuizQuestion question) {
    setState(() => _drafts.remove(question.id));
    _controller.resetQuestion(question);
  }

  Future<void> _finish() async {
    final quiz = _controller.quiz;
    if (quiz == null || _controller.completing) return;
    final unanswered = quiz.total - quiz.answeredCount;
    if (unanswered > 0) {
      final confirmed = await confirmDialog(
        context,
        title: '完成练习',
        content: '还有 $unanswered 题未作答。完成后会进入查看模式，未作答题不能再修改，确定完成吗？',
        confirmText: '完成',
      );
      if (!confirmed || !mounted) return;
    }
    try {
      final result = await _controller.complete();
      widget.onCompleted?.call(
        QuizCompletion(groupId: quiz.groupId, progress: result.progress),
      );
      if (!mounted) return;
      showToast(context, '练习已完成，可查看参考答案');
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  void _openAnswerImage(QuizQuestion question) {
    if (question.answerEx.trim().isEmpty) return;
    showImagePreview(
      context,
      url: imageDisplayUrl(absoluteOssUrl(question.answerEx)),
      name: '我的作答',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final review = _controller.mode == QuizMode.review;
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            title: Text(
              review ? (widget.statistic ? '习题分析' : '习题解析') : '习题',
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              if (!review)
                TextButton.icon(
                  onPressed: _controller.quiz == null
                      ? null
                      : _controller.toggleAnswer,
                  icon: Icon(
                    _controller.showAnswer
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                  ),
                  label: Text(_controller.showAnswer ? '隐藏答案' : '显示答案'),
                ),
              if (!review)
                IconButton(
                  tooltip: '刷新习题',
                  onPressed: _controller.loading ? null : _refreshQuiz,
                  icon: const Icon(Icons.refresh),
                ),
              const SizedBox(width: 4),
            ],
          ),
          body: _buildBody(review),
        );
      },
    );
  }

  Widget _buildBody(bool review) {
    final quiz = _controller.quiz;
    if (quiz == null) {
      if (_controller.loading) return const LoadingView(text: '正在加载习题…');
      if (_controller.error != null) {
        return ErrorView(
          message: _controller.error!,
          onRetry: _controller.load,
        );
      }
      return const SizedBox.shrink();
    }
    if (quiz.questions.isEmpty) {
      return const EmptyView(icon: Icons.assignment_outlined, text: '该习题暂无题目');
    }
    final question = _controller.currentQuestion;
    final index = _controller.currentIndex;
    final desktop = context.isDesktopLayout;
    final card = question == null
        ? null
        : QuizQuestionCard(
            controller: _controller,
            question: question,
            desktop: desktop,
            uploading: _uploading,
            draftBytes: _drafts[question.id],
            onSubmitChoice: () => _submitChoice(question),
            onDraw: () => _drawAnswer(question),
            onSubmitEssay: () => _submitEssay(question),
            onReset: () => _resetQuestion(question),
            onOpenAnswerImage: () => _openAnswerImage(question),
          );
    return Column(
      children: [
        QuizSummaryHeader(
          quiz: quiz,
          currentIndex: index,
          review: review,
          onSelect: _controller.setCurrentIndex,
        ),
        Expanded(
          child: card == null
              ? const SizedBox.shrink()
              : desktop
              // 桌面端两栏：左侧题目 + 解析，右侧我的作答，各自滚动。
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: card,
                )
              : SingleChildScrollView(
                  key: ValueKey<String>(question?.id ?? ''),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: card,
                ),
        ),
        _buildBottomBar(quiz, review),
      ],
    );
  }

  Widget _buildBottomBar(QuizDetail quiz, bool review) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final index = _controller.currentIndex;
    final total = quiz.total;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(
            top: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton.outlined(
                  tooltip: '上一题',
                  onPressed: index <= 0
                      ? null
                      : () => _controller.setCurrentIndex(index - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '第 ${index + 1} / $total 题',
                      style: textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                IconButton.outlined(
                  tooltip: '下一题',
                  onPressed: index >= total - 1
                      ? null
                      : () => _controller.setCurrentIndex(index + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            if (!review) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _controller.completing ? null : _finish,
                  icon: _controller.completing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_circle_outline),
                  label: Text(_controller.completing ? '正在完成…' : '完成练习'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
