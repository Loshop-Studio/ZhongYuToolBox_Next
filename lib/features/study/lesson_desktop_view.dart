import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/web/webview_prefs.dart';
import '../../data/models/lesson.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/master_detail_stage.dart';
import '../../shared/widgets/web_view_browser_button.dart';
import 'lesson_course_controller.dart';
import 'lesson_web_page.dart';
import 'lesson_widgets.dart';

/// 桌面端优客畅学：课程 → 章节目录 → 章节内容，
/// 与学习页共用 [MasterDetailStage]（左右滑移、拖动分栏、右栏预览）。
///
/// 状态机：
/// - 未选课程：左栏课程列表 + 右栏占位；
/// - 已选课程：右栏显示章节目录（公开课程未订阅时章节锁定）；
/// - 已选章节：章节目录滑到左栏（带返回），右栏加载章节内容。
class LessonDesktopView extends StatefulWidget {
  const LessonDesktopView({
    super.key,
    required this.courses,
    required this.coursesLoading,
    required this.coursesError,
    required this.onReloadCourses,
    required this.source,
    required this.onSourceChanged,
    required this.channels,
    required this.channelsLoading,
    required this.channelsLoadingMore,
    required this.channelsLoadMoreFailed,
    required this.channelsError,
    required this.onReloadChannels,
    required this.onLoadMoreChannels,
    required this.onRetryLoadMoreChannels,
    this.onCourseChanged,
    this.onDetailChanged,
    this.initialSplit = 0.5,
    this.onSplitChanged,
    this.api = const LessonCourseApi(),
    this.previewBuilder,
  });

  final List<LessonCourse> courses;
  final bool coursesLoading;
  final String? coursesError;
  final Future<void> Function() onReloadCourses;

  /// 左栏当前选择的课程来源（在学 / 公开）。
  final LessonCourseTab source;
  final ValueChanged<LessonCourseTab> onSourceChanged;

  final List<LessonCourse> channels;
  final bool channelsLoading;
  final bool channelsLoadingMore;
  final bool channelsLoadMoreFailed;
  final String? channelsError;
  final Future<void> Function() onReloadChannels;
  final VoidCallback onLoadMoreChannels;
  final VoidCallback onRetryLoadMoreChannels;

  /// 订阅 / 取消订阅后通知外层刷新在学课程。
  final VoidCallback? onCourseChanged;

  /// 打开/收起章节时通知外层：true 表示二级返回按钮已出现，
  /// 外层可以收起自己的顶栏，把高度让给双栏。
  final ValueChanged<bool>? onDetailChanged;

  final double initialSplit;
  final ValueChanged<double>? onSplitChanged;

  /// 可选：替换课程详情数据源（测试 / 复用）。
  final LessonCourseApi api;

  /// 可选：替换右侧章节内容实现（默认内嵌官方 webview）。
  final Widget Function(int courseId, String catalogId, String title)?
  previewBuilder;

  @override
  State<LessonDesktopView> createState() => _LessonDesktopViewState();
}

class _LessonDesktopViewState extends State<LessonDesktopView>
    with SingleTickerProviderStateMixin {
  late final TabController _sourceTabController;
  late int _lastReportedSourceIndex;

  LessonCourse? _course;
  LessonCourseController? _courseController;
  LessonCatalog? _chapter;
  int _previewReloadKey = 0;

  bool get _isLearningSource => widget.source == LessonCourseTab.learning;

  @override
  void initState() {
    super.initState();
    _lastReportedSourceIndex = widget.source.index;
    _sourceTabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.source.index,
    );
    _sourceTabController.addListener(_onSourceTabChanged);
  }

  @override
  void didUpdateWidget(covariant LessonDesktopView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _lastReportedSourceIndex = widget.source.index;
      if (_sourceTabController.index != widget.source.index) {
        _sourceTabController.animateTo(widget.source.index);
      }
      // 切换来源后清掉另一类课程的选择，避免右栏残留。
      _resetCourse();
    }
  }

  @override
  void dispose() {
    _sourceTabController.removeListener(_onSourceTabChanged);
    _sourceTabController.dispose();
    _courseController?.dispose();
    super.dispose();
  }

  void _onSourceTabChanged() {
    final index = _sourceTabController.index;
    if (index == _lastReportedSourceIndex) return;
    _lastReportedSourceIndex = index;
    widget.onSourceChanged(
      index == 0 ? LessonCourseTab.learning : LessonCourseTab.channel,
    );
  }

  /// 清空选中课程（不触发 setState，供 didUpdateWidget 使用）。
  void _resetCourse() {
    final controller = _courseController;
    _courseController = null;
    _course = null;
    _chapter = null;
    _previewReloadKey = 0;
    controller?.dispose();
  }

  void _selectCourse(LessonCourse course) {
    if (_course?.id == course.id) return;
    final controller = LessonCourseController(
      courseId: course.id,
      // 在学列表里的课程直接校验学习权限；公开课程先预览，已订阅时
      // controller 会自动补一次 isVerify=true。
      isVerify: _isLearningSource,
      api: widget.api,
    );
    controller.load();
    final previous = _courseController;
    setState(() {
      _course = course;
      _courseController = controller;
      _chapter = null;
      _previewReloadKey = 0;
    });
    previous?.dispose();
    widget.onDetailChanged?.call(false);
  }

  void _openChapter(LessonCatalog node) {
    final controller = _courseController;
    if (controller?.locked == true) {
      showToast(context, '订阅课程后才能学习');
      return;
    }
    if (_chapter?.id == node.id) return;
    setState(() {
      _chapter = node;
      _previewReloadKey = 0;
    });
    widget.onDetailChanged?.call(true);
  }

  void _closeChapter() {
    if (_chapter == null) return;
    setState(() => _chapter = null);
    widget.onDetailChanged?.call(false);
  }

  Future<void> _refreshCourse() async {
    final controller = _courseController;
    if (controller == null) return;
    await controller.load();
    if (!mounted) return;
    final error = controller.error;
    if (error != null && controller.detail != null) showToast(context, error);
  }

  Future<void> _subscribe() async {
    final controller = _courseController;
    if (controller == null) return;
    try {
      await controller.subscribe();
      if (!mounted) return;
      showToast(context, '订阅成功');
      widget.onCourseChanged?.call();
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  Future<void> _unsubscribe() async {
    final controller = _courseController;
    if (controller == null) return;
    final title = controller.detail?.title ?? _course?.title ?? '';
    final confirmed = await confirmDialog(
      context,
      title: '取消订阅',
      content: '取消订阅后将无法继续学习《$title》，确定取消订阅吗？',
      confirmText: '取消订阅',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await controller.unsubscribe();
      if (!mounted) return;
      // 取消订阅后章节不可进入，收起已打开的预览。
      setState(() => _chapter = null);
      widget.onDetailChanged?.call(false);
      showToast(context, '已取消订阅');
      widget.onCourseChanged?.call();
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return MasterDetailStage(
      initialSplit: widget.initialSplit,
      onSplitChanged: widget.onSplitChanged,
      sourcePane: _buildCoursePane(context),
      listPane: _buildCatalogPane(context),
      detailPane: _chapter == null ? null : _buildPreviewPane(context),
    );
  }

  Widget _buildCoursePane(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isLearning = _isLearningSource;
    final countText = isLearning
        ? '共 ${widget.courses.length} 门'
        : (widget.channels.isEmpty ? ' ' : '已加载 ${widget.channels.length} 门');
    return Column(
      children: [
        SizedBox(
          height: 56,
          child: Row(
            children: [
              Expanded(
                child: TabBar(
                  controller: _sourceTabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  dividerColor: Colors.transparent,
                  indicatorColor: scheme.primary,
                  indicatorWeight: 2.5,
                  indicatorSize: TabBarIndicatorSize.label,
                  labelColor: scheme.primary,
                  unselectedLabelColor: scheme.onSurfaceVariant,
                  labelStyle: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  unselectedLabelStyle: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: const [
                    Tab(text: '在学课程'),
                    Tab(text: '公开课程'),
                  ],
                ),
              ),
              Text(
                countText,
                style: textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
        Expanded(
          child: isLearning
              ? LessonCourseList(
                  courses: widget.courses,
                  selectedCourseId: _course?.id,
                  loading: widget.coursesLoading,
                  error: widget.coursesError,
                  onRetry: widget.onReloadCourses,
                  onRefresh: widget.onReloadCourses,
                  onSelect: _selectCourse,
                )
              : LessonCourseList(
                  courses: widget.channels,
                  showProgress: false,
                  emptyText: '暂无公开课程',
                  emptyIcon: Icons.public_outlined,
                  selectedCourseId: _course?.id,
                  loading: widget.channelsLoading,
                  error: widget.channelsError,
                  onRetry: widget.onReloadChannels,
                  onRefresh: widget.onReloadChannels,
                  onLoadMore: widget.onLoadMoreChannels,
                  loadingMore: widget.channelsLoadingMore,
                  loadMoreFailed: widget.channelsLoadMoreFailed,
                  onRetryLoadMore: widget.onRetryLoadMoreChannels,
                  onSelect: _selectCourse,
                ),
        ),
      ],
    );
  }

  Widget _buildCatalogPane(BuildContext context) {
    final course = _course;
    final controller = _courseController;
    if (course == null || controller == null) return const _LessonPlaceholder();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final hasChapter = _chapter != null;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final detail = controller.detail;
        final leafCount = lessonLeafCount(controller.catalogs);
        final showAction =
            detail != null && (detail.isLearning || detail.isPublic);
        final title = detail != null && detail.title.trim().isNotEmpty
            ? detail.title
            : (course.title.isEmpty ? '章节目录' : course.title);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 10, 4),
              child: Row(
                children: [
                  if (hasChapter) ...[
                    IconButton.filledTonal(
                      tooltip: '返回章节目录',
                      onPressed: _closeChapter,
                      icon: const Icon(Icons.arrow_back),
                    ),
                    const SizedBox(width: 4),
                  ] else
                    const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          // 固定保留一行高度，章节数异步返回时不跳动。
                          leafCount > 0 ? '共 $leafCount 节' : ' ',
                          style: textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: '刷新章节',
                    visualDensity: VisualDensity.compact,
                    onPressed: _refreshCourse,
                    icon: const Icon(Icons.refresh),
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surfaceContainerHigh,
                    ),
                  ),
                  if (showAction)
                    LessonCourseAction(
                      subscribed: detail.isLearning,
                      supervised: detail.isSupervised,
                      busy: controller.busy,
                      onSubscribe: _subscribe,
                      onUnsubscribe: _unsubscribe,
                    ),
                ],
              ),
            ),
            Expanded(child: _buildCatalogBody(controller)),
          ],
        );
      },
    );
  }

  Widget _buildCatalogBody(LessonCourseController controller) {
    final detail = controller.detail;
    if (detail == null) {
      if (controller.loading) return const LoadingView(text: '正在加载课程…');
      if (controller.error != null) {
        return ErrorView(message: controller.error!, onRetry: controller.load);
      }
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final catalogs = controller.catalogs;
    return Column(
      children: [
        LessonCourseHeader(
          detail: detail,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        ),
        Divider(
          height: 1,
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
        if (controller.locked)
          const LessonLockedNotice(padding: EdgeInsets.fromLTRB(12, 10, 12, 4)),
        Expanded(
          child: catalogs.isEmpty
              ? const EmptyView(icon: Icons.list_alt, text: '该课程暂无章节')
              : LessonCatalogList(
                  catalogs: catalogs,
                  selectedId: _chapter?.id,
                  locked: controller.locked,
                  onSelect: _openChapter,
                ),
        ),
      ],
    );
  }

  Widget _buildPreviewPane(BuildContext context) {
    final chapter = _chapter;
    final course = _course;
    if (chapter == null || course == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
          child: Row(
            children: [
              Icon(
                Icons.play_circle_outline,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  chapter.title.isEmpty ? '章节内容' : chapter.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: '刷新',
                onPressed: () => setState(() => _previewReloadKey++),
                icon: const Icon(Icons.refresh),
              ),
              WebViewBrowserButton(
                target: WebViewBrowserTarget.lesson,
                onPressed: () => openLessonInBrowser(
                  context,
                  courseId: course.id,
                  catalogId: chapter.id,
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
        Divider(
          height: 1,
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
        Expanded(
          child:
              widget.previewBuilder?.call(
                course.id,
                chapter.id,
                chapter.title,
              ) ??
              LessonWebPage(
                key: ValueKey<String>(
                  '${course.id}-${chapter.id}-$_previewReloadKey',
                ),
                courseId: course.id,
                catalogId: chapter.id,
                title: chapter.title,
                embedded: true,
              ),
        ),
      ],
    );
  }
}

/// 右栏还没有选中课程时的占位。
class _LessonPlaceholder extends StatelessWidget {
  const _LessonPlaceholder();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.72),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.play_circle_outline,
                size: 44,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '从左侧选择一个课程',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '章节目录会显示在这里，选中章节即可在右侧学习',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
