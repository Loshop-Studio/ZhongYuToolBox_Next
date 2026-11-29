import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../data/models/quora.dart';

/// 问答分类 tab 条。
///
/// 使用官方 Material 3 [TabBar]（`isScrollable: true`），所以选中指示条
/// 会在 tab 之间做官方动画，而不是瞬移。
///
/// 分类可能很多，因此：
/// - Shift + 鼠标滚轮：横向滚动；
/// - 鼠标按住拖动：通过 [_QaTabScrollBehavior] 把 mouse 加入 dragDevices；
/// - 触屏/触控笔：正常手拖动。
class QaCatalogTabs extends StatefulWidget {
  const QaCatalogTabs({
    super.key,
    required this.catalogs,
    required this.selectedId,
    required this.onSelected,
    this.onEditCatalogs,
  });

  /// 最左侧收藏分类的哨兵 id，不会与接口分类冲突。
  static const int collectId = -2;

  final List<QuoraCatalog> catalogs;
  final int selectedId;
  final ValueChanged<int> onSelected;

  /// 桌面端右击 / 移动端长按分类栏时打开「编辑分类」。
  final VoidCallback? onEditCatalogs;

  @override
  State<QaCatalogTabs> createState() => _QaCatalogTabsState();
}

class _QaCatalogTabsState extends State<QaCatalogTabs>
    with TickerProviderStateMixin {
  TabController? _controller;

  @override
  void initState() {
    super.initState();
    _createController();
  }

  @override
  void didUpdateWidget(covariant QaCatalogTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.catalogs.length != widget.catalogs.length) {
      _controller?.dispose();
      _controller = null;
      _createController();
      return;
    }
    final index = _selectedIndex();
    final controller = _controller;
    if (controller != null && controller.index != index) {
      controller.animateTo(index);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _createController() {
    // 0 号 tab 固定是收藏；后面才是接口分类。
    final length = widget.catalogs.length + 1;
    _controller = TabController(
      length: length,
      vsync: this,
      initialIndex: _selectedIndex(),
    );
  }

  int _selectedIndex() {
    if (widget.selectedId == QaCatalogTabs.collectId) return 0;
    if (widget.catalogs.isEmpty) return 0;
    final id = widget.selectedId.toString();
    final index = widget.catalogs.indexWhere((catalog) => catalog.id == id);
    if (index < 0) return 1;
    return (index + 1).clamp(0, widget.catalogs.length);
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      height: 48,
      child: ScrollConfiguration(
        behavior: const _QaTabScrollBehavior(),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          // 桌面端右击、移动端长按分类栏 → 编辑分类。
          onSecondaryTap: widget.onEditCatalogs,
          onLongPress: widget.onEditCatalogs,
          child: TabBar(
            controller: controller,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: const EdgeInsets.symmetric(horizontal: 12),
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
            onTap: (index) {
              if (index == 0) {
                widget.onSelected(QaCatalogTabs.collectId);
                return;
              }
              widget.onSelected(
                int.tryParse(widget.catalogs[index - 1].id) ?? 0,
              );
            },
            tabs: [
              Tab(
                child: AnimatedBuilder(
                  animation: controller,
                  builder: (context, _) {
                    final selected = controller.index == 0;
                    return Tooltip(
                      message: '收藏',
                      child: Icon(
                        selected ? Icons.star : Icons.star_border,
                        size: 20,
                        color: selected
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    );
                  },
                ),
              ),
              for (final catalog in widget.catalogs)
                Tab(
                  child: Badge(
                    isLabelVisible:
                        catalog.hasNewPrimaryMsgs ||
                        catalog.newPrimaryMsgCount > 0,
                    label: catalog.newPrimaryMsgCount > 0
                        ? Text('${catalog.newPrimaryMsgCount}')
                        : null,
                    smallSize: 8,
                    child: Text(catalog.displayName),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 桌面端默认不允许鼠标拖动 ScrollView；分类条需要鼠标按住拖。
class _QaTabScrollBehavior extends MaterialScrollBehavior {
  const _QaTabScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
  };
}
