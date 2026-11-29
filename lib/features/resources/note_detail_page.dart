import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/storage/app_file_store.dart';
import '../../core/util/file_saver.dart';
import '../../data/api/note_api.dart';
import '../../data/models/note.dart';
import '../../data/models/note_resource_local_index.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/image_preview.dart';
import '../../shared/widgets/plugin_actions.dart';
import 'cloud_note_local_document.dart';
import 'cloud_note_interactive_view.dart';
import 'note_export_service.dart';
import 'note_renderer.dart';

class NoteDetailPage extends StatelessWidget {
  const NoteDetailPage({
    super.key,
    required this.fileId,
    required this.fileName,
  });

  final String fileId;
  final String fileName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(
          fileName.isEmpty ? '笔记预览' : fileName,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          PluginActionButton(
            posId: PluginPositions.noteDetail,
            pageContext: {
              'posId': PluginPositions.noteDetail,
              'fileId': fileId,
              'fileName': fileName,
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: NoteDetailBody(
            fileId: fileId,
            fileName: fileName,
            showPluginAction: false,
          ),
        ),
      ),
    );
  }
}

/// 笔记内容主体（桌面端也直接复用）
class NoteDetailBody extends StatefulWidget {
  const NoteDetailBody({
    super.key,
    required this.fileId,
    required this.fileName,
    this.showPluginAction = true,
  });

  final String fileId;
  final String fileName;
  final bool showPluginAction;

  @override
  State<NoteDetailBody> createState() => _NoteDetailBodyState();
}

class _NoteDetailBodyState extends State<NoteDetailBody> {
  final PageController _pageController = PageController();
  final NoteBoardRenderer _fallbackRenderer = const ScreenshotNoteRenderer();

  bool _loading = true;
  String? _error;
  List<NotePageData> _pages = const <NotePageData>[];
  Map<int, CloudNoteLocalPage> _nativePages = const {};
  List<NoteResource> _resources = const <NoteResource>[];
  Timer? _refreshTimer;
  int _nativeRevision = 0;
  int _index = 0;
  String? _busy;
  String? _pdfProgress;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant NoteDetailBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fileId != widget.fileId) {
      _refreshTimer?.cancel();
      _index = 0;
      _load();
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final fileId = widget.fileId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // The first pass downloads page previews (screenshot + snapshot) only, so
      // the note shows up as soon as those files exist; the remaining page data
      // keeps downloading in the background and refreshes the pages in place.
      final resources = await NoteApi.getResources(
        fileId,
        onSynced: () => _scheduleNativeRefresh(fileId),
      );
      final native = await _readNativePages(resources, fileId);
      if (!mounted || fileId != widget.fileId) return;
      setState(() {
        _resources = resources;
        _pages = groupNotePages(resources);
        _nativePages = native;
        _nativeRevision++;
        _loading = false;
      });
      _scheduleNativeRefresh(fileId);
    } catch (e) {
      if (!mounted || fileId != widget.fileId) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  /// Debounces re-reads triggered while resources are still downloading.
  void _scheduleNativeRefresh(String fileId) {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 300), () {
      _refreshNativePages(fileId);
    });
  }

  Future<void> _refreshNativePages(String fileId) async {
    if (!mounted || fileId != widget.fileId || _resources.isEmpty) return;
    final Map<int, CloudNoteLocalPage> native;
    try {
      native = await _readNativePages(_resources, fileId);
    } catch (error) {
      // A file may still be half downloaded; keep the pages already shown.
      debugPrint('[NoteDetailBody] refresh skipped: $error');
      return;
    }
    if (!mounted || fileId != widget.fileId) return;
    setState(() {
      _nativePages = native;
      _nativeRevision++;
    });
  }

  /// Maps API page indices to the pages that already have a local preview.
  ///
  /// A page is usable as soon as its screenshot or snapshot is on disk: the
  /// preview widget keeps showing the native screenshot until the page database
  /// and pictures arrive, then switches to the vector renderer.
  Future<Map<int, CloudNoteLocalPage>> _readNativePages(
    List<NoteResource> resources,
    String fileId,
  ) async {
    final index = NoteResourceLocalIndex.fromResources(
      resources,
      fileId: fileId,
    );
    if (index == null) return const {};
    try {
      final root = await AppFileStore.instance.directory();
      final path = [
        root.path,
        'note',
        'filesystem',
        ...index.noteRelativePath.split('/'),
      ].join(Platform.pathSeparator);
      final document = await CloudNoteLocalDocument.open(
        path,
        pageIndicesByVersion: index.pageIndicesByVersion,
      );
      return {
        for (final page in document.pages)
          if (page.pageIndex != null &&
              (page.hasSnapshot || page.hasScreenshot))
            page.pageIndex! + 1: page,
      };
    } on FileSystemException {
      return const {};
    } on FormatException {
      return const {};
    }
  }

  Future<void> _exportPdf() async {
    if (_busy != null) return;
    setState(() {
      _busy = 'pdf';
      _pdfProgress = '同步数据…';
    });
    try {
      final bytes = await NoteExportService.buildPdf(
        widget.fileId,
        onProgress: (message) {
          if (!mounted || _busy != 'pdf') return;
          setState(() => _pdfProgress = message);
        },
      );
      final name = widget.fileName.isEmpty ? '笔记' : widget.fileName;
      final path = await FileSaver.save('$name.pdf', bytes);
      if (!mounted) return;
      showToast(context, path == null ? '已取消保存' : '已保存：$path');
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = null;
          _pdfProgress = null;
        });
      }
    }
  }

  Future<void> _downloadZip() async {
    if (_busy != null) return;
    setState(() => _busy = 'zip');
    try {
      final bytes = await NoteExportService.buildZip(widget.fileId);
      final name = widget.fileName.isEmpty ? '笔记' : widget.fileName;
      final path = await FileSaver.save('${name}图片.zip', bytes);
      if (!mounted) return;
      showToast(context, path == null ? '已取消保存' : '图片已保存：$path');
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _buildToolbar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Row(
        children: [
          Text(
            '共 ${_pages.length} 页',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const Spacer(),
          if (widget.showPluginAction)
            PluginActionButton(
              posId: PluginPositions.noteDetail,
              pageContext: {
                'posId': PluginPositions.noteDetail,
                'fileId': widget.fileId,
                'fileName': widget.fileName,
                'pageCount': _pages.length,
                'pageIndex': _index,
              },
            ),
          TextButton.icon(
            onPressed: _busy == null ? _exportPdf : null,
            icon: _busy == 'pdf'
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined, size: 18),
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Text(
                _busy == 'pdf' ? (_pdfProgress ?? '正在导出…') : '导出 PDF',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Tooltip(
            message: '把该笔记的全部图片打包成 zip：第x页_缩略图 / 第x页_图片n',
            child: TextButton.icon(
              onPressed: _busy == null ? _downloadZip : null,
              icon: _busy == 'zip'
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_outlined, size: 18),
              label: const Text('下载图片'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingView(text: '正在加载笔记…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    if (_pages.isEmpty) {
      return const EmptyView(
        icon: Icons.auto_stories_outlined,
        text: '该笔记暂无可预览内容',
      );
    }

    final current = _pages[_index.clamp(0, _pages.length - 1)];
    return Column(
      children: [
        _buildToolbar(),
        Expanded(
          child: Stack(
            children: [
              PageView.builder(
                controller: _pageController,
                // Desktop uses wheel/right-drag on the canvas, so the page
                // carousel must not steal horizontal drags or wheel events.
                physics: switch (defaultTargetPlatform) {
                  TargetPlatform.windows ||
                  TargetPlatform.linux ||
                  TargetPlatform.macOS => const NeverScrollableScrollPhysics(),
                  _ => null,
                },
                itemCount: _pages.length,
                onPageChanged: (value) => setState(() => _index = value),
                itemBuilder: (context, index) {
                  final page = _pages[index];
                  final nativePage = _nativePages[page.pageNumber];
                  return Padding(
                    padding: const EdgeInsets.all(12),
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: nativePage == null
                          ? _fallbackRenderer.buildPage(context, page)
                          : CloudNoteInteractivePageView(
                              // Re-read the page whenever more resources have
                              // been downloaded, so the native screenshot is
                              // replaced by the vector rendering as soon as the
                              // page database and pictures are complete.
                              key: ValueKey(
                                '${nativePage.directory.path}#$_nativeRevision',
                              ),
                              page: nativePage,
                            ),
                    ),
                  );
                },
              ),
              if (_pages.length > 1)
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: Chip(label: Text('${_index + 1} / ${_pages.length}')),
                ),
              if (_pages.length > 1)
                Positioned(
                  left: 8,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _PageArrow(
                      icon: Icons.chevron_left,
                      enabled: _index > 0,
                      onTap: () => _pageController.previousPage(
                        duration: AppMotion.spatialDefaultDuration,
                        curve: AppMotion.spatialDefaultCurve,
                      ),
                    ),
                  ),
                ),
              if (_pages.length > 1)
                Positioned(
                  right: 8,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _PageArrow(
                      icon: Icons.chevron_right,
                      enabled: _index < _pages.length - 1,
                      onTap: () => _pageController.nextPage(
                        duration: AppMotion.spatialDefaultDuration,
                        curve: AppMotion.spatialDefaultCurve,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (current.originals.isNotEmpty)
          _OriginalsStrip(urls: current.originals)
        else
          const SizedBox(height: 8),
      ],
    );
  }
}

class _PageArrow extends StatelessWidget {
  const _PageArrow({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox(width: 40);
    return IconButton.filledTonal(
      onPressed: onTap,
      icon: Icon(icon),
      tooltip: '翻页',
    );
  }
}

class _OriginalsStrip extends StatelessWidget {
  const _OriginalsStrip({required this.urls});

  final List<String> urls;

  @override
  Widget build(BuildContext context) {
    final desktop = context.isDesktopLayout;
    return Container(
      height: desktop ? 116 : 96,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '页内图片（${urls.length}）',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: urls.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                return GestureDetector(
                  onTap: () => _openPreview(context, index),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CachedNetworkImage(
                      imageUrl: urls[index],
                      width: 68,
                      height: 68,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => Container(
                        width: 68,
                        height: 68,
                        color: AppColors.field,
                        child: const Icon(
                          Icons.broken_image_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _openPreview(BuildContext context, int index) {
    showImagePreview(context, url: urls[index]);
  }
}
