import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/util/urls.dart';
import '../../data/models/quiz.dart';
import '../../shared/widgets/content_html_view.dart';
import 'quiz_controller.dart';

/// 习题页顶部：标题、作答统计、题号快速跳转。
class QuizSummaryHeader extends StatelessWidget {
  const QuizSummaryHeader({
    super.key,
    required this.quiz,
    required this.currentIndex,
    required this.review,
    required this.onSelect,
  });

  final QuizDetail quiz;
  final int currentIndex;
  final bool review;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final answered = quiz.answeredCount;
    final correct = quiz.correctCount;
    final title = quiz.title.trim().isEmpty ? '习题' : quiz.title.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      review
                          ? '已答 $answered/${quiz.total} · 答对 $correct'
                          : '已答 $answered/${quiz.total} · 未答 ${quiz.total - answered}',
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _ProgressRing(
                value: quiz.total == 0 ? 0 : answered / quiz.total,
                color: scheme.primary,
              ),
            ],
          ),
        ),
        SizedBox(
          height: 42,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: quiz.questions.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, index) {
              final question = quiz.questions[index];
              final current = index == currentIndex;
              final Color background;
              final Color foreground;
              if (current) {
                background = scheme.primary;
                foreground = scheme.onPrimary;
              } else if (question.answered) {
                background = question.correct
                    ? scheme.tertiaryContainer
                    : scheme.errorContainer;
                foreground = question.correct
                    ? scheme.onTertiaryContainer
                    : scheme.onErrorContainer;
              } else {
                background = scheme.surfaceContainerHigh;
                foreground = scheme.onSurfaceVariant;
              }
              return Semantics(
                button: true,
                label: '第 ${index + 1} 题',
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onSelect(index),
                  child: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(10),
                      border: current
                          ? Border.all(color: scheme.primary, width: 1.5)
                          : null,
                    ),
                    child: Text(
                      '${index + 1}',
                      style: textTheme.labelMedium?.copyWith(
                        color: foreground,
                        fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ],
    );
  }
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: value.clamp(0, 1),
            strokeWidth: 4,
            backgroundColor: scheme.surfaceContainerHighest,
            color: color,
          ),
          Text(
            '${(value * 100).round()}%',
            style: textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// 当前题目：题干 + 参考答案（左栏）/ 我的作答（右栏）。
///
/// 移动端拼成一张卡片；桌面端拆成两栏，左侧题目与解析，右侧作答。
class QuizQuestionCard extends StatelessWidget {
  const QuizQuestionCard({
    super.key,
    required this.controller,
    required this.question,
    required this.desktop,
    required this.uploading,
    required this.draftBytes,
    this.onSubmitChoice,
    this.onDraw,
    this.onSubmitEssay,
    this.onReset,
    this.onOpenAnswerImage,
  });

  final QuizController controller;
  final QuizQuestion question;

  /// 桌面端两栏布局。
  final bool desktop;
  final bool uploading;
  final Uint8List? draftBytes;
  final VoidCallback? onSubmitChoice;
  final VoidCallback? onDraw;
  final VoidCallback? onSubmitEssay;
  final VoidCallback? onReset;
  final VoidCallback? onOpenAnswerImage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final content = _QuestionContent(question: question);
    final answerArea = _buildAnswerArea();

    if (desktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: _PaneCard(
              key: const ValueKey<String>('quiz-desktop-question'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  content,
                  if (controller.revealAnswer) ...[
                    const SizedBox(height: 16),
                    QuizAnswerPanel(question: question),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: _PaneCard(
              key: const ValueKey<String>('quiz-desktop-answer'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '我的作答',
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  answerArea,
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          content,
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          answerArea,
          if (controller.revealAnswer) ...[
            const SizedBox(height: 16),
            QuizAnswerPanel(question: question),
          ],
        ],
      ),
    );
  }

  Widget _buildAnswerArea() {
    if (question.isChoice) {
      return _ChoiceAnswerArea(
        controller: controller,
        question: question,
        submitting: controller.submitting,
        onSubmit: onSubmitChoice,
        onReset: onReset,
      );
    }
    return _EssayAnswerArea(
      controller: controller,
      question: question,
      uploading: uploading,
      draftBytes: draftBytes,
      onDraw: onDraw,
      onSubmit: onSubmitEssay,
      onReset: onReset,
      onOpenAnswerImage: onOpenAnswerImage,
    );
  }
}

class _QuestionContent extends StatelessWidget {
  const _QuestionContent({required this.question});

  final QuizQuestion question;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: _StatusIcon(question: question),
        ),
        const SizedBox(height: 4),
        _QuestionHtml(html: question.content, minHeight: 64),
      ],
    );
  }
}

/// 桌面端两栏里的一栏：独立滚动，避免长题目 / 长解析互相影响。
class _PaneCard extends StatelessWidget {
  const _PaneCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: child,
      ),
    );
  }
}

class _ChoiceAnswerArea extends StatelessWidget {
  const _ChoiceAnswerArea({
    required this.controller,
    required this.question,
    required this.submitting,
    this.onSubmit,
    this.onReset,
  });

  final QuizController controller;
  final QuizQuestion question;
  final bool submitting;
  final VoidCallback? onSubmit;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final selected = controller.selectedChoices(question);
    final answered = question.answered;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          answered ? '你的作答' : '选择答案（可多选）',
          style: textTheme.labelMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final label in question.optionLabels)
              FilterChip(
                label: Text(label),
                selected: selected.contains(label),
                onSelected: answered
                    ? null
                    : (_) => controller.selectChoice(question, label),
                showCheckmark: false,
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (answered) ...[
          Row(
            children: [
              if (question.answerSubmited.isNotEmpty)
                Text(
                  '已提交：${question.answerSubmited}',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              const Spacer(),
              // 完成后的查看模式只读，不再提供重新作答。
              if (controller.mode == QuizMode.practice)
                TextButton.icon(
                  onPressed: onReset,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('重新作答'),
                ),
            ],
          ),
        ] else
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: selected.isEmpty || submitting ? null : onSubmit,
              child: submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('提交答案'),
            ),
          ),
      ],
    );
  }
}

class _EssayAnswerArea extends StatelessWidget {
  const _EssayAnswerArea({
    required this.controller,
    required this.question,
    required this.uploading,
    required this.draftBytes,
    this.onDraw,
    this.onSubmit,
    this.onReset,
    this.onOpenAnswerImage,
  });

  final QuizController controller;
  final QuizQuestion question;
  final bool uploading;
  final Uint8List? draftBytes;
  final VoidCallback? onDraw;
  final VoidCallback? onSubmit;
  final VoidCallback? onReset;
  final VoidCallback? onOpenAnswerImage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final answered = question.answered;
    final submittedUrl = question.answerEx.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          answered ? '我的作答' : '在画板上书写答案',
          style: textTheme.labelMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        if (answered && submittedUrl.isNotEmpty)
          _AnswerImage(url: submittedUrl, height: 200, onTap: onOpenAnswerImage)
        else if (draftBytes != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              draftBytes!,
              height: 200,
              width: double.infinity,
              fit: BoxFit.contain,
            ),
          ),
        const SizedBox(height: 10),
        if (answered) ...[
          if (controller.mode == QuizMode.practice)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onReset,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('重新作答'),
              ),
            ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: uploading ? null : onDraw,
                  icon: const Icon(Icons.draw_outlined, size: 18),
                  label: Text(draftBytes == null ? '在画板作答' : '重新绘制'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '对照参考答案自评：',
            style: textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('做对了')),
              ButtonSegment(value: false, label: Text('做错了')),
            ],
            selected: <bool>{controller.essayCorrectFor(question)},
            onSelectionChanged: (values) =>
                controller.setEssayCorrect(question, values.first),
            showSelectedIcon: false,
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed:
                  draftBytes == null || uploading || controller.submitting
                  ? null
                  : onSubmit,
              child: uploading || controller.submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('提交作答'),
            ),
          ),
        ],
      ],
    );
  }
}

/// 参考答案 / 解析。
class QuizAnswerPanel extends StatelessWidget {
  const QuizAnswerPanel({super.key, required this.question});

  final QuizQuestion question;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final analysis = question.analysis.trim();
    final answer = question.answer.trim();
    final hasAnswer = question.isChoice
        ? question.correctChoices.isNotEmpty
        : answer.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.lightbulb_outline,
                size: 18,
                color: scheme.onTertiaryContainer,
              ),
              const SizedBox(width: 6),
              Text(
                '参考答案',
                style: textTheme.labelLarge?.copyWith(
                  color: scheme.onTertiaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (question.isChoice)
            Text(
              hasAnswer ? '正确选项：${question.correctChoices.join()}' : '暂无参考答案',
              style: textTheme.titleSmall?.copyWith(
                color: scheme.onTertiaryContainer,
                fontWeight: FontWeight.w600,
              ),
            )
          else if (hasAnswer)
            _QuestionHtml(html: question.answer, minHeight: 40)
          else
            Text(
              '暂无参考答案',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          if (analysis.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              '解析',
              style: textTheme.labelLarge?.copyWith(
                color: scheme.onTertiaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            _QuestionHtml(html: question.analysis, minHeight: 40),
          ],
        ],
      ),
    );
  }
}

class _QuestionHtml extends StatelessWidget {
  const _QuestionHtml({required this.html, required this.minHeight});

  final String html;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    if (html.trim().isEmpty) {
      return Text(
        '暂无内容',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }
    return ContentHtmlView(html: html, autoHeight: true, minHeight: minHeight);
  }
}

class _AnswerImage extends StatelessWidget {
  const _AnswerImage({required this.url, required this.height, this.onTap});

  final String url;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final display = imageDisplayUrl(absoluteOssUrl(url));
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: height,
          width: double.infinity,
          color: scheme.surfaceContainerHighest,
          child: CachedNetworkImage(
            imageUrl: display,
            fit: BoxFit.contain,
            placeholder: (_, _) =>
                const Center(child: CircularProgressIndicator()),
            errorWidget: (_, _, _) => const Center(child: Text('作答图片加载失败')),
          ),
        ),
      ),
    );
  }
}

/// 作答状态：放在题目卡片右上角，不再用文字标签占位。
class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.question});

  final QuizQuestion question;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final IconData icon;
    final Color color;
    final String label;
    if (!question.answered) {
      icon = Icons.radio_button_unchecked;
      color = scheme.outline;
      label = '未作答';
    } else if (question.correct) {
      icon = Icons.check_circle;
      color = scheme.tertiary;
      label = '回答正确';
    } else {
      icon = Icons.cancel;
      color = scheme.error;
      label = '回答错误';
    }
    return Tooltip(
      message: label,
      child: Icon(icon, size: 22, color: color),
    );
  }
}
