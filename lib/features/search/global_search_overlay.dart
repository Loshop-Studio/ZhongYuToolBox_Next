import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/responsive/breakpoints.dart';
import 'global_search_controller.dart';
import 'global_search_index.dart';
import 'global_search_models.dart';
import 'global_search_prefs.dart';

const double _sectionRowHeight = 38;
const double _itemRowHeight = 64;
const double _hintRowHeight = 58;

/// 全局搜索遮罩。
///
/// 一个盖住整屏的半透明遮罩 + 顶部居中的搜索框，下面是按分类分组的结果。
/// 以 dialog 路由的形式打开（见 `global_search_host.dart`），这样系统返回键
/// 能直接关掉它。
class GlobalSearchOverlay extends StatefulWidget {
  const GlobalSearchOverlay({super.key});

  @override
  State<GlobalSearchOverlay> createState() => _GlobalSearchOverlayState();
}

class _GlobalSearchOverlayState extends State<GlobalSearchOverlay>
    with SingleTickerProviderStateMixin {
  final GlobalSearchController _controller = GlobalSearchController.instance;
  final TextEditingController _text = TextEditingController();
  final ScrollController _scroll = ScrollController();

  late final AnimationController _animation;
  late final CurvedAnimation _fade;

  GlobalSearchCategory? _filter;
  int _selected = 0;
  bool _closing = false;
  List<_SearchRow> _rows = const <_SearchRow>[];

  @override
  void initState() {
    super.initState();
    _controller.open();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _fade = CurvedAnimation(
      parent: _animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _animation.forward();
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    _fade.dispose();
    _animation.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ 动作

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    FocusScope.of(context).unfocus();
    await _animation.reverse();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _activate(GlobalSearchResult result) async {
    if (_closing) return;
    _closing = true;
    FocusScope.of(context).unfocus();
    await _animation.reverse();
    if (!mounted) return;
    Navigator.of(context).pop(result);
  }

  void _onQueryChanged(String value) {
    // 不能因为输入法还在 composing 就跳过：部分输入法（以及 Gboard）在上屏后
    // 仍会保留 composing 区间，跳过会导致「文字变了但结果不更新」。
    // 远程搜索有 180ms 防抖，拼音中间态最多多发一两次请求，可以接受。
    setState(() {
      _selected = 0;
      // 清空输入时把分类筛选一起收回，避免筛选 chip 消失后无法取消。
      if (value.trim().isEmpty) _filter = null;
    });
    _controller.updateQuery(value);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _clearQuery() {
    _text.clear();
    _onQueryChanged('');
  }

  void _submit() {
    final items = _itemRows();
    if (items.isEmpty) return;
    _activate(items[_selected.clamp(0, items.length - 1)].result);
  }

  void _moveSelection(int delta) {
    final items = _itemRows();
    if (items.isEmpty) return;
    setState(() {
      _selected = (_selected + delta).clamp(0, items.length - 1);
    });
    _revealSelection();
  }

  void _revealSelection() {
    if (!_scroll.hasClients) return;
    var offset = 0.0;
    for (final row in _rows) {
      if (row is _ItemRow && row.index == _selected) break;
      offset += row.height;
    }
    final viewport = _scroll.position.viewportDimension;
    final current = _scroll.offset;
    final target = offset;
    if (target < current) {
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
      );
    } else if (target + _itemRowHeight > current + viewport) {
      _animateTo(target + _itemRowHeight - viewport);
    }
  }

  void _animateTo(double value) {
    _scroll.animateTo(
      value.clamp(0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
    );
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _close();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _moveSelection(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _moveSelection(-1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ------------------------------------------------------------------ 构建

  @override
  Widget build(BuildContext context) {
    final isDesktop = context.isDesktopLayout;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKeyEvent,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) {
          // 行高是固定的（用来算滚动位置），限制一下文字放大倍数，避免大字号溢出。
          return MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Stack(
              children: [
                Positioned.fill(
                  child: FadeTransition(
                    opacity: _fade,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _close,
                      child: ColoredBox(
                        color: Theme.of(context).colorScheme.scrim.withValues(
                          alpha: isDesktop ? 0.42 : 0.54,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: SafeArea(
                    bottom: false,
                    child: AnimatedPadding(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOut,
                      padding: EdgeInsets.only(bottom: bottomInset),
                      child: ListenableBuilder(
                        listenable: _controller,
                        builder: (context, _) =>
                            _buildContent(context, isDesktop),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, bool isDesktop) {
    final rows = _buildRows();
    _rows = rows;
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontal = isDesktop ? 24.0 : 12.0;
        final topGap = isDesktop
            ? (constraints.maxHeight * 0.09).clamp(32.0, 88.0)
            : 10.0;
        final searchHeight = isDesktop ? 60.0 : 52.0;
        final chips = _chipCategories();
        final showFilters =
            _controller.query.trim().isNotEmpty &&
            (chips.length > 1 || _filter != null);
        final filtersHeight = showFilters ? 54.0 : 0.0;
        final showFooter = isDesktop && rows.any((row) => row is _ItemRow);
        final footerHeight = showFooter ? 30.0 : 0.0;

        final panelSpace =
            constraints.maxHeight - topGap - searchHeight - 10 - 12;
        final maxListHeight = math.max(
          86.0,
          math.min(panelSpace - filtersHeight - footerHeight, 560.0),
        );
        final contentHeight = rows.fold<double>(
          0,
          (sum, row) => sum + row.height,
        );
        final listHeight = math.min(contentHeight, maxListHeight);

        return Padding(
          padding: EdgeInsets.fromLTRB(horizontal, topGap, horizontal, 0),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildSearchBox(context, isDesktop: isDesktop),
                  const SizedBox(height: 10),
                  _buildPanel(
                    context,
                    rows: rows,
                    chips: chips,
                    showFilters: showFilters,
                    showFooter: showFooter,
                    listHeight: listHeight,
                    filtersHeight: filtersHeight,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<_SearchRow> _buildRows() {
    final controller = _controller;
    final query = controller.query.trim();
    final categories = _filter != null
        ? <GlobalSearchCategory>[_filter!]
        : _visibleCategories();
    final rows = <_SearchRow>[];
    var itemIndex = 0;
    for (final category in categories) {
      final results = controller.resultsOf(category);
      final pending = controller.isPending(category);
      final error = controller.errorOf(category);
      if (_filter == null && results.isEmpty && !pending && error == null) {
        continue;
      }
      rows.add(
        _SectionRow(
          category: category,
          count: results.length,
          status: controller.statusOf(category),
          loading: pending,
          error: error,
        ),
      );
      for (final result in results) {
        rows.add(_ItemRow(result: result, index: itemIndex++));
      }
    }
    if (query.isEmpty) {
      rows.add(
        _HintRow(
          '桌面端按 Ctrl+F 打开，$_mobileGestureHint。',
          icon: Icons.keyboard_outlined,
        ),
      );
      rows.add(
        const _HintRow(
          '可搜索：功能、专栏、文章、笔记、错题、随身答问题与分类、测评、'
          '优客畅学课程与章节、收藏夹、教师分享、领创应用。',
          icon: Icons.travel_explore_outlined,
        ),
      );
      rows.add(
        const _HintRow(
          '专栏、文章、错题、课程等走本地索引（后台每 5 分钟更新）；'
          '笔记、随身答问题、测评、教师分享走官方搜索接口。',
          icon: Icons.offline_bolt_outlined,
        ),
      );
    } else if (itemIndex == 0) {
      final anyPending = categories.any(controller.isPending);
      final anyError = categories.any(
        (category) => controller.errorOf(category) != null,
      );
      if (!anyPending && !anyError) {
        rows.add(
          _HintRow(
            _filter == null
                ? '没有找到与「$query」匹配的内容，换个关键词试试。'
                : '「${_filter!.label}」里没有匹配的结果。',
            icon: Icons.search_off,
          ),
        );
      }
    }
    return rows;
  }

  String get _mobileGestureHint =>
      switch (GlobalSearchPrefs.instance.mobileGesture) {
        MobileSearchGesture.twoFinger => '移动端双指下拉打开',
        MobileSearchGesture.threeFinger => '移动端三指下拉打开',
        MobileSearchGesture.off => '移动端可从主页右上角打开',
      };

  List<GlobalSearchCategory> _visibleCategories() {
    final list = <GlobalSearchCategory>[];
    for (final category in GlobalSearchCategory.values) {
      final hasResults = _controller.resultsOf(category).isNotEmpty;
      if (!hasResults &&
          !_controller.isPending(category) &&
          _controller.errorOf(category) == null) {
        continue;
      }
      list.add(category);
    }
    return list;
  }

  List<GlobalSearchCategory> _chipCategories() {
    final list = _visibleCategories();
    final filter = _filter;
    if (filter != null && !list.contains(filter)) list.add(filter);
    return list;
  }

  List<_ItemRow> _itemRows() =>
      _rows.whereType<_ItemRow>().toList(growable: false);

  // -------------------------------------------------------------- 搜索框

  Widget _buildSearchBox(BuildContext context, {required bool isDesktop}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      elevation: isDesktop ? 8 : 6,
      color: scheme.surfaceContainerHigh,
      shadowColor: Colors.black.withValues(alpha: 0.28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isDesktop ? 22 : 18),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: isDesktop ? 60 : 52,
        child: Row(
          children: [
            const SizedBox(width: 16),
            Icon(Icons.search, color: scheme.primary, size: isDesktop ? 24 : 22),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _text,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _onQueryChanged,
                onSubmitted: (_) => _submit(),
                style: theme.textTheme.titleMedium,
                decoration: InputDecoration(
                  hintText: '搜索功能、专栏、文章、笔记、错题、测评…',
                  hintStyle: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w400,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _text,
              builder: (context, value, _) {
                if (value.text.isEmpty) return const SizedBox.shrink();
                return IconButton(
                  tooltip: '清除',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: _clearQuery,
                );
              },
            ),
            if (isDesktop) const _KeyboardHint(),
            const SizedBox(width: 4),
            IconButton(
              tooltip: '关闭搜索',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.keyboard_arrow_up, size: 22),
              onPressed: _close,
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- 结果面板

  Widget _buildPanel(
    BuildContext context, {
    required List<_SearchRow> rows,
    required List<GlobalSearchCategory> chips,
    required bool showFilters,
    required bool showFooter,
    required double listHeight,
    required double filtersHeight,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 12,
      color: scheme.surfaceContainerHigh,
      shadowColor: Colors.black.withValues(alpha: 0.32),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showFilters)
            SizedBox(
              height: filtersHeight,
              child: _buildFilterChips(context, chips),
            ),
          if (showFilters) const Divider(height: 1),
          SizedBox(
            height: listHeight,
            child: ListView.builder(
              controller: _scroll,
              padding: EdgeInsets.zero,
              itemCount: rows.length,
              itemBuilder: (context, index) => _buildRow(context, rows[index]),
            ),
          ),
          if (showFooter) ...[
            const Divider(height: 1),
            _buildFooter(context),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterChips(
    BuildContext context,
    List<GlobalSearchCategory> categories,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: const Text('全部'),
            selected: _filter == null,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => setState(() {
              _filter = null;
              _selected = 0;
            }),
          ),
        ),
        for (final category in categories)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              avatar: Icon(
                category.icon,
                size: 16,
                color: _filter == category
                    ? scheme.onSecondaryContainer
                    : scheme.onSurfaceVariant,
              ),
              label: Text(_chipLabel(category)),
              selected: _filter == category,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              onSelected: (selected) => setState(() {
                _filter = selected ? category : null;
                _selected = 0;
              }),
            ),
          ),
      ],
    );
  }

  String _chipLabel(GlobalSearchCategory category) {
    final count = _controller.resultsOf(category).length;
    return count > 0 ? '${category.label} $count' : category.label;
  }

  Widget _buildFooter(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final index = GlobalSearchIndex.instance;
    final updatedAt = index.lastRefreshAt;
    final indexLabel = index.refreshing
        ? '索引更新中…'
        : (updatedAt == null
              ? '索引准备中…'
              : '索引 ${_clock(updatedAt)}');
    return SizedBox(
      height: 30,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Text(
              '${_controller.totalCount} 条结果 · $indexLabel',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Text(
              '↑↓ 选择 · Enter 打开 · Esc 关闭',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _clock(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  Widget _buildRow(BuildContext context, _SearchRow row) {
    if (row is _SectionRow) return _buildSection(context, row);
    if (row is _HintRow) return _buildHint(context, row);
    return _buildItem(context, row as _ItemRow);
  }

  Widget _buildSection(BuildContext context, _SectionRow row) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = row.error ?? row.status;
    return SizedBox(
      height: row.height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
        child: Row(
          children: [
            Icon(row.category.icon, size: 16, color: scheme.primary),
            const SizedBox(width: 7),
            Text(
              row.category.label,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (row.count > 0) ...[
              const SizedBox(width: 6),
              Text(
                '${row.count}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(width: 8),
            if (row.loading || status != null)
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (row.loading)
                      const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: SizedBox.square(
                          dimension: 12,
                          child: CircularProgressIndicator(strokeWidth: 1.6),
                        ),
                      ),
                    if (status != null)
                      Flexible(
                        child: Text(
                          status,
                          maxLines: 1,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: row.error != null
                                ? scheme.error
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHint(BuildContext context, _HintRow row) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      height: row.height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Row(
          children: [
            Icon(row.icon, size: 16, color: scheme.outline),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                row.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItem(BuildContext context, _ItemRow row) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = row.index == _selected;
    final query = _controller.query.trim();
    return SizedBox(
      height: row.height,
      child: Material(
        color: selected
            ? scheme.secondaryContainer.withValues(alpha: 0.55)
            : Colors.transparent,
        child: InkWell(
          onTap: () => _activate(row.result),
          onHover: (hovering) {
            if (hovering && !selected) {
              setState(() => _selected = row.index);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _buildItemIcon(context, row.result),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _highlightedTitle(
                        context,
                        row.result.title,
                        query,
                        selected ? scheme.onSecondaryContainer : null,
                      ),
                      if (row.result.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          row.result.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: selected
                                ? scheme.onSecondaryContainer.withValues(
                                    alpha: 0.78,
                                  )
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItemIcon(BuildContext context, GlobalSearchResult result) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        result.icon ?? result.category.icon,
        size: 18,
        color: scheme.primary,
      ),
    );
  }

  Widget _highlightedTitle(
    BuildContext context,
    String text,
    String query,
    Color? selectedColor,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = theme.textTheme.bodyLarge?.copyWith(
      fontWeight: FontWeight.w500,
      color: selectedColor,
    );
    if (query.isEmpty) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: base,
      );
    }
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <TextSpan>[];
    var start = 0;
    while (start <= text.length) {
      final index = lowerText.indexOf(lowerQuery, start);
      if (index < 0) {
        if (start < text.length) {
          spans.add(TextSpan(text: text.substring(start)));
        }
        break;
      }
      if (index > start) {
        spans.add(TextSpan(text: text.substring(start, index)));
      }
      final end = math.min(index + lowerQuery.length, text.length);
      spans.add(
        TextSpan(
          text: text.substring(index, end),
          style: TextStyle(
            color: selectedColor ?? scheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      start = end;
    }
    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// 键盘快捷键提示（桌面端）。
class _KeyboardHint extends StatelessWidget {
  const _KeyboardHint();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        child: Text(
          Theme.of(context).platform == TargetPlatform.macOS
              ? '⌘ F'
              : 'Ctrl F',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------- 行模型

sealed class _SearchRow {
  const _SearchRow();

  double get height;
}

class _SectionRow extends _SearchRow {
  const _SectionRow({
    required this.category,
    required this.count,
    required this.status,
    required this.loading,
    required this.error,
  });

  final GlobalSearchCategory category;
  final int count;
  final String? status;
  final bool loading;
  final String? error;

  @override
  double get height => _sectionRowHeight;
}

class _ItemRow extends _SearchRow {
  const _ItemRow({required this.result, required this.index});

  final GlobalSearchResult result;
  final int index;

  @override
  double get height => _itemRowHeight;
}

class _HintRow extends _SearchRow {
  const _HintRow(this.text, {required this.icon});

  final String text;
  final IconData icon;

  @override
  double get height => _hintRowHeight;
}
