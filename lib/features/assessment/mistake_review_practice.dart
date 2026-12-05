import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/theme/app_theme.dart';
import '../../data/api/mistake_v2_api.dart';
import '../../data/models/mistake_review.dart';
import '../../shared/widgets/common.dart';
import 'mistake_v2_detail_view.dart';

/// 新版错题本 · 复习练习页。
///
/// 流程与官方 APK 一致：开始会话 → 取下一题 → 自评「答对了 / 答错了」
/// → 提交 → 下一题；一轮完成但还有剩余时自动进入下一轮；
/// 全部完成或主动退出时调用结束接口并展示本次汇总。
class MistakeReviewPracticePage extends StatefulWidget {
  const MistakeReviewPracticePage({
    super.key,
    required this.sessionId,
    required this.mode,
    required this.modeName,
    this.questionLoader,
    this.submitter,
    this.finisher,
  });

  final int sessionId;
  final int mode;
  final String modeName;

  /// 测试注入点。
  final Future<ReviewQuestion> Function(int sessionId, bool continueNextRound)?
  questionLoader;
  final Future<ReviewSubmitResult> Function({
    required int sessionId,
    required int itemId,
    required bool isCorrect,
  })?
  submitter;
  final Future<ReviewFinishResult> Function(int sessionId)? finisher;

  @override
  State<MistakeReviewPracticePage> createState() =>
      _MistakeReviewPracticePageState();
}

class _MistakeReviewPracticePageState extends State<MistakeReviewPracticePage> {
  ReviewQuestion? _question;
  ReviewSummary? _lastSummary;
  bool _loading = true;
  bool _submitting = false;
  bool _finishing = false;
  bool _showAnswers = false;
  String? _error;
  bool _retryContinueNextRound = false;
  bool _errorFromAdvance = false;

  int get _submittedCount =>
      _question?.summary.submittedCount ?? _lastSummary?.submittedCount ?? 0;

  @override
  void initState() {
    super.initState();
    _loadFirst();
  }

  Future<void> _loadFirst() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final loader =
          widget.questionLoader ??
          (int sessionId, bool continueNextRound) =>
              MistakeV2Api.getNextReviewQuestion(
                sessionId,
                continueNextRound: continueNextRound,
              );
      final question = await loader(widget.sessionId, false);
      if (!mounted) return;
      setState(() {
        _question = question;
        _lastSummary = question.summary;
        _loading = false;
        _showAnswers = false;
      });
      if (!question.hasQuestion) {
        // 没有题就直接收尾，避免停在空页面。
        await _finish(summary: question.summary);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
        _errorFromAdvance = false;
      });
    }
  }

  Future<void> _advance({required bool continueNextRound}) async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final loader =
          widget.questionLoader ??
          (int sessionId, bool continueNextRound) =>
              MistakeV2Api.getNextReviewQuestion(
                sessionId,
                continueNextRound: continueNextRound,
              );
      final question = await loader(widget.sessionId, continueNextRound);
      if (!mounted) return;
      setState(() {
        _question = question;
        _lastSummary = question.summary;
        _submitting = false;
        _showAnswers = false;
      });
      if (!question.hasQuestion) {
        await _finish(
          summary: question.summary,
          completed: question.isAllCompleted,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _submitting = false;
        _retryContinueNextRound = continueNextRound;
        _errorFromAdvance = true;
      });
    }
  }

  Future<void> _submit(bool isCorrect) async {
    final question = _question;
    if (question == null || _submitting || _finishing) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final submit =
          widget.submitter ??
          ({
            required int sessionId,
            required int itemId,
            required bool isCorrect,
          }) => MistakeV2Api.submitReviewResult(
            sessionId: sessionId,
            itemId: itemId,
            isCorrect: isCorrect,
          );
      final result = await submit(
        sessionId: widget.sessionId,
        itemId: question.itemId,
        isCorrect: isCorrect,
      );
      if (!mounted || _finishing) return;
      _showSubmitFeedback(result);
      _lastSummary = result.summary;
      if (result.isAllCompleted) {
        setState(() => _submitting = false);
        await _finish(summary: result.summary, completed: true);
        return;
      }
      await _advance(continueNextRound: result.isCurrentRoundCompleted);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showToast(context, '提交失败：${errorText(e)}');
    }
  }

  void _showSubmitFeedback(ReviewSubmitResult result) {
    final String text;
    if (!result.isCorrect) {
      text = '答错了，已加入待加强';
    } else if (result.enteredMastered) {
      text = '答对了，已进入已掌握';
    } else if (result.isPromoted) {
      text = '答对了，已进入巩固';
    } else {
      text = '答对了';
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          duration: const Duration(milliseconds: 1400),
        ),
      );
  }

  Future<void> _finish({ReviewSummary? summary, bool completed = false}) async {
    if (_finishing) return;
    setState(() {
      _finishing = true;
      _error = null;
    });
    ReviewSummary result = summary ?? _lastSummary ?? ReviewSummary.empty;
    try {
      final finish =
          widget.finisher ??
          (int sessionId) => MistakeV2Api.finishReviewSession(sessionId);
      final response = await finish(widget.sessionId);
      if (response.summary.totalCount > 0) result = response.summary;
    } catch (e) {
      if (!mounted) return;
      // 结束接口失败：已提交的题仍然有效，允许直接返回，但提示一下。
      showToast(context, '结束练习失败：${errorText(e)}');
    }
    if (!mounted) return;
    if (result.submittedCount == 0 && !completed) {
      Navigator.of(context).pop(true);
      return;
    }
    final summarySheet = _ReviewSummarySheet(
      summary: result,
      completed: completed,
      modeName: widget.modeName,
    );
    if (context.isDesktopLayout) {
      await showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.only(top: 20),
              child: summarySheet,
            ),
          ),
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => summarySheet,
      );
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _confirmExit() async {
    if (_finishing) return;
    if (_submitting) {
      showToast(context, '正在提交，请稍候');
      return;
    }
    final submitted = _submittedCount;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('结束练习？'),
        content: Text(
          submitted > 0 ? '已练 $submitted 题，结束后会保存本次练习结果。' : '还没有开始作答，确定结束吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('继续练习'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('结束'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) await _finish();
  }

  Future<void> _retryAfterError() async {
    if (_error == null) return;
    if (!_errorFromAdvance) {
      await _loadFirst();
      return;
    }
    setState(() => _error = null);
    await _advance(continueNextRound: _retryContinueNextRound);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final question = _question;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: '退出练习',
            onPressed: _finishing ? null : _confirmExit,
            icon: const Icon(Icons.close_rounded),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.modeName,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (question != null && question.totalCount > 0)
                Text(
                  '已练 ${question.summary.submittedCount} / ${question.totalCount} 题',
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: _finishing ? null : _confirmExit,
              child: const Text('结束练习'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) return const LoadingView(text: '正在准备练习…');
    if (_error != null) {
      return ErrorView(message: _error!, onRetry: _retryAfterError);
    }
    final question = _question;
    if (question == null || !question.hasQuestion) {
      return EmptyView(
        icon: Icons.task_alt,
        text: _finishing ? '正在生成练习结果…' : '本轮已全部完成',
        action: _finishing
            ? null
            : FilledButton(
                onPressed: () => _finish(completed: true),
                child: const Text('查看本次结果'),
              ),
      );
    }

    final desktop = context.isDesktopLayout;
    return Column(
      children: [
        _PracticeProgress(question: question),
        _QuestionMeta(question: question),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: MistakeV2DetailView(
              key: ValueKey<int>(question.itemId),
              itemId: '${question.itemId}',
              custom: question.isCustom,
              fallbackStem: question.stemShoot,
              initialDetail: question.questionDetail,
              showAnalysis: false,
              showPanel: _showAnswers,
              panelAxis: desktop ? Axis.horizontal : Axis.vertical,
              initialPanelFraction: desktop ? 0.38 : 0.34,
              panelPlaceholder: desktop
                  ? _AnswerPlaceholder(
                      onShow: () => setState(() => _showAnswers = true),
                      submitting: _submitting,
                      onWrong: _submitting ? null : () => _submit(false),
                      onCorrect: _submitting ? null : () => _submit(true),
                    )
                  : null,
              panelFooter: desktop
                  ? _PracticePanelFooter(
                      onHide: () => setState(() => _showAnswers = false),
                      submitting: _submitting,
                      onWrong: _submitting ? null : () => _submit(false),
                      onCorrect: _submitting ? null : () => _submit(true),
                    )
                  : null,
            ),
          ),
        ),
        if (!desktop)
          _ActionBar(
            submitting: _submitting,
            panelVisible: _showAnswers,
            onTogglePanel: () => setState(() => _showAnswers = !_showAnswers),
            onWrong: _submitting ? null : () => _submit(false),
            onCorrect: _submitting ? null : () => _submit(true),
          ),
      ],
    );
  }
}

class _PracticeProgress extends StatelessWidget {
  const _PracticeProgress({required this.question});

  final ReviewQuestion question;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final total = question.totalCount <= 0 ? 1 : question.totalCount;
    final value = (question.summary.submittedCount / total).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 6,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Spacer(),
              Text(
                '本轮剩 ${question.currentRoundRemainingCount} 题',
                style: textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuestionMeta extends StatelessWidget {
  const _QuestionMeta({required this.question});

  final ReviewQuestion question;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final number = question.number?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          if (question.topicName.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                question.topicName,
                style: textTheme.labelSmall?.copyWith(
                  color: scheme.onSecondaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (question.topicName.isNotEmpty) const SizedBox(width: 10),
          Expanded(
            child: Text(
              question.displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (number.isNotEmpty)
            Text(
              '第 $number 题',
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _JudgeButtons extends StatelessWidget {
  const _JudgeButtons({
    required this.submitting,
    required this.onWrong,
    required this.onCorrect,
    this.expand = false,
  });

  final bool submitting;
  final VoidCallback? onWrong;
  final VoidCallback? onCorrect;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final wrong = OutlinedButton.icon(
      onPressed: onWrong,
      icon: const Icon(Icons.close_rounded, size: 18),
      label: const Text('答错了'),
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.error,
        side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
        minimumSize: const Size(0, 46),
      ),
    );
    final correct = FilledButton.icon(
      onPressed: onCorrect,
      icon: submitting
          ? SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.onPrimary,
              ),
            )
          : const Icon(Icons.check_rounded, size: 18),
      label: const Text('答对了'),
      style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
    );

    if (expand) {
      return Row(
        children: [
          Expanded(child: wrong),
          const SizedBox(width: 12),
          Expanded(child: correct),
        ],
      );
    }
    return Row(
      children: [
        SizedBox(width: 156, child: wrong),
        const SizedBox(width: 12),
        SizedBox(width: 156, child: correct),
      ],
    );
  }
}

/// 移动端底部操作条。
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.submitting,
    required this.panelVisible,
    required this.onTogglePanel,
    required this.onWrong,
    required this.onCorrect,
  });

  final bool submitting;
  final bool panelVisible;
  final VoidCallback onTogglePanel;
  final VoidCallback? onWrong;
  final VoidCallback? onCorrect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 560;
              final answerButton = TextButton.icon(
                onPressed: submitting ? null : onTogglePanel,
                icon: Icon(
                  panelVisible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                ),
                label: Text(panelVisible ? '收起答案' : '显示答案'),
              );

              if (narrow) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 2),
                    Align(alignment: Alignment.centerLeft, child: answerButton),
                    const SizedBox(height: 6),
                    _JudgeButtons(
                      submitting: submitting,
                      onWrong: onWrong,
                      onCorrect: onCorrect,
                      expand: true,
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  answerButton,
                  const Spacer(),
                  _JudgeButtons(
                    submitting: submitting,
                    onWrong: onWrong,
                    onCorrect: onCorrect,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 桌面端练习：答案面板收起时的右侧占位。
class _AnswerPlaceholder extends StatelessWidget {
  const _AnswerPlaceholder({
    required this.onShow,
    required this.submitting,
    required this.onWrong,
    required this.onCorrect,
  });

  final VoidCallback onShow;
  final bool submitting;
  final VoidCallback? onWrong;
  final VoidCallback? onCorrect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Column(
        children: [
          Expanded(
            child: InkWell(
              onTap: onShow,
              borderRadius: BorderRadius.circular(20),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 46,
                      color: scheme.primary,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '点击显示答案查看',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '我的答案 / 补充讲解 / 笔记',
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _JudgeButtons(
            submitting: submitting,
            onWrong: onWrong,
            onCorrect: onCorrect,
            expand: true,
          ),
        ],
      ),
    );
  }
}

/// 桌面端练习：答案面板展开时底部的收起/判题操作。
class _PracticePanelFooter extends StatelessWidget {
  const _PracticePanelFooter({
    required this.onHide,
    required this.submitting,
    required this.onWrong,
    required this.onCorrect,
  });

  final VoidCallback onHide;
  final bool submitting;
  final VoidCallback? onWrong;
  final VoidCallback? onCorrect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onHide,
              icon: const Icon(Icons.visibility_off_outlined, size: 18),
              label: const Text('收起答案'),
            ),
          ),
          const SizedBox(height: 4),
          _JudgeButtons(
            submitting: submitting,
            onWrong: onWrong,
            onCorrect: onCorrect,
            expand: true,
          ),
        ],
      ),
    );
  }
}

/// 本次练习汇总。
class _ReviewSummarySheet extends StatelessWidget {
  const _ReviewSummarySheet({
    required this.summary,
    required this.completed,
    required this.modeName,
  });

  final ReviewSummary summary;
  final bool completed;
  final String modeName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    completed
                        ? Icons.celebration_rounded
                        : Icons.check_circle_rounded,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        completed ? '练习全部完成' : '练习已结束',
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        modeName,
                        style: textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                _SummaryStat(
                  value: summary.submittedCount,
                  label: '已练',
                  color: scheme.primary,
                ),
                _SummaryStat(
                  value: summary.rightCount,
                  label: '答对',
                  color: AppTheme.semantic(const Color(0xFF1B7A4B), scheme),
                ),
                _SummaryStat(
                  value: summary.wrongCount,
                  label: '答错',
                  color: scheme.error,
                ),
              ],
            ),
            if (summary.promotedCount > 0 || summary.masteredCount > 0) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (summary.promotedCount > 0)
                      Text(
                        '${summary.promotedCount} 题进入巩固',
                        style: textTheme.bodyMedium,
                      ),
                    if (summary.masteredCount > 0)
                      Text(
                        '${summary.masteredCount} 题进入已掌握',
                        style: textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.value,
    required this.label,
    required this.color,
  });

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            '$value',
            style: textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          Text(
            label,
            style: textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
