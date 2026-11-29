import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/responsive/breakpoints.dart';
import '../../data/api/lesson_api.dart';
import '../../data/models/lesson.dart';
import '../../shared/widgets/common.dart';
import 'lesson_course_controller.dart';
import 'lesson_desktop_view.dart';
import 'lesson_widgets.dart';

/// 优客畅学课程列表。
///
/// - 两个 tab：在学课程 / 公开课程，公开课程按页懒加载；
/// - 移动端：课程列表 → 章节目录 → 章节内容（整页跳转）；
/// - 桌面端：与学习页相同的双栏 master-detail（课程 → 章节目录 → 右栏内容）。
class LessonCoursesPage extends StatefulWidget {
  const LessonCoursesPage({
    super.key,
    this.learningLoader = LessonApi.getLearningCourses,
    this.channelLoader = LessonApi.getChannelCourses,
    this.api = const LessonCourseApi(),
    this.previewBuilder,
  });

  /// 可选：替换课程数据源（测试 / 预览用）。
  final Future<List<LessonCourse>> Function() learningLoader;
  final Future<List<LessonCourse>> Function(int page) channelLoader;

  /// 可选：桌面端课程详情接口 / 右侧章节内容（测试用）。
  final LessonCourseApi api;
  final Widget Function(int courseId, String catalogId, String title)?
  previewBuilder;

  @override
  State<LessonCoursesPage> createState() => _LessonCoursesPageState();
}

class _LessonCoursesPageState extends State<LessonCoursesPage>
    with SingleTickerProviderStateMixin {
  static const List<String> _tabs = ['在学课程', '公开课程'];

  late final TabController _tabController;
  int _lastTabIndex = 0;

  bool _loading = true;
  String? _error;
  List<LessonCourse> _courses = <LessonCourse>[];

  List<LessonCourse> _channelCourses = <LessonCourse>[];
  bool _channelLoaded = false;
  bool _channelLoading = false;
  bool _channelLoadingMore = false;
  bool _channelLoadMoreFailed = false;
  bool _channelHasMore = true;
  String? _channelError;
  int _channelPage = 0;
  int _channelRequestId = 0;

  /// 桌面端左右栏占比，拖动分界线后记在这里。
  double _desktopSplit = 0.5;

  /// 桌面端打开章节后收起页面顶栏（由双栏里的二级返回按钮负责返回）。
  bool _immersive = false;
  bool? _lastDesktop;

  int get _tab => _tabController.index;

  bool get _isLearningTab => _tab == 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(_onTabChanged);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final desktop = context.isDesktopLayout;
    if (_lastDesktop != desktop) {
      _lastDesktop = desktop;
      // 跨断点切换时双栏会被重建，恢复顶栏。
      _immersive = false;
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    final index = _tabController.index;
    if (!mounted || index == _lastTabIndex) return;
    _lastTabIndex = index;
    setState(() {});
    // 公开课程切到第一次可见时才加载第一页。
    if (index == 1 && !_channelLoaded) _loadChannel();
  }

  void _onDesktopSourceChanged(LessonCourseTab value) {
    // 桌面左栏 tab 与移动端 tab 共用同一个 controller，保持两套布局同步。
    if (_immersive) setState(() => _immersive = false);
    _tabController.animateTo(value.index);
  }

  /// 双栏里的章节打开/关闭：打开时收起页面顶栏，关闭时恢复。
  void _onDetailChanged(bool open) {
    if (!context.isDesktopLayout || open == _immersive) return;
    setState(() => _immersive = open);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final courses = await widget.learningLoader();
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _error = null;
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

  /// 加载公开课程第一页；[refresh] 为 true 时从第一页重新加载。
  Future<void> _loadChannel({bool refresh = false}) async {
    if (_channelLoading) return;
    if (!refresh && _channelLoaded) return;
    final requestId = ++_channelRequestId;
    setState(() {
      _channelLoaded = true;
      _channelLoading = true;
      _channelLoadingMore = false;
      _channelLoadMoreFailed = false;
      _channelError = null;
      if (refresh) {
        _channelCourses = <LessonCourse>[];
        _channelPage = 0;
        _channelHasMore = true;
      }
    });
    try {
      final items = await widget.channelLoader(_channelPage + 1);
      if (!mounted || requestId != _channelRequestId) return;
      setState(() {
        _channelPage += 1;
        _channelCourses = <LessonCourse>[..._channelCourses, ...items];
        _channelHasMore = items.isNotEmpty;
        _channelLoading = false;
      });
    } catch (e) {
      if (!mounted || requestId != _channelRequestId) return;
      setState(() {
        _channelError = errorText(e);
        _channelLoading = false;
      });
    }
  }

  /// 滚动到底部时追加下一页；空页表示没有更多。
  Future<void> _loadMoreChannel() async {
    if (_channelLoading ||
        _channelLoadingMore ||
        _channelLoadMoreFailed ||
        !_channelHasMore) {
      return;
    }
    final requestId = _channelRequestId;
    setState(() => _channelLoadingMore = true);
    try {
      final items = await widget.channelLoader(_channelPage + 1);
      if (!mounted || requestId != _channelRequestId) return;
      setState(() {
        _channelPage += 1;
        _channelCourses = <LessonCourse>[..._channelCourses, ...items];
        _channelHasMore = items.isNotEmpty;
        _channelLoadingMore = false;
        _channelLoadMoreFailed = false;
      });
    } catch (_) {
      if (!mounted || requestId != _channelRequestId) return;
      // 失败后停止自动补页，底部显示重试入口，避免在底部反复请求。
      setState(() {
        _channelLoadingMore = false;
        _channelLoadMoreFailed = true;
      });
    }
  }

  /// 底部「加载失败，点击重试」。
  void _retryLoadMoreChannel() {
    if (_channelLoading) return;
    setState(() {
      _channelLoadMoreFailed = false;
      _channelHasMore = true;
    });
    _loadMoreChannel();
  }

  Future<void> _openCourse(LessonCourse course, {required bool verify}) async {
    await context.push(
      '/lesson/${course.id}'
      '?title=${Uri.encodeComponent(course.title)}&verify=$verify',
    );
    if (!mounted) return;
    // 订阅状态可能变了：静默刷新在学课程，避免返回列表时闪烁。
    await _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final desktop = context.isDesktopLayout;
    final immersive = desktop && _immersive;
    return Scaffold(
      appBar: immersive
          ? null
          : AppBar(
              leading: BackButton(
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              title: const Text('优客畅学'),
              actions: [
                IconButton(
                  tooltip: '刷新',
                  icon: const Icon(Icons.refresh),
                  onPressed: _isLearningTab
                      ? _load
                      : () => _loadChannel(refresh: true),
                ),
                const SizedBox(width: 4),
              ],
              bottom: desktop
                  ? null
                  : TabBar(
                      controller: _tabController,
                      dividerColor: Colors.transparent,
                      indicatorSize: TabBarIndicatorSize.label,
                      labelStyle: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                      unselectedLabelStyle: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w500),
                      tabs: [for (final label in _tabs) Tab(text: label)],
                    ),
            ),
      body: desktop
          ? SafeArea(
              top: immersive,
              bottom: false,
              child: LessonDesktopView(
                courses: _courses,
                coursesLoading: _loading,
                coursesError: _error,
                onReloadCourses: _load,
                source: _isLearningTab
                    ? LessonCourseTab.learning
                    : LessonCourseTab.channel,
                onSourceChanged: _onDesktopSourceChanged,
                channels: _channelCourses,
                channelsLoading: _channelLoading,
                channelsLoadingMore: _channelLoadingMore,
                channelsLoadMoreFailed: _channelLoadMoreFailed,
                channelsError: _channelError,
                onReloadChannels: () => _loadChannel(refresh: true),
                onLoadMoreChannels: _loadMoreChannel,
                onRetryLoadMoreChannels: _retryLoadMoreChannel,
                onCourseChanged: () => _load(silent: true),
                onDetailChanged: _onDetailChanged,
                initialSplit: _desktopSplit,
                onSplitChanged: (value) => _desktopSplit = value,
                api: widget.api,
                previewBuilder: widget.previewBuilder,
              ),
            )
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: _buildCurrentTab(),
              ),
            ),
    );
  }

  Widget _buildCurrentTab() {
    if (!_isLearningTab) {
      return LessonCourseList(
        courses: _channelCourses,
        showProgress: false,
        emptyText: '暂无公开课程',
        emptyIcon: Icons.public_outlined,
        loading: _channelLoading,
        error: _channelError,
        onRetry: () => _loadChannel(refresh: true),
        onRefresh: () => _loadChannel(refresh: true),
        onLoadMore: _loadMoreChannel,
        loadingMore: _channelLoadingMore,
        loadMoreFailed: _channelLoadMoreFailed,
        onRetryLoadMore: _retryLoadMoreChannel,
        onSelect: (course) => _openCourse(course, verify: false),
      );
    }
    return LessonCourseList(
      courses: _courses,
      loading: _loading,
      error: _error,
      onRetry: _load,
      onRefresh: _load,
      onSelect: (course) => _openCourse(course, verify: true),
    );
  }
}

/// 课程章节目录（移动端 / 深链接；桌面端由 LessonDesktopView 承接）。
///
/// 公开课程未订阅时目录可见但章节锁定，右上角提供订阅入口；已订阅课程
/// 在未绑定老师时提供取消订阅，绑定老师时显示「已绑定课程老师」。
class LessonCatalogPage extends StatefulWidget {
  const LessonCatalogPage({
    super.key,
    required this.courseId,
    required this.title,
    this.initialVerify = true,
    this.api = const LessonCourseApi(),
  });

  final int courseId;
  final String title;

  /// 公开课程从列表进入时传 false：先预览，再按需校验学习权限。
  final bool initialVerify;

  /// 可选：替换课程详情数据源（测试用）。
  final LessonCourseApi api;

  @override
  State<LessonCatalogPage> createState() => _LessonCatalogPageState();
}

class _LessonCatalogPageState extends State<LessonCatalogPage> {
  late final LessonCourseController _controller;

  @override
  void initState() {
    super.initState();
    _controller = LessonCourseController(
      courseId: widget.courseId,
      isVerify: widget.initialVerify,
      api: widget.api,
    );
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await _controller.load();
    if (!mounted) return;
    final error = _controller.error;
    if (error != null && _controller.detail != null) showToast(context, error);
  }

  Future<void> _subscribe() async {
    try {
      await _controller.subscribe();
      if (mounted) showToast(context, '订阅成功');
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  Future<void> _unsubscribe() async {
    final title = _controller.detail?.title ?? widget.title;
    final confirmed = await confirmDialog(
      context,
      title: '取消订阅',
      content: '取消订阅后将无法继续学习《$title》，确定取消订阅吗？',
      confirmText: '取消订阅',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _controller.unsubscribe();
      if (mounted) showToast(context, '已取消订阅');
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  void _openChapter(LessonCatalog node) {
    if (_controller.locked) {
      showToast(context, '订阅课程后才能学习');
      return;
    }
    context.push(
      '/lesson/${widget.courseId}/${node.id}'
      '?title=${Uri.encodeComponent(node.title)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final detail = _controller.detail;
        final title = detail != null && detail.title.trim().isNotEmpty
            ? detail.title
            : (widget.title.isEmpty ? '课程目录' : widget.title);
        final showAction =
            detail != null && (detail.isLearning || detail.isPublic);
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            title: Text(title, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: '刷新',
                onPressed: _controller.loading ? null : _refresh,
                icon: const Icon(Icons.refresh),
              ),
              if (showAction)
                LessonCourseAction(
                  subscribed: detail.isLearning,
                  supervised: detail.isSupervised,
                  busy: _controller.busy,
                  onSubscribe: _subscribe,
                  onUnsubscribe: _unsubscribe,
                ),
              const SizedBox(width: 4),
            ],
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: _buildBody(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody() {
    final detail = _controller.detail;
    if (detail == null) {
      if (_controller.loading) return const LoadingView(text: '正在加载课程…');
      if (_controller.error != null) {
        return ErrorView(
          message: _controller.error!,
          onRetry: _controller.load,
        );
      }
      return const SizedBox.shrink();
    }
    final catalogs = _controller.catalogs;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        LessonCourseHeader(detail: detail),
        Divider(
          height: 1,
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
        if (_controller.locked) const LessonLockedNotice(),
        Expanded(
          child: catalogs.isEmpty
              ? const EmptyView(icon: Icons.list_alt, text: '该课程暂无章节')
              : LessonCatalogList(
                  catalogs: catalogs,
                  locked: _controller.locked,
                  onSelect: _openChapter,
                ),
        ),
      ],
    );
  }
}
