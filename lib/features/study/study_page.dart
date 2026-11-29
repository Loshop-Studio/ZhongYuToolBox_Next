import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/responsive/breakpoints.dart';
import '../../data/api/column_api.dart';
import '../../data/models/column.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/md3_expressive_icon_button.dart';
import '../../shared/widgets/md3_search_field.dart';
import '../../shared/widgets/plugin_actions.dart';
import 'favorites_editor.dart';
import 'study_article_source.dart';
import 'study_desktop_view.dart';
import 'study_source_list.dart';

/// 学习 tab：在线专栏 / 我的收藏（顶部按钮进入优客畅学）。
///
/// - 移动端两个 tab；
/// - 桌面端双栏 master-detail：左栏用 tab 切换「在线专栏 / 我的收藏」，
///   选中后右栏出文章列表，选中文章后整组左移、右栏预览文章。
/// - 两个端的搜索框都默认隐藏，点右上角搜索按钮才展开。
class StudyPage extends StatefulWidget {
  const StudyPage({super.key, this.topicsLoader, this.favoritesLoader});

  /// 可选：替换专栏 / 收藏夹数据源（测试、预览用）。
  final Future<List<TopicSpecial>> Function()? topicsLoader;
  final Future<List<ColumnCatalog>> Function()? favoritesLoader;

  @override
  State<StudyPage> createState() => _StudyPageState();
}

class _StudyPageState extends State<StudyPage>
    with SingleTickerProviderStateMixin {
  static const List<String> _tabs = ['在线专栏', '我的收藏'];

  late final TabController _tabController;
  final TextEditingController _topicKeywordController = TextEditingController();

  bool _loading = true;
  String? _error;
  List<TopicSpecial> _topics = <TopicSpecial>[];

  bool _favoritesLoading = false;
  String? _favoritesError;
  List<ColumnCatalog> _favorites = <ColumnCatalog>[];

  bool _showTopicSearch = false;
  String _topicKeyword = '';
  int _lastTabIndex = 0;

  /// 桌面端左右栏占比，拖动分界线后记在这里，切走再回来时保持。
  double _desktopSplit = 0.5;

  int get _tab => _tabController.index;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(_onTabChanged);
    _load();
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _topicKeywordController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final topics = await (widget.topicsLoader ?? ColumnApi.getTopicSpecial)();
      if (!mounted) return;
      setState(() {
        _topics = topics;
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

  Future<void> _loadFavorites({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _favoritesLoading = true;
        _favoritesError = null;
      });
    }
    try {
      final favorites =
          await (widget.favoritesLoader ?? ColumnApi.getSpecialCatalog)();
      if (!mounted) return;
      setState(() {
        _favorites = favorites;
        _favoritesLoading = false;
        _favoritesError = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (silent) {
        showToast(context, errorText(e));
        return;
      }
      setState(() {
        _favoritesError = errorText(e);
        _favoritesLoading = false;
      });
    }
  }

  /// 打开「编辑收藏夹」：新建 / 重命名 / 删除都在弹层里完成，
  /// 关闭后静默刷新列表（不闪加载态）。
  Future<void> _openFavoritesEditor() async {
    await showFavoritesEditor(context, favorites: _favorites);
    if (!mounted) return;
    await _loadFavorites(silent: true);
  }

  void _onTabChanged() {
    final index = _tabController.index;
    if (!mounted || index == _lastTabIndex) return;
    _lastTabIndex = index;
    // 切换到其他 tab 时收起并清空专栏搜索。
    final leavingSearch = index != 0 && _showTopicSearch;
    setState(() {
      if (leavingSearch) {
        _showTopicSearch = false;
        _topicKeyword = '';
        _topicKeywordController.clear();
        FocusManager.instance.primaryFocus?.unfocus();
      }
    });
    if (index == 1 && _favorites.isEmpty && !_favoritesLoading) {
      _loadFavorites();
    }
  }

  void _onDesktopSourceChanged(StudySourceKind value) {
    // 桌面左栏 tab 与移动端 tab 共用同一个 controller，保持两套布局同步。
    _tabController.animateTo(value.index);
  }

  void _toggleTopicSearch() {
    setState(() {
      _showTopicSearch = !_showTopicSearch;
      if (!_showTopicSearch) {
        _topicKeyword = '';
        _topicKeywordController.clear();
        FocusManager.instance.primaryFocus?.unfocus();
      }
    });
  }

  void _clearTopicKeyword() {
    _topicKeywordController.clear();
    setState(() => _topicKeyword = '');
  }

  /// 右上角「教师分享」入口。
  ///
  /// M3E 的表达方式：tonal 容器的图标按钮，桌面端带文字变成胶囊按钮，
  /// 窄屏只留图标 + tooltip。内容页见 [TeacherSharePage]。
  Widget _teacherShareAction() {
    return Md3ExpressiveIconButton(
      icon: Icons.cast_for_education,
      tooltip: '教师分享',
      label: '教师分享',
      showLabel: context.isDesktopLayout,
      onPressed: () => context.push('/teacher-share'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return context.isDesktopLayout
        ? _buildDesktop(context)
        : _buildMobile(context);
  }

  Widget _buildMobile(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('学习'),
        actions: [
          if (_tab == 0)
            IconButton(
              tooltip: _showTopicSearch ? '收起搜索' : '搜索专栏',
              icon: Icon(_showTopicSearch ? Icons.search_off : Icons.search),
              onPressed: _toggleTopicSearch,
            ),
          if (_tab == 1) ...[
            IconButton(
              tooltip: '编辑收藏夹',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _favoritesLoading ? null : _openFavoritesEditor,
            ),
            IconButton(
              tooltip: '刷新',
              icon: const Icon(Icons.refresh),
              onPressed: _loadFavorites,
            ),
          ],
          _teacherShareAction(),
          const SizedBox(width: 4),
          MergedPluginActionButton(
            posId: PluginPositions.studyHome,
            pageContext: {
              'posId': PluginPositions.studyHome,
              'tabIndex': _tab,
              'tabName': _tabs[_tab],
            },
            nativeLabel: '优客畅学',
            nativeIcon: Icons.school_outlined,
            expressive: true,
            showLabel: context.isDesktopLayout,
            onNative: () => context.push('/lesson'),
          ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabController,
          dividerColor: Colors.transparent,
          indicatorSize: TabBarIndicatorSize.label,
          labelStyle: textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w500,
          ),
          tabs: [for (final label in _tabs) Tab(text: label)],
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              if (_tab == 0)
                Md3SearchReveal(
                  visible: _showTopicSearch,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Md3SearchField(
                    controller: _topicKeywordController,
                    hintText: '搜索专栏名称',
                    autoFocus: true,
                    onChanged: (value) => setState(() => _topicKeyword = value),
                    onSubmitted: (value) =>
                        setState(() => _topicKeyword = value),
                    onClear: _clearTopicKeyword,
                  ),
                ),
              Expanded(child: _buildCurrentTab(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktop(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('学习'),
        actions: [
          _teacherShareAction(),
          const SizedBox(width: 4),
          MergedPluginActionButton(
            posId: PluginPositions.studyHome,
            pageContext: {
              'posId': PluginPositions.studyHome,
              'tabIndex': _tab,
              'tabName': _tabs[_tab],
            },
            nativeLabel: '优客畅学',
            nativeIcon: Icons.school_outlined,
            expressive: true,
            showLabel: context.isDesktopLayout,
            onNative: () => context.push('/lesson'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: StudyDesktopView(
        source: _tab == 0 ? StudySourceKind.column : StudySourceKind.favorite,
        onSourceChanged: _onDesktopSourceChanged,
        initialSplit: _desktopSplit,
        onSplitChanged: (value) => _desktopSplit = value,
        topics: _topics,
        favorites: _favorites,
        topicsLoading: _loading,
        topicsError: _error,
        favoritesLoading: _favoritesLoading,
        favoritesError: _favoritesError,
        onReloadTopics: _load,
        onReloadFavorites: _loadFavorites,
        onEditFavorites: _openFavoritesEditor,
      ),
    );
  }

  Widget _buildCurrentTab(BuildContext context) {
    switch (_tab) {
      case 1:
        return StudyFavoritesList(
          favorites: _favorites,
          loading: _favoritesLoading,
          error: _favoritesError,
          onRetry: _loadFavorites,
          onRefresh: _loadFavorites,
          onSelect: (catalog) => context.push(
            '/favorites/${catalog.id}?name=${Uri.encodeComponent(catalog.name)}',
          ),
        );
      default:
        return StudyTopicsList(
          topics: _topics,
          keyword: _topicKeyword,
          loading: _loading,
          error: _error,
          onRetry: _load,
          onRefresh: _load,
          onSelect: (column) => context.push(
            '/column/${column.id}?name=${Uri.encodeComponent(column.name)}',
          ),
        );
    }
  }
}
