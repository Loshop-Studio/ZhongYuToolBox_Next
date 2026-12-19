import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/api_exception.dart';
import '../../core/plugins/plugin_manager.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/util/feature_access.dart';
import '../../data/api/oss_api.dart';
import '../../data/api/quora_api.dart';
import '../../data/models/quora.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/fab_menu.dart';
import '../../shared/widgets/plugin_actions.dart';
import '../../shared/widgets/tb_progress.dart';
import 'qa_catalog_editor.dart';
import 'qa_catalog_picker.dart';
import 'qa_catalog_tabs.dart';
import 'qa_detail_page.dart';
import 'qa_filter_panels.dart';
import 'qa_filter_state.dart';
import 'qa_keyword_search.dart';
import 'qa_navigation.dart';
import 'qa_session_card.dart';
import 'qa_unread_store.dart';
import 'quora_board_upload.dart';
import 'ask_question_picker.dart';
import 'board/board_studio_flag.dart';
import 'board/music/music_compose_page.dart';
import 'board/video/video_compose_page.dart';
import 'board_editor_page.dart';

/// 随身答列表（复刻 QuoraView：领域 / 学科 / 关键词 / 时间 / 关注筛选 + 滚动懒加载）
class QaPage extends StatefulWidget {
  const QaPage({super.key});

  @override
  State<QaPage> createState() => _QaPageState();
}

class _QaPageState extends State<QaPage> {
  static const int _take = 12;

  final ScrollController _controller = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  List<QuoraCatalog> _catalogs = <QuoraCatalog>[];
  List<QuoraTopic> _topics = <QuoraTopic>[];
  final List<QuoraSession> _sessions = <QuoraSession>[];

  /// 多选移动：长按/右击卡片进入，选中项按会话 id 记录。
  final Set<String> _selectedIds = <String>{};
  bool _selecting = false;
  bool _moving = false;
  bool _deleting = false;

  int _catalogId = 0;
  String _keyword = '';

  /// 官方「科目 / 筛选 / 排序」三块的完整筛选条件（见 [QaFilterState]）。
  QaFilterState _filter = const QaFilterState();

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    QaCatalogRequest.instance.addListener(_onCatalogRequested);
    _bootstrap();
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    QaCatalogRequest.instance.removeListener(_onCatalogRequested);
    _controller.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// 全局搜索里点「随身答分类」时，切到对应分类。
  void _onCatalogRequested() {
    final requested = QaCatalogRequest.instance.value;
    if (requested == null) return;
    // 先消费掉（ValueNotifier 同步通知，置空会再进一次本方法并直接返回）。
    QaCatalogRequest.instance.value = null;
    if (!mounted) return;
    if (_catalogs.any((catalog) => catalog.numericId == requested)) {
      _selectCatalog(requested);
      return;
    }
    setState(() => _catalogId = requested);
    _reload();
  }

  void _onScroll() {
    if (_controller.position.pixels >=
        _controller.position.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  Future<void> _bootstrap() async {
    // 页面还没建好时收到的「切换分类」请求，在这里消费（正常情况是上面监听器处理）。
    final requestedCatalog = QaCatalogRequest.consume();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final catalogs = (await QuoraApi.getCatalogs()).orderedForDisplay();
      if (!mounted) return;
      setState(() {
        _catalogs = catalogs;
        // 官方 TabBar 必须有一个选中项；系统分类（sort == 0）排在最前，
        // 因此默认落在「讨论中」（id 0）。
        if (requestedCatalog != null &&
            catalogs.any((catalog) => catalog.numericId == requestedCatalog)) {
          _catalogId = requestedCatalog;
        } else if (_catalogId == 0 && catalogs.isNotEmpty) {
          _catalogId = catalogs.first.numericId;
        }
      });
      QaUnreadStore.instance.applyCatalogs(catalogs);
      await _reload();
      // 科目单独异步加载，不阻塞问题列表；打开筛选时为空会再拉一次。
      unawaited(_loadTopics());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  bool get _collectMode => _catalogId == QaCatalogTabs.collectId;

  Future<List<QuoraSession>> _fetchSessions({required int skip}) {
    if (_collectMode) {
      // 收藏列表只有「科目 + 收藏时间」，与官方 FilterFavoriteContent 一致。
      final favorite = _filter.favorite.apiRange();
      return QuoraApi.getCollectSessions(
        keyword: _keyword,
        topicId: _filter.subjectId,
        skip: skip,
        take: _take,
        collectStart: favorite.start,
        collectEnd: favorite.end,
      );
    }
    final join = _filter.joined.apiRange();
    final update = _filter.updated.apiRange();
    return QuoraApi.getSessions(
      keyword: _keyword,
      catalogId: _catalogId,
      topicId: _filter.subjectId,
      orderBy: _filter.sortKey,
      skip: skip,
      take: _take,
      justWatch: _filter.myRequestKeys,
      justWatchByTeacher: _filter.teacherRequestKeys,
      quoraState: _filter.questionState,
      updateStart: update.start,
      updateEnd: update.end,
      joinStart: join.start,
      joinEnd: join.end,
    );
  }

  Future<void> _reload() async {
    // 整表重载后选中项可能已不在当前分类，退出多选。
    _selecting = false;
    _selectedIds.clear();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final sessions = await _fetchSessions(skip: 0);
      if (!mounted) return;
      setState(() {
        _sessions
          ..clear()
          ..addAll(sessions);
        _hasMore = sessions.length >= _take;
        _loading = false;
      });
      // 未填满可视区时自动续拉（复刻 fillViewport）
      if (_hasMore && _sessions.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fillViewport());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _fillViewport() async {
    for (var guard = 0; guard < 30; guard++) {
      if (!mounted || !_hasMore || _loadingMore) return;
      if (_controller.hasClients &&
          _controller.position.maxScrollExtent <=
              _controller.position.viewportDimension + 240) {
        final loaded = await _loadMorePage();
        if (!loaded) return;
      } else {
        return;
      }
    }
  }

  Future<bool> _loadMorePage() async {
    setState(() => _loadingMore = true);
    try {
      final sessions = await _fetchSessions(skip: _sessions.length);
      if (!mounted) return false;
      setState(() {
        _sessions.addAll(sessions);
        _hasMore = sessions.length >= _take;
        _loadingMore = false;
      });
      return sessions.isNotEmpty;
    } catch (_) {
      if (!mounted) return false;
      setState(() => _loadingMore = false);
      return false;
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    await _loadMorePage();
  }

  @override
  Widget build(BuildContext context) {
    final desktop = context.isDesktopLayout;
    return Scaffold(
      appBar: AppBar(
        title: _selecting
            ? Text('已选 ${_selectedIds.length} 项')
            : const Text('问答'),
        actions: _selecting
            ? _buildSelectionActions()
            : [
                if (!desktop)
                  IconButton(
                    tooltip: '搜索关键词',
                    icon: Badge(
                      isLabelVisible: _keyword.isNotEmpty,
                      child: const Icon(Icons.search),
                    ),
                    onPressed: _openMobileSearch,
                  ),
                // 科目 / 筛选 / 排序合并到这一个入口，位置与之前的筛选按钮一致。
                IconButton(
                  tooltip: '筛选',
                  icon: Badge(
                    isLabelVisible: _filter.badgeCount > 0,
                    label: Text('${_filter.badgeCount}'),
                    child: const Icon(Icons.tune),
                  ),
                  onPressed: _openFilterPanel,
                ),
                const SizedBox(width: 4),
              ],
      ),
      body: Stack(
        // 非 positioned 的 Column 负责撑满 body；否则只剩 AppBar、内容区高度为 0。
        fit: StackFit.expand,
        children: [
          Column(
            children: [
              // 分类栏占满整行：桌面端 tab 从最左侧开始，搜索框固定在行尾。
              _buildCatalogBar(),
              const SizedBox(height: 4),
              const Divider(height: 1),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: desktop ? 900 : 760),
                    child: _buildBody(),
                  ),
                ),
              ),
            ],
          ),
          if (!_selecting)
            Positioned.fill(
              child: ListenableBuilder(
                listenable: PluginManager.instance,
                builder: (context, _) {
                  final actions = PluginManager.instance.actionsFor(
                    PluginPositions.askPlusBtn,
                  );
                  final canUseOwnerOnlyFeatures =
                      FeatureAccess.canSeeOwnerOnlyFeatures;
                  final items = <FabMenuItem>[
                    if (canUseOwnerOnlyFeatures) ...[
                      FabMenuItem(
                        label: '提问',
                        icon: Icons.help_outline,
                        onSelected: _startAskQuestion,
                      ),
                      FabMenuItem(
                        label: '图片搜索问题',
                        icon: Icons.image_search,
                        onSelected: _startImageSearch,
                      ),
                      if (boardStudioEntryEnabled) ...[
                        FabMenuItem(
                          label: '导入音乐提问',
                          icon: Icons.music_note,
                          onSelected: _startMusicQuestion,
                        ),
                        FabMenuItem(
                          label: '导入视频提问',
                          icon: Icons.movie_outlined,
                          onSelected: _startVideoQuestion,
                        ),
                      ],
                    ],
                    for (final action in actions)
                      FabMenuItem(
                        label: action.action.label,
                        icon: pluginIcon(action.action.icon),
                        onSelected: () => openPluginAction(context, action, {
                          'posId': PluginPositions.askPlusBtn,
                          'catalogId': _catalogId,
                          'topicId': _filter.subjectId,
                          'topicName': _filter.subjectLabel,
                          'keyword': _keyword,
                          // 旧字段：保留首个「我的」键值，插件升级期间仍可读。
                          'watchMode': _filter.myRequestKeys.first,
                          'myStatus': _filter.myRequestKeys,
                          'teacherStatus': _filter.teacherRequestKeys,
                          'questionState': _filter.questionState,
                          'sortKey': _filter.sortKey,
                        }),
                      ),
                  ];
                  if (items.isEmpty) return const SizedBox.shrink();
                  return FabMenu(
                    tooltip: '问答操作',
                    heroTag: 'qa-plugin-menu',
                    items: items,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCatalogBar() {
    final desktop = context.isDesktopLayout;
    final tabs = _catalogs.isEmpty
        ? const SizedBox.shrink()
        : QaCatalogTabs(
            catalogs: _catalogs,
            selectedId: _catalogId,
            onSelected: _selectCatalog,
            onEditCatalogs: _openCatalogEditor,
          );
    if (!desktop) return tabs;
    // 桌面端：分类 tab 靠左，关键词搜索固定在整行最右侧。
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Expanded(child: tabs),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SizedBox(
              width: 300,
              child: QaKeywordSearchField(
                controller: _searchController,
                onSubmitted: _applyKeyword,
                onClear: _clearKeyword,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _selectCatalog(int id) {
    if (_catalogId == id) return;
    setState(() => _catalogId = id);
    _reload();
  }

  void _applyKeyword(String value) {
    final next = value.trim();
    if (_searchController.text != next) {
      _searchController.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
    if (_keyword == next) return;
    setState(() => _keyword = next);
    _reload();
  }

  void _clearKeyword() {
    _searchController.clear();
    _applyKeyword('');
  }

  /// 重新拉分类，校正 tab 条（改名/删除/排序后）和未读角标。
  ///
  /// 返回当前选中的分类是否已不存在；为 true 时调用方要重新加载会话列表。
  Future<bool> _refreshCatalogs() async {
    try {
      final ordered = (await QuoraApi.getCatalogs()).orderedForDisplay();
      if (!mounted) return false;
      var selectionLost = false;
      setState(() {
        _catalogs = ordered;
        if (!_collectMode &&
            ordered.isNotEmpty &&
            !ordered.any((catalog) => catalog.numericId == _catalogId)) {
          _catalogId = ordered.first.numericId;
          selectionLost = true;
        }
      });
      QaUnreadStore.instance.applyCatalogs(ordered);
      return selectionLost;
    } catch (_) {
      // 保留旧分类/角标，不影响会话列表刷新。
      return false;
    }
  }

  /// 桌面端右击分类栏 / 移动端长按分类栏：管理分类。
  Future<void> _openCatalogEditor() async {
    await showQaCatalogEditor(context, catalogs: _catalogs);
    if (!mounted) return;
    final selectionLost = await _refreshCatalogs();
    if (!mounted) return;
    if (selectionLost) await _reload();
  }

  Future<void> _openSession(QuoraSession session) async {
    final collected = _collectMode || session.isCollect;
    await context.push(
      '/qa/${session.id}'
      '?askUserPhoto=${Uri.encodeQueryComponent(session.askUserPhoto)}'
      '&isCollect=${collected ? 1 : 0}'
      '&showCollect=${_collectMode ? 1 : 0}',
      extra: QaDetailExtra(isCollect: collected),
    );
    if (!mounted) return;
    // 详情页已调过 ResetReadState；返回时再兜底一次，然后刷新列表和 catalogs，
    // 让卡片未读标签、分类 tab 角标和底部 tab 角标一起更新。
    try {
      await QuoraApi.resetReadState(session.id);
    } catch (_) {}
    if (!mounted) return;
    await _reload();
    await _refreshCatalogs();
  }

  /// 提问：选课程 + 标题 → 画板 → 上传 ZIP/预览图 → CreateSession。
  Future<void> _startAskQuestion() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    final selection = await showAskQuestionPicker(context);
    if (selection == null || !mounted) return;
    final sessionId = await Navigator.of(context, rootNavigator: true)
        .push<String>(
          MaterialPageRoute<String>(
            builder: (_) => BoardEditorPage(
              sessionId: selection.course.id,
              submit: BoardSubmitRequest(
                label: '提交',
                onSubmit: (zip, png) => _submitQuestion(selection, zip, png),
              ),
            ),
          ),
        );
    if (sessionId == null || !mounted) return;
    await _reload();
    if (!mounted) return;
    await context.push('/qa/$sessionId');
    unawaited(QaUnreadStore.instance.refresh());
  }

  Future<String> _submitQuestion(
    AskQuestionSelection selection,
    Uint8List zip,
    Uint8List png,
  ) async {
    final files = await QuoraBoardUpload.upload(zip, png);
    return QuoraApi.createSession(
      courseId: selection.course.id,
      content: files.zipUrl,
      snapshot: files.pngUrl,
      summary: selection.summary,
    );
  }

  /// 以音乐画板发起提问：选课程 → 生成画板 → CreateSession。
  Future<void> _startMusicQuestion() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    final selection = await showAskQuestionPicker(context);
    if (selection == null || !mounted) return;
    final created = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => MusicComposePage(
          sessionId: selection.course.id,
          submit: BoardSubmitRequest(
            label: '提交',
            onSubmit: (zip, png) => _submitQuestion(selection, zip, png),
          ),
        ),
      ),
    );
    if (created != true || !mounted) return;
    await _reload();
    unawaited(QaUnreadStore.instance.refresh());
  }

  /// 以视频画板发起提问：第一段创建会话，其余分段按顺序回复同一条会话。
  Future<void> _startVideoQuestion() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    final selection = await showAskQuestionPicker(context);
    if (selection == null || !mounted) return;
    String? sessionId;
    final sent = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => VideoComposePage(
          sessionId: selection.course.id,
          send: (content, snapshot) async {
            if (sessionId == null) {
              sessionId = await QuoraApi.createSession(
                courseId: selection.course.id,
                content: content,
                snapshot: snapshot,
                summary: selection.summary,
              );
            } else {
              await QuoraApi.addMessage(
                content: content,
                sessionId: sessionId!,
                snapshot: snapshot,
              );
            }
          },
        ),
      ),
    );
    if (sent != true || !mounted) return;
    await _reload();
    if (sessionId != null && mounted) {
      await context.push('/qa/$sessionId');
    }
    unawaited(QaUnreadStore.instance.refresh());
  }

  Future<void> _startImageSearch() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    // 桌面端不再弹移动端底部抽屉，直接走文件选择。
    if (context.isDesktopLayout) {
      await _pickAndSearch(_ImageSource.gallery);
      return;
    }
    final source = await showModalBottomSheet<_ImageSource>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选择'),
              onTap: () => Navigator.of(sheetContext).pop(_ImageSource.gallery),
            ),
            if (Platform.isAndroid || Platform.isIOS)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('拍照'),
                onTap: () =>
                    Navigator.of(sheetContext).pop(_ImageSource.camera),
              ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _pickAndSearch(source);
  }

  Future<void> _pickAndSearch(_ImageSource source) async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    Uint8List? bytes;
    var fileName = 'quora.jpg';
    if (source == _ImageSource.camera) {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 88,
        maxWidth: 2000,
      );
      if (picked == null) return;
      bytes = await picked.readAsBytes();
      fileName = picked.name.isEmpty ? fileName : picked.name;
    } else {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.first;
      bytes = file.bytes;
      if (bytes == null && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (file.name.isNotEmpty) fileName = file.name;
    }
    if (bytes == null || bytes.isEmpty) {
      if (mounted) showToast(context, '没有读取到图片');
      return;
    }
    if (!mounted) return;

    final progress = ValueNotifier<(double?, String)>((null, '正在上传图片'));
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: ValueListenableBuilder<(double?, String)>(
            valueListenable: progress,
            builder: (context, value, _) =>
                TbProgressView(label: value.$2, value: value.$1),
          ),
        ),
      ),
    );

    try {
      final userId = await OssApi.fetchUserId();
      final url = await OssApi.uploadBytes(
        bytes: bytes,
        fileName: fileName,
        userId: userId,
        fc: 'quora_v2',
        mime: _imageMime(fileName),
        onProgress: (sent, total) {
          if (!mounted) return;
          final fraction = total <= 0 ? 0.0 : (sent / total).clamp(0.0, 1.0);
          progress.value = (fraction, '正在上传图片');
        },
      );
      if (!mounted) return;
      progress.value = (null, '正在搜索相似问题…');
      final sessions = await QuoraApi.searchQuora(url);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await context.push('/qa/image-search', extra: sessions);
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      showToast(context, errorText(e));
    } finally {
      progress.dispose();
    }
  }

  String _imageMime(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.bmp')) return 'image/bmp';
    return 'image/jpeg';
  }

  Future<void> _toggleCollectSession(QuoraSession session) async {
    // 收藏 tab 里的条目一律视为已收藏，点击就是取消收藏。
    final current = _collectMode ? true : session.isCollect;
    final next = !current;
    try {
      await QuoraApi.setCollect(sessionId: session.id, isCollect: next);
      if (!mounted) return;
      showToast(context, next ? '已收藏' : '已取消收藏');
      await _reload();
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  bool get _allLoadedSelected =>
      _sessions.isNotEmpty &&
      _sessions.every((session) => _selectedIds.contains(session.id));

  List<Widget> _buildSelectionActions() {
    return [
      IconButton(
        tooltip: _allLoadedSelected ? '取消全选' : '全选',
        icon: Icon(_allLoadedSelected ? Icons.deselect : Icons.select_all),
        onPressed: _sessions.isEmpty ? null : _toggleSelectAll,
      ),
      if (_moving || _deleting)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        )
      else ...[
        IconButton(
          tooltip: '移动到分类',
          icon: const Icon(Icons.drive_file_move_outline),
          onPressed: _selectedIds.isEmpty ? null : _moveSelected,
        ),
        IconButton(
          tooltip: '删除所选提问',
          icon: const Icon(Icons.delete_outline),
          onPressed: _selectedIds.isEmpty ? null : _deleteSelected,
        ),
      ],
      IconButton(
        tooltip: '退出多选',
        icon: const Icon(Icons.close),
        onPressed: _exitSelection,
      ),
      const SizedBox(width: 4),
    ];
  }

  /// 长按/右击卡片：进入多选并切换该条；再次操作则取消选中。
  void _toggleSessionSelection(QuoraSession session) {
    // 收藏列表是虚拟分类：问题本身仍属于原分类，收藏页不提供移动。
    if (_collectMode) {
      showToast(context, '收藏的问题不能移动分类');
      return;
    }
    setState(() {
      _selecting = true;
      if (!_selectedIds.add(session.id)) _selectedIds.remove(session.id);
      if (_selectedIds.isEmpty) _selecting = false;
    });
  }

  void _exitSelection() {
    if (!_selecting && _selectedIds.isEmpty) return;
    setState(() {
      _selecting = false;
      _selectedIds.clear();
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_allLoadedSelected) {
        _selectedIds.clear();
        _selecting = false;
      } else {
        _selectedIds.addAll(_sessions.map((session) => session.id));
        _selecting = true;
      }
    });
  }

  /// 把多选的问题批量移动到目标分类。
  Future<void> _moveSelected() async {
    if (_collectMode) {
      showToast(context, '收藏的问题不能移动分类');
      return;
    }
    if (_selectedIds.isEmpty || _moving) return;
    final target = await showQaCatalogPicker(
      context,
      catalogs: _catalogs,
      count: _selectedIds.length,
      excludeId: _catalogId,
    );
    if (target == null || !mounted) return;
    final ids = _selectedIds.toList(growable: false);
    setState(() => _moving = true);
    try {
      await QuoraApi.multiChangeCatalog(
        catalogId: target.numericId,
        sessionIds: ids,
      );
      if (!mounted) return;
      showToast(context, '已移动 ${ids.length} 个问题到「${target.displayName}」');
      _exitSelection();
      await _reload();
      if (!mounted) return;
      await _refreshCatalogs();
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  /// 批量删除整个提问（连同全部回复），接口 `Quora/MultiRemoveSessionAsync`。
  Future<void> _deleteSelected() async {
    if (_collectMode) {
      showToast(context, '收藏的问题不能删除');
      return;
    }
    if (_selectedIds.isEmpty || _deleting) return;
    final count = _selectedIds.length;
    final ok = await confirmDialog(
      context,
      title: '删除提问',
      content: '将删除 $count 个提问及其全部回复，删除后不可恢复。',
      confirmText: '删除',
      danger: true,
    );
    if (!ok || !mounted) return;
    final ids = _selectedIds.toList(growable: false);
    setState(() => _deleting = true);
    try {
      await QuoraApi.multiRemoveSessions(ids);
      if (!mounted) return;
      showToast(context, '已删除 $count 个提问');
      _exitSelection();
      await _reload();
      if (!mounted) return;
      await _refreshCatalogs();
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  /// 科目来自接口 `Quora/GetQuoraStudentTopicsAsync`：每次打开筛选面板都重新
  /// 拉一次（科目由学校配置，可能随时新增）；失败时沿用上次结果。
  Future<void> _loadTopics() async {
    try {
      final topics = await QuoraApi.getStudentTopics();
      if (!mounted) return;
      setState(() => _topics = topics);
    } catch (_) {
      // 失败时面板仍可用「全部科目」与已缓存科目，下次打开再试。
    }
  }

  /// 科目 / 筛选 / 排序合并成一个面板；确认后整表重载。
  Future<void> _openFilterPanel() async {
    await _loadTopics();
    if (!mounted) return;
    final next = await showQaFilterPanel(
      context,
      filter: _filter,
      topics: _topics,
      collectMode: _collectMode,
    );
    if (next == null || !mounted || next == _filter) return;
    setState(() => _filter = next);
    await _reload();
  }

  Future<void> _openMobileSearch() async {
    final controller = TextEditingController(text: _keyword);
    try {
      final result = await showModalBottomSheet<String>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheetContext) {
          final insets = MediaQuery.viewInsetsOf(sheetContext);
          return Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + insets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                QaKeywordSearchField(
                  controller: controller,
                  autoFocus: true,
                  onSubmitted: (value) => Navigator.of(sheetContext).pop(value),
                  onClear: controller.clear,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: () =>
                          Navigator.of(sheetContext).pop(controller.text),
                      child: const Text('搜索'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
      if (!mounted || result == null) return;
      _applyKeyword(result);
    } finally {
      controller.dispose();
    }
  }

  /// 会话卡片：多选模式下点击=勾选，长按/右击进入或取消选中。
  Widget _buildSessionCard(QuoraSession session) {
    final selected = _selectedIds.contains(session.id);
    return QaSessionCard(
      session: session,
      selecting: _selecting,
      selected: selected,
      onTap: () =>
          _selecting ? _toggleSessionSelection(session) : _openSession(session),
      onLongPress: () => _toggleSessionSelection(session),
      onSecondaryTap: () => _toggleSessionSelection(session),
      // 多选时隐藏收藏按钮，右上角让给勾选标记。
      collected: _selecting ? null : (_collectMode ? true : null),
      onToggleCollect: _selecting || !_collectMode
          ? null
          : () => _toggleCollectSession(session),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(text: '正在加载问题…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _reload);
    if (_sessions.isEmpty) {
      return EmptyView(
        icon: _collectMode ? Icons.star_border : Icons.forum_outlined,
        text: _collectMode ? '还没有收藏的问题' : '暂时没有可查看的问题',
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // 按可用宽度决定每行卡片数
        final columns = constraints.maxWidth >= 880
            ? 3
            : (constraints.maxWidth >= 520 ? 2 : 1);
        final rows = (_sessions.length / columns).ceil();
        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView.separated(
            controller: _controller,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
            itemCount: rows + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, rowIndex) {
              if (rowIndex >= rows) return _buildFooter();
              final start = rowIndex * columns;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < columns; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: start + i < _sessions.length
                            ? _buildSessionCard(_sessions[start + i])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildFooter() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: TextButton(onPressed: _loadMore, child: const Text('加载更多')),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Text(
          '已全部加载（${_sessions.length} 个问题）',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}

enum _ImageSource { gallery, camera }
