import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/util/urls.dart';
import '../../data/api/teacher_share_api.dart';
import '../../data/models/teacher_share.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/master_detail_stage.dart';
import '../../shared/widgets/md3_expressive_icon_button.dart';
import '../../shared/widgets/md3_search_field.dart';
import 'teacher_share_opener.dart';

/// 「教师分享」数据源。默认走官方 SuperShare 接口，测试时可替换。
class TeacherShareDataSource {
  const TeacherShareDataSource();

  Future<List<TeacherShareTeacher>> teachers() =>
      TeacherShareApi.retrieveTeachers();

  Future<({int totalCount, List<TeacherShareFile> files})> all() =>
      TeacherShareApi.sharedToMe();

  Future<({int totalCount, List<TeacherShareFile> files})> byTeacher(
    int teacherId,
  ) => TeacherShareApi.sharedByTeacher(teacherId);

  Future<({int totalCount, List<TeacherShareFile> files})> children({
    required String parentId,
    required int ownerId,
  }) => TeacherShareApi.children(parentId: parentId, ownerId: ownerId);

  Future<List<TeacherShareFile>> search(String keyword) async {
    final result = await TeacherShareApi.sharedToMe(keyword);
    return result.files;
  }
}

/// 学习页右上角的「教师分享」页。
///
/// 对应官方云笔记的学生端「分享给我」：
/// - 按老师看：`RetrieveTeachers` 老师列表 → 某位老师的分享列表；
/// - 看全部：`SharedToMe` 全部内容；
/// - 两种情况都支持文件夹逐层进入（`GetByParentId` + `ownerId`）与关键字搜索。
class TeacherSharePage extends StatefulWidget {
  const TeacherSharePage({
    super.key,
    this.dataSource = const TeacherShareDataSource(),
  });

  final TeacherShareDataSource dataSource;

  @override
  State<TeacherSharePage> createState() => _TeacherSharePageState();
}

enum _Scope { teachers, all }

class _Crumb {
  const _Crumb({
    required this.folderId,
    required this.name,
    required this.ownerId,
  });

  /// 文件夹节点的 fileId，进入下一层时作为 `parentId` 传给接口。
  final String folderId;
  final String name;
  final int ownerId;
}

class _TeacherSharePageState extends State<TeacherSharePage> {
  final TextEditingController _searchController = TextEditingController();

  _Scope _scope = _Scope.teachers;

  List<TeacherShareTeacher> _teachers = const <TeacherShareTeacher>[];
  bool _teachersLoading = true;
  String? _teachersError;
  TeacherShareTeacher? _teacher;

  final List<_Crumb> _crumbs = <_Crumb>[];
  List<TeacherShareFile> _files = const <TeacherShareFile>[];
  int _totalCount = 0;
  bool _filesLoading = false;
  String? _filesError;

  bool _showSearch = false;
  String _keyword = '';
  List<TeacherShareFile>? _searchResults;
  bool _searching = false;
  String? _searchError;

  @override
  void initState() {
    super.initState();
    _loadTeachers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _searchingFiles =>
      _searchResults != null && _keyword.trim().isNotEmpty;

  String get _title {
    final crumbs = _crumbs;
    if (crumbs.isNotEmpty) return crumbs.last.name;
    if (_teacher != null) return _teacher!.teacherName;
    return '教师分享';
  }

  Future<void> _loadTeachers() async {
    setState(() {
      _teachersLoading = true;
      _teachersError = null;
    });
    try {
      final teachers = await widget.dataSource.teachers();
      if (!mounted) return;
      setState(() {
        _teachers = teachers;
        _teachersLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _teachersError = errorText(error);
        _teachersLoading = false;
      });
    }
  }

  Future<void> _loadFiles() async {
    setState(() {
      _filesLoading = true;
      _filesError = null;
    });
    try {
      final crumbs = _crumbs;
      final teacher = _teacher;
      final result = crumbs.isNotEmpty
          ? await widget.dataSource.children(
              parentId: crumbs.last.folderId,
              ownerId: crumbs.last.ownerId,
            )
          : teacher != null
          ? await widget.dataSource.byTeacher(teacher.teacherId)
          : await widget.dataSource.all();
      if (!mounted) return;
      setState(() {
        _files = sortTeacherShareFiles(result.files);
        _totalCount = result.totalCount;
        _filesLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _filesError = errorText(error);
        _filesLoading = false;
      });
    }
  }

  Future<void> _runSearch(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _searchResults = null;
        _searchError = null;
        _searching = false;
      });
      return;
    }
    setState(() {
      _keyword = trimmed;
      _searching = true;
      _searchError = null;
    });
    try {
      final results = await widget.dataSource.search(trimmed);
      if (!mounted || _keyword != trimmed) return;
      setState(() {
        _searchResults = sortTeacherShareFiles(results);
        _searching = false;
      });
    } catch (error) {
      if (!mounted || _keyword != trimmed) return;
      setState(() {
        _searchError = errorText(error);
        _searchResults = const <TeacherShareFile>[];
        _searching = false;
      });
    }
  }

  void _toggleSearch() {
    setState(() {
      _showSearch = !_showSearch;
      if (!_showSearch) {
        _keyword = '';
        _searchResults = null;
        _searchController.clear();
        FocusManager.instance.primaryFocus?.unfocus();
      }
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _keyword = '';
      _searchResults = null;
      _searchError = null;
    });
  }

  void _selectTeacher(TeacherShareTeacher teacher) {
    setState(() {
      _scope = _Scope.teachers;
      _teacher = teacher;
      _crumbs.clear();
      _files = const <TeacherShareFile>[];
    });
    _loadFiles();
  }

  void _selectScope(_Scope scope) {
    if (scope == _scope) return;
    setState(() {
      _scope = scope;
      _teacher = null;
      _crumbs.clear();
      _files = const <TeacherShareFile>[];
      _totalCount = 0;
    });
    if (scope == _Scope.teachers) {
      if (_teachers.isEmpty) _loadTeachers();
    } else {
      _loadFiles();
    }
  }

  Future<void> _enterFolder(TeacherShareFile folder) async {
    setState(() {
      _crumbs.add(
        _Crumb(
          folderId: folder.fileId,
          name: folder.fileName,
          ownerId: folder.ownerId,
        ),
      );
    });
    await _loadFiles();
  }

  Future<void> _popToCrumb(int index) async {
    setState(() {
      _crumbs.removeRange(index + 1, _crumbs.length);
      if (index < 0) _crumbs.clear();
    });
    await _loadFiles();
  }

  /// 顶部返回：先退回上一层（文件夹 → 老师内容 → 老师列表），
  /// 到根之后才允许离开本页。
  Future<void> _goUp() async {
    if (_crumbs.isNotEmpty) {
      await _popToCrumb(-1);
      return;
    }
    if (_teacher != null) {
      setState(() {
        _teacher = null;
        _scope = _Scope.teachers;
        _files = const <TeacherShareFile>[];
        _totalCount = 0;
      });
    }
  }

  bool get _canGoUp => _crumbs.isNotEmpty || _teacher != null;

  Future<void> _openFromSearch(TeacherShareFile file) async {
    if (!file.isFolder) {
      await openTeacherShareFile(context, file);
      return;
    }
    setState(() {
      _teacher = null;
      _scope = _Scope.all;
      _crumbs
        ..clear()
        ..add(
          _Crumb(
            folderId: file.fileId,
            name: file.fileName,
            ownerId: file.ownerId,
          ),
        );
      _searchResults = null;
      _keyword = '';
      _searchController.clear();
      _showSearch = false;
    });
    await _loadFiles();
  }

  Future<void> _refreshCurrent() async {
    if (_searchingFiles) {
      await _runSearch(_keyword);
      return;
    }
    if (_teacher == null && _scope == _Scope.teachers && _crumbs.isEmpty) {
      await _loadTeachers();
      return;
    }
    await _loadFiles();
  }

  Future<void> _download(TeacherShareFile file) async {
    try {
      final path = await downloadTeacherShareFile(file);
      if (!mounted) return;
      if (path == null) {
        showToast(context, '该内容需要先打开再保存');
      } else {
        showToast(context, '已保存：$path');
      }
    } catch (error) {
      if (!mounted) return;
      showToast(context, errorText(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final desktop = context.isDesktopLayout;
    return PopScope(
      canPop: desktop || (!_canGoUp && !_searchingFiles),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || desktop) return;
        if (_searchingFiles) {
          _clearSearch();
          return;
        }
        _goUp();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            onPressed: () {
              if (desktop) {
                Navigator.of(context).maybePop();
                return;
              }
              if (_searchingFiles) {
                _clearSearch();
                return;
              }
              if (_canGoUp) {
                _goUp();
                return;
              }
              Navigator.of(context).maybePop();
            },
          ),
          title: Text(
            desktop ? '教师分享' : _title,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            Md3ExpressiveIconButton(
              icon: _showSearch ? Icons.search_off : Icons.search,
              tooltip: _showSearch ? '收起搜索' : '搜索分享内容',
              toggled: _showSearch,
              onPressed: _toggleSearch,
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: '刷新',
              onPressed: _refreshCurrent,
              icon: const Icon(Icons.refresh),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: desktop ? _buildDesktop(context) : _buildMobile(context),
      ),
    );
  }

  Widget _buildMobile(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: Column(
          children: [
            _buildSearchReveal(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchReveal() {
    return Md3SearchReveal(
      visible: _showSearch,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Md3SearchField(
        controller: _searchController,
        hintText: '搜索老师分享的文件',
        autoFocus: true,
        onChanged: (value) {
          if (value.trim().isEmpty) _clearSearch();
        },
        onSubmitted: _runSearch,
        onClear: _clearSearch,
      ),
    );
  }

  /// 桌面端：左栏老师列表（按老师 / 全部内容），右栏文件列表。
  Widget _buildDesktop(BuildContext context) {
    return MasterDetailStage(
      sourcePane: _buildTeacherList(),
      listPane: _buildFilePane(),
    );
  }

  Widget _buildFilePane() {
    return Column(
      children: [
        _buildSearchReveal(),
        if (_searchingFiles) ...[
          _buildFilePaneHeader(searching: true),
          Expanded(child: _buildSearchResults(desktop: true)),
        ] else if (_scope == _Scope.teachers && _teacher == null) ...[
          const Expanded(child: _TeacherSharePlaceholder()),
        ] else ...[
          _buildFilePaneHeader(),
          Expanded(
            child: _buildFileList(
              atRoot: _crumbs.isEmpty && _teacher == null,
              desktop: true,
            ),
          ),
        ],
      ],
    );
  }

  String get _paneTitle {
    if (_crumbs.isNotEmpty) return _crumbs.last.name;
    if (_teacher != null) return _teacher!.teacherName;
    return _scope == _Scope.all ? '全部分享' : '教师分享';
  }

  Widget _buildFilePaneHeader({bool searching = false}) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final title = searching ? '搜索结果' : _paneTitle;
    final canGoBack = searching || _crumbs.isNotEmpty;
    final count = _totalCount > 0 ? _totalCount : _files.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 4),
      child: Row(
        children: [
          if (canGoBack)
            IconButton.filledTonal(
              tooltip: searching ? '退出搜索' : '返回上一级',
              onPressed: searching ? _clearSearch : () => _popToCrumb(-1),
              icon: const Icon(Icons.arrow_back),
            )
          else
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
                  searching ? '「$_keyword」' : '共 $count 项',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: '刷新',
            visualDensity: VisualDensity.compact,
            onPressed: _refreshCurrent,
            icon: const Icon(Icons.refresh),
            style: IconButton.styleFrom(
              backgroundColor: scheme.surfaceContainerHigh,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_searchingFiles) return _buildSearchResults();

    final atRoot = _crumbs.isEmpty && _teacher == null;
    final isTeacherList = atRoot && _scope == _Scope.teachers;
    if (isTeacherList) return _buildTeacherList();
    return _buildFileList(atRoot: atRoot);
  }

  Widget _buildTeacherList() {
    if (_teachersLoading) return const LoadingView(text: '正在加载老师列表…');
    if (_teachersError != null) {
      return ErrorView(message: _teachersError!, onRetry: _loadTeachers);
    }
    if (_teachers.isEmpty) {
      return const EmptyView(icon: Icons.people_outline, text: '还没有老师分享资料给你');
    }
    final scheme = Theme.of(context).colorScheme;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        _SummaryHeader(
          value: '${_teachers.length}',
          unit: '位老师',
          description: '分享过学习资料给你，点开查看 TA 的内容',
        ),
        _ScopeSelector(scope: _scope, onChanged: _selectScope),
        const SizedBox(height: 12),
        Material(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var index = 0; index < _teachers.length; index++) ...[
                _TeacherRow(
                  teacher: _teachers[index],
                  selected:
                      _scope == _Scope.teachers &&
                      _teacher?.teacherId == _teachers[index].teacherId,
                  onTap: () => _selectTeacher(_teachers[index]),
                ),
                if (index < _teachers.length - 1)
                  Divider(
                    height: 1,
                    indent: 72,
                    endIndent: 12,
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
    return RefreshIndicator(
      onRefresh: () async {
        await _loadTeachers();
      },
      child: list,
    );
  }

  Widget _buildFileList({required bool atRoot, bool desktop = false}) {
    if (_filesLoading && _files.isEmpty) {
      return const LoadingView(text: '正在加载分享内容…');
    }
    if (_filesError != null) {
      return ErrorView(message: _filesError!, onRetry: _loadFiles);
    }
    if (_files.isEmpty) {
      return EmptyView(
        icon: _crumbs.isEmpty
            ? Icons.folder_open_outlined
            : Icons.folder_off_outlined,
        text: _crumbs.isEmpty ? '这里还没有分享内容' : '这个文件夹是空的',
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        if (desktop) ...[
          // 桌面端：标题/计数/返回都在右栏头部，这里只保留文件夹面包屑。
          if (_crumbs.isNotEmpty)
            _Breadcrumbs(
              rootLabel: _teacher?.teacherName ?? '全部分享',
              crumbs: _crumbs,
              onRoot: () => _popToCrumb(-1),
              onCrumb: (index) => _popToCrumb(index),
            ),
        ] else ...[
          if (atRoot && _scope == _Scope.all)
            _SummaryHeader(
              value: '$_totalCount',
              unit: '份分享',
              description: '来自老师与同学的全部内容',
            ),
          if (_teacher != null || _crumbs.isNotEmpty)
            _Breadcrumbs(
              rootLabel: _teacher?.teacherName ?? '全部分享',
              crumbs: _crumbs,
              onRoot: _goUp,
              onCrumb: (index) => _popToCrumb(index),
            ),
          if (atRoot) _ScopeSelector(scope: _scope, onChanged: _selectScope),
          if (atRoot) const SizedBox(height: 12),
          if (_crumbs.isEmpty && _files.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
              child: Text(
                '共 ${_files.length} 项',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
        Material(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var index = 0; index < _files.length; index++) ...[
                _ShareFileRow(
                  file: _files[index],
                  showOwner: _scope == _Scope.all || _crumbs.isNotEmpty,
                  onTap: () async {
                    final file = _files[index];
                    if (file.isFolder) {
                      await _enterFolder(file);
                      return;
                    }
                    await openTeacherShareFile(context, file);
                  },
                  onDownload: () => _download(_files[index]),
                ),
                if (index < _files.length - 1)
                  Divider(
                    height: 1,
                    indent: 68,
                    endIndent: 12,
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
    return RefreshIndicator(
      onRefresh: () async {
        await _loadFiles();
      },
      child: list,
    );
  }

  Widget _buildSearchResults({bool desktop = false}) {
    if (_searching) return const LoadingView(text: '正在搜索…');
    if (_searchError != null) {
      return ErrorView(
        message: _searchError!,
        onRetry: () => _runSearch(_keyword),
      );
    }
    final results = _searchResults ?? const <TeacherShareFile>[];
    if (results.isEmpty) {
      return EmptyView(icon: Icons.search_off, text: '没有找到与「$_keyword」相关的分享');
    }
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        if (!desktop)
          _Breadcrumbs(
            rootLabel: '搜索结果',
            crumbs: const <_Crumb>[],
            onRoot: _clearSearch,
            onCrumb: (_) {},
          ),
        Material(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var index = 0; index < results.length; index++) ...[
                _ShareFileRow(
                  file: results[index],
                  showOwner: true,
                  onTap: () => _openFromSearch(results[index]),
                  onDownload: results[index].isFolder
                      ? null
                      : () => _download(results[index]),
                ),
                if (index < results.length - 1)
                  Divider(
                    height: 1,
                    indent: 68,
                    endIndent: 12,
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 文件夹在前、其余按更新时间倒序（与官方 `ShareFileViewModel.pageData` 一致）。
List<TeacherShareFile> sortTeacherShareFiles(Iterable<TeacherShareFile> files) {
  final list = files.toList();
  int timeOf(TeacherShareFile file) =>
      DateTime.tryParse(
        file.updateTime.replaceFirst(' ', 'T'),
      )?.millisecondsSinceEpoch ??
      0;
  list.sort((a, b) {
    if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
    final byTime = timeOf(b).compareTo(timeOf(a));
    if (byTime != 0) return byTime;
    return a.fileName.compareTo(b.fileName);
  });
  return list;
}

/// 桌面端右栏还没有选中老师时的占位。
class _TeacherSharePlaceholder extends StatelessWidget {
  const _TeacherSharePlaceholder();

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
                Icons.cast_for_education,
                size: 44,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '从左侧选择一位老师',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '或选择「全部内容」浏览所有分享',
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

/// M3E 的「大数字 + 说明」头部，用来交代当前页面的规模。
class _SummaryHeader extends StatelessWidget {
  const _SummaryHeader({
    required this.value,
    required this.unit,
    required this.description,
  });

  final String value;
  final String unit;
  final String description;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: textTheme.displaySmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                unit,
                style: textTheme.titleMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            description,
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// M3E 分段按钮：按老师 / 全部内容。
class _ScopeSelector extends StatelessWidget {
  const _ScopeSelector({required this.scope, required this.onChanged});

  final _Scope scope;
  final ValueChanged<_Scope> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<_Scope>(
      segments: const [
        ButtonSegment<_Scope>(
          value: _Scope.teachers,
          icon: Icon(Icons.people_alt_outlined, size: 18),
          label: Text('按老师'),
        ),
        ButtonSegment<_Scope>(
          value: _Scope.all,
          icon: Icon(Icons.inbox_outlined, size: 18),
          label: Text('全部内容'),
        ),
      ],
      selected: <_Scope>{scope},
      showSelectedIcon: false,
      onSelectionChanged: (selection) {
        if (selection.isEmpty) return;
        onChanged(selection.first);
      },
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        shape: const WidgetStatePropertyAll<OutlinedBorder>(StadiumBorder()),
        side: WidgetStatePropertyAll<BorderSide>(
          BorderSide(
            color: Theme.of(
              context,
            ).colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
    );
  }
}

class _Breadcrumbs extends StatelessWidget {
  const _Breadcrumbs({
    required this.rootLabel,
    required this.crumbs,
    required this.onRoot,
    required this.onCrumb,
  });

  final String rootLabel;
  final List<_Crumb> crumbs;
  final VoidCallback onRoot;
  final ValueChanged<int> onCrumb;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Row(
        children: [
          TextButton(
            onPressed: onRoot,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(rootLabel, style: textTheme.labelLarge),
          ),
          for (var index = 0; index < crumbs.length; index++) ...[
            Icon(Icons.chevron_right, size: 18, color: scheme.outline),
            TextButton(
              onPressed: () => onCrumb(index),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                crumbs[index].name,
                style: textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TeacherRow extends StatelessWidget {
  const _TeacherRow({
    required this.teacher,
    required this.onTap,
    this.selected = false,
  });

  final TeacherShareTeacher teacher;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final picture = teacher.picture.trim();
    final time = teacher.updateTime.trim();
    final foreground = selected ? scheme.onSecondaryContainer : null;
    final secondary = selected
        ? scheme.onSecondaryContainer.withValues(alpha: 0.72)
        : scheme.onSurfaceVariant;
    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: selected
                    ? scheme.onSecondaryContainer.withValues(alpha: 0.1)
                    : scheme.primaryContainer,
                foregroundImage: picture.isEmpty
                    ? null
                    : NetworkImage(userAvatarUrl(picture)),
                onForegroundImageError: picture.isEmpty ? null : (_, _) {},
                child: Text(
                  teacher.teacherName.isEmpty
                      ? '师'
                      : teacher.teacherName.characters.first,
                  style: textTheme.titleMedium?.copyWith(
                    color: selected
                        ? scheme.onSecondaryContainer
                        : scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      teacher.teacherName.isEmpty
                          ? '未命名老师'
                          : teacher.teacherName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: foreground,
                      ),
                    ),
                    if (time.isNotEmpty && !time.startsWith('1900')) ...[
                      const SizedBox(height: 2),
                      Text(
                        '最近分享 $time',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(color: secondary),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 20, color: secondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShareFileRow extends StatelessWidget {
  const _ShareFileRow({
    required this.file,
    required this.onTap,
    required this.showOwner,
    this.onDownload,
  });

  final TeacherShareFile file;
  final VoidCallback onTap;
  final bool showOwner;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final tint = _tintOf(file.kind, scheme);
    final subtitle = showOwner && !file.isFolder && file.ownerName.isNotEmpty
        ? '${file.ownerName} · ${file.subtitle}'
        : file.subtitle;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: tint.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(_iconOf(file.kind), size: 20, color: tint.foreground),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.fileName.isEmpty ? '未命名' : file.fileName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (file.isFolder)
              Icon(
                Icons.chevron_right,
                size: 20,
                color: scheme.onSurfaceVariant,
              )
            else if (onDownload != null)
              IconButton(
                tooltip: '保存到本地',
                visualDensity: VisualDensity.compact,
                onPressed: onDownload,
                icon: const Icon(Icons.download_outlined, size: 20),
              ),
          ],
        ),
      ),
    );
  }
}

class _KindTint {
  const _KindTint(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

_KindTint _tintOf(ShareFileKind kind, ColorScheme scheme) {
  if (kind == ShareFileKind.folder) {
    return _KindTint(scheme.tertiaryContainer, scheme.onTertiaryContainer);
  }
  if (kind.isCloudNote) {
    return _KindTint(scheme.primaryContainer, scheme.onPrimaryContainer);
  }
  if (kind.isMicroClass) {
    return _KindTint(scheme.secondaryContainer, scheme.onSecondaryContainer);
  }
  return _KindTint(scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
}

IconData _iconOf(ShareFileKind kind) {
  switch (kind) {
    case ShareFileKind.folder:
      return Icons.folder_rounded;
    case ShareFileKind.note:
    case ShareFileKind.newNote:
      return Icons.auto_stories_outlined;
    case ShareFileKind.page:
      return Icons.insert_drive_file_outlined;
    case ShareFileKind.ppt:
      return Icons.slideshow_outlined;
    case ShareFileKind.word:
      return Icons.description_outlined;
    case ShareFileKind.pdf:
      return Icons.picture_as_pdf_outlined;
    case ShareFileKind.text:
      return Icons.notes_outlined;
    case ShareFileKind.picture:
      return Icons.image_outlined;
    case ShareFileKind.video:
      return Icons.movie_outlined;
    case ShareFileKind.audio:
      return Icons.graphic_eq;
    case ShareFileKind.excel:
      return Icons.table_chart_outlined;
    case ShareFileKind.microClass:
      return Icons.play_lesson_outlined;
    case ShareFileKind.unknown:
      return Icons.insert_drive_file_outlined;
  }
}
