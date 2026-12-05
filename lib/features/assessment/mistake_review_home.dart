import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/storage/session_manager.dart';
import '../../core/theme/app_theme.dart';
import '../../data/api/mistake_v2_api.dart';
import '../../data/models/mistake_review.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/markup_text.dart';
import 'mistake_review_practice.dart';

/// 打开练习页；默认用 Navigator 推入 [MistakeReviewPracticePage]。
typedef ReviewPracticeOpener =
    Future<void> Function(
      BuildContext context,
      ReviewMode mode,
      ReviewSession session,
    );

/// 新版错题本 · 复习主页。
///
/// 版式对齐官方新版首页：
/// 问候 + 近七天摘要、推荐练习大卡 + 近七天数据表现、下方三种复习模式。
/// 视觉使用 M3 Expressive：28dp 大圆角、低饱和色调容器、粗标题与 pill 按钮，
/// 不投影；桌面端两栏、移动端单列。
class MistakeReviewHomeView extends StatefulWidget {
  const MistakeReviewHomeView({
    super.key,
    this.studentName,
    this.homeLoader,
    this.sessionStarter,
    this.practiceOpener,
    this.onPracticeFinished,
  });

  /// 覆盖问候语里的姓名（默认取当前登录账号）。
  final String? studentName;

  /// 测试或多场景复用时可替换数据源。
  final Future<ReviewHome> Function()? homeLoader;
  final Future<ReviewSession> Function(int mode)? sessionStarter;
  final ReviewPracticeOpener? practiceOpener;

  /// 从练习页返回后回调（默认刷新首页）。
  final VoidCallback? onPracticeFinished;

  @override
  State<MistakeReviewHomeView> createState() => MistakeReviewHomeViewState();
}

class MistakeReviewHomeViewState extends State<MistakeReviewHomeView> {
  ReviewHome? _home;
  bool _loading = true;
  String? _error;
  int? _startingMode;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// 供外部（AppBar 刷新按钮等）重新拉取复习概览。
  Future<void> refresh() => _load();

  Future<void> _load() async {
    if (_home == null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final loader = widget.homeLoader ?? MistakeV2Api.getReviewHome;
      final home = await loader();
      if (!mounted) return;
      setState(() {
        _home = home;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (_home != null) {
        showToast(context, '刷新失败：${errorText(e)}');
        return;
      }
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _start(ReviewMode mode) async {
    if (_startingMode != null) return;
    if (!mode.canStart) {
      showToast(context, mode.mode == 4 ? '暂无可抽查的题目' : '暂无可练习的题目');
      return;
    }
    setState(() => _startingMode = mode.mode);
    try {
      final starter = widget.sessionStarter ?? MistakeV2Api.startReviewSession;
      final session = await starter(mode.mode);
      if (!mounted) return;
      if (session.sessionId == 0 || !session.hasQuestion) {
        showToast(context, '暂无可练习题目');
        return;
      }
      final opener = widget.practiceOpener ?? _defaultOpenPractice;
      await opener(context, mode, session);
      if (!mounted) return;
      widget.onPracticeFinished?.call();
      await _load();
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _startingMode = null);
    }
  }

  Future<void> _defaultOpenPractice(
    BuildContext context,
    ReviewMode mode,
    ReviewSession session,
  ) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MistakeReviewPracticePage(
          sessionId: session.sessionId,
          mode: mode.mode,
          modeName: mode.name.isEmpty
              ? _fallbackModeName(mode.mode)
              : mode.name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final home = _home;
    if (_loading && home == null) {
      return const LoadingView(text: '正在加载复习概览…');
    }
    if (home == null) {
      return ErrorView(message: _error ?? '复习概览加载失败', onRetry: _load);
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return _buildContent(context, home, width);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, ReviewHome home, double width) {
    final wide = width >= 840;
    final gaps = <Widget>[];
    if (wide) {
      gaps.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 7,
                child: _RecommendCard(
                  mode: home.recommend,
                  total: home.recommendCount,
                  compact: false,
                  busy: _startingMode == 1,
                  onStart: () => _start(home.recommend),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 5,
                child: _PerformanceCard(performance: home.performance),
              ),
            ],
          ),
        ),
      );
    } else {
      gaps.add(
        _RecommendCard(
          mode: home.recommend,
          total: home.recommendCount,
          compact: true,
          busy: _startingMode == 1,
          onStart: () => _start(home.recommend),
        ),
      );
      gaps.add(const SizedBox(height: 16));
      gaps.add(_PerformanceCard(performance: home.performance));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GreetingHeader(
          name: widget.studentName ?? SessionManager.instance.displayName,
          summaryText: home.performance.summaryText,
        ),
        const SizedBox(height: 24),
        ...gaps,
        const SizedBox(height: 20),
        _PoolGrid(
          modes: home.poolModes,
          width: width,
          startingMode: _startingMode,
          onStart: _start,
        ),
      ],
    );
  }
}

String _fallbackModeName(int mode) {
  switch (mode) {
    case 1:
      return '推荐练习';
    case 2:
      return '待加强';
    case 3:
      return '巩固中';
    case 4:
      return '已掌握';
    default:
      return '错题复习';
  }
}

/// 问候语随时段变化，姓名来自当前登录账号。
String reviewGreeting([DateTime? now]) {
  final hour = (now ?? DateTime.now()).hour;
  if (hour < 5) return '夜深了';
  if (hour < 11) return '早上好';
  if (hour < 13) return '中午好';
  if (hour < 18) return '下午好';
  return '晚上好';
}

class _GreetingHeader extends StatelessWidget {
  const _GreetingHeader({required this.name, required this.summaryText});

  final String name;
  final String summaryText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final displayName = name.trim().isEmpty ? '同学' : name.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${reviewGreeting()}，$displayName同学！',
          style: textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: scheme.onSurface,
          ),
        ),
        if (summaryText.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          MarkupText(
            summaryText,
            style: textTheme.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }
}

/// 复习模式配色：固定语义色，按主题表面做低饱和混合，
/// 保证在任意主题种子色下都是 MD3 风格的色调容器。
class ReviewModePalette {
  const ReviewModePalette._(this.accent, this.icon, this.watermark);

  final Color accent;
  final IconData icon;
  final IconData watermark;

  static const strengthen = ReviewModePalette._(
    Color(0xFFC62828),
    Icons.local_fire_department_rounded,
    Icons.menu_book_rounded,
  );
  static const consolidating = ReviewModePalette._(
    Color(0xFFB25E00),
    Icons.autorenew_rounded,
    Icons.fact_check_rounded,
  );
  static const mastered = ReviewModePalette._(
    Color(0xFF1B7A4B),
    Icons.verified_rounded,
    Icons.task_alt_rounded,
  );

  Color container(ColorScheme scheme) => Color.alphaBlend(
    accent.withValues(alpha: 0.10),
    scheme.surfaceContainerLow,
  );

  Color iconContainer(ColorScheme scheme) => Color.alphaBlend(
    accent.withValues(alpha: 0.18),
    scheme.surfaceContainerLow,
  );

  /// 固定的语义色在深色表面上对比度不足，用于图标 / 文字前先提亮。
  Color foreground(ColorScheme scheme) => AppTheme.semantic(accent, scheme);

  static ReviewModePalette of(int mode) {
    switch (mode) {
      case 2:
        return strengthen;
      case 3:
        return consolidating;
      case 4:
        return mastered;
      default:
        return strengthen;
    }
  }
}

class _RecommendCard extends StatelessWidget {
  const _RecommendCard({
    required this.mode,
    required this.total,
    required this.compact,
    required this.busy,
    required this.onStart,
  });

  final ReviewMode mode;
  final int total;
  final bool compact;
  final bool busy;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final base = Color.alphaBlend(
      scheme.primaryContainer.withValues(alpha: 0.55),
      scheme.surface,
    );
    final soft = Color.alphaBlend(
      scheme.primaryContainer.withValues(alpha: 0.30),
      scheme.surface,
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.thumb_up_alt_rounded,
                color: scheme.onPrimary,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                mode.name.isEmpty ? '推荐练习' : mode.name,
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        MarkupText(
          mode.description,
          style: textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.45,
          ),
          maxLines: compact ? 2 : 3,
          overflow: TextOverflow.ellipsis,
        ),
        if (compact) const SizedBox(height: 18) else const Spacer(),
        const SizedBox(height: 8),
        Row(
          children: [
            FilledButton.icon(
              onPressed: mode.canStart && !busy ? onStart : null,
              icon: busy
                  ? SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.onPrimary,
                      ),
                    )
                  : const Icon(Icons.play_arrow_rounded, size: 20),
              label: const Text('去练习'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(112, 44),
                padding: const EdgeInsets.symmetric(horizontal: 22),
              ),
            ),
            const SizedBox(width: 14),
            Text(
              total > 0 ? '共 $total 道' : '今天没有待练题',
              style: textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, soft],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -40,
            top: -48,
            child: _DecorativeCircle(
              size: 210,
              color: scheme.primary.withValues(alpha: 0.055),
            ),
          ),
          Positioned(
            right: 48,
            bottom: -70,
            child: _DecorativeCircle(
              size: 170,
              color: scheme.primary.withValues(alpha: 0.04),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 22 : 26,
              compact ? 22 : 26,
              compact ? 22 : 26,
              compact ? 22 : 26,
            ),
            child: compact
                ? content
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: content),
                      const SizedBox(width: 20),
                      const _RecommendArt(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _DecorativeCircle extends StatelessWidget {
  const _DecorativeCircle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// 推荐练习的装饰插画：用纯色块与图标拼一张“复习清单”，
/// 不依赖位图资源，跟随主题色。
class _RecommendArt extends StatelessWidget {
  const _RecommendArt();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 176,
      height: 168,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 18,
            child: Transform.rotate(
              angle: -0.08,
              child: Container(
                width: 116,
                height: 132,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(20),
                ),
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Bar(
                      width: 52,
                      color: scheme.primary.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 10),
                    _Bar(
                      width: 68,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.18),
                    ),
                    const SizedBox(height: 8),
                    _Bar(
                      width: 60,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.14),
                    ),
                    const SizedBox(height: 8),
                    _Bar(
                      width: 72,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 6,
            top: 0,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.auto_awesome_rounded,
                color: scheme.onPrimary,
                size: 22,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.width, required this.color});

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: 6,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(3),
    ),
  );
}

class _PerformanceCard extends StatelessWidget {
  const _PerformanceCard({required this.performance});

  final ReviewPerformance performance;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(28),
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.insights_rounded,
                  color: scheme.onSecondaryContainer,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '近七天数据表现',
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: '最近添加错题 '),
                          TextSpan(
                            text: '${performance.newMistakeCount}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const TextSpan(text: ' 道'),
                        ],
                      ),
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: '练习题数',
                  value: performance.practiceQuestionCount,
                  unit: '题',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  label: '练习天数',
                  value: performance.practiceDayCount,
                  unit: '天',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: '进入巩固',
                  value: performance.consolidatingItemCount,
                  unit: '题',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  label: '进入掌握',
                  value: performance.masteredItemCount,
                  unit: '题',
                ),
              ),
            ],
          ),
          if (performance.continuousReviewDays > 0) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(
                  Icons.local_fire_department_rounded,
                  size: 16,
                  color: scheme.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  '连续复习 ${performance.continuousReviewDays} 天',
                  style: textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final int value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 92),
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$value',
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                unit,
                style: textTheme.labelMedium?.copyWith(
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

class _PoolGrid extends StatelessWidget {
  const _PoolGrid({
    required this.modes,
    required this.width,
    required this.startingMode,
    required this.onStart,
  });

  final List<ReviewMode> modes;
  final double width;
  final int? startingMode;
  final ValueChanged<ReviewMode> onStart;

  @override
  Widget build(BuildContext context) {
    final columns = width >= 880
        ? 3
        : width >= 560
        ? 2
        : 1;
    final gap = 16.0;
    final itemWidth = columns == 1
        ? width
        : (width - gap * (columns - 1)) / columns;

    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final mode in modes)
          SizedBox(
            width: itemWidth,
            child: _PoolCard(
              mode: mode,
              busy: startingMode == mode.mode,
              onStart: () => onStart(mode),
            ),
          ),
      ],
    );
  }
}

class _PoolCard extends StatelessWidget {
  const _PoolCard({
    required this.mode,
    required this.busy,
    required this.onStart,
  });

  final ReviewMode mode;
  final bool busy;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final palette = ReviewModePalette.of(mode.mode);
    final actionLabel = mode.mode == 4 ? '去抽查' : '去练习';

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.container(scheme),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -8,
            bottom: 4,
            child: Icon(
              palette.watermark,
              size: 96,
              color: palette.accent.withValues(alpha: 0.09),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 204),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: palette.iconContainer(scheme),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          palette.icon,
                          size: 22,
                          color: palette.foreground(scheme),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          mode.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 1,
                        height: 15,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${mode.count} 道',
                        style: textTheme.labelLarge?.copyWith(
                          color: palette.foreground(scheme),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  MarkupText(
                    mode.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: mode.canStart && !busy ? onStart : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.accent,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: scheme.onSurface.withValues(
                        alpha: 0.1,
                      ),
                      disabledForegroundColor: scheme.onSurface.withValues(
                        alpha: 0.38,
                      ),
                      minimumSize: const Size(104, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                    ),
                    child: busy
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(actionLabel),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
