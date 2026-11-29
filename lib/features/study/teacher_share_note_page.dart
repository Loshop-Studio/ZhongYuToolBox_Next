import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_motion.dart';
import '../../core/util/file_saver.dart';
import '../../core/util/urls.dart';
import '../../data/api/teacher_share_api.dart';
import '../../data/models/note.dart';
import '../../shared/widgets/common.dart';
import '../resources/cloud_note_pdf_exporter.dart';
import '../resources/cloud_note_text_font.dart';
import '../resources/note_renderer.dart';

/// 「教师分享」里的云笔记预览。
///
/// 分享的笔记和本人笔记走的是同一个 `Resources/GetByFileId` 数据模型，
/// 只是接口换成 `SuperShare/GetResourceByFileId` 并带上分享者的 `ownerId`。
/// 这里只取服务端已上传的页面资源（截图/快照），用 [ScreenshotNoteRenderer]
/// 逐页渲染，不落本地缓存，避免污染本人的笔记目录。
class TeacherShareNotePage extends StatefulWidget {
  const TeacherShareNotePage({
    super.key,
    required this.fileId,
    required this.ownerId,
    this.fileName = '',
    this.resourcesLoader,
  });

  final String fileId;
  final int ownerId;
  final String fileName;

  /// 可选：替换资源加载（测试用）。
  final Future<List<NoteResource>> Function(String fileId, int ownerId)?
  resourcesLoader;

  @override
  State<TeacherShareNotePage> createState() => _TeacherShareNotePageState();
}

class _TeacherShareNotePageState extends State<TeacherShareNotePage> {
  final PageController _controller = PageController();
  final NoteBoardRenderer _renderer = const ScreenshotNoteRenderer();

  bool _loading = true;
  String? _error;
  List<NotePageData> _pages = const <NotePageData>[];
  int _index = 0;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _index = 0;
    });
    try {
      final resources =
          await (widget.resourcesLoader?.call(widget.fileId, widget.ownerId) ??
              TeacherShareApi.resourcesOf(
                fileId: widget.fileId,
                ownerId: widget.ownerId,
              ));
      if (!mounted) return;
      setState(() {
        _pages = groupNotePages(resources);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = errorText(error);
        _loading = false;
      });
    }
  }

  /// 把分享的笔记导出成 PDF。
  ///
  /// 分享接口只给已上传的页面资源（截图），没有本机的 `snapshot.bin` 与
  /// `page_mdb`，所以这里按页下载截图后直接用 [CloudNotePdfExporter] 的
  /// 位图页排版；和本人笔记的「导出 PDF」入口用同一个导出器、同一套字体。
  Future<void> _exportPdf() async {
    if (_exporting) return;
    final pages = _pages
        .where((page) => (page.screenshotUrl ?? '').isNotEmpty)
        .toList();
    if (pages.isEmpty) {
      showToast(context, '这份笔记没有可导出的页面');
      return;
    }
    setState(() => _exporting = true);
    try {
      final font = await CloudNoteTextFonts.ensureLoaded();
      final fontData = await CloudNoteTextFonts.fontBytesFor(font);
      if (fontData == null) throw ApiException('缺少导出 PDF 所需的字体');
      final bitmaps = <CloudNotePdfPage>[];
      for (final page in pages) {
        final bytes = await _downloadPage(page.screenshotUrl!);
        if (bytes != null) bitmaps.add(CloudNotePdfPage.bitmap(bytes));
      }
      if (bitmaps.isEmpty) throw ApiException('页面图片下载失败');
      final data = await CloudNotePdfExporter.build(
        pages: bitmaps,
        textFont: font,
        fontData: fontData,
      );
      final name = widget.fileName.isEmpty ? '分享的笔记' : widget.fileName;
      final path = await FileSaver.save('$name.pdf', data);
      if (!mounted) return;
      showToast(context, path == null ? '已取消保存' : '已保存：$path');
    } catch (error) {
      if (!mounted) return;
      showToast(context, errorText(error));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<Uint8List?> _downloadPage(String url) async {
    final response = await Dio().get<List<int>>(
      imageDisplayUrl(absoluteOssUrl(url)),
      options: Options(
        responseType: ResponseType.bytes,
        validateStatus: (_) => true,
      ),
    );
    final data = response.data;
    if (data == null || data.isEmpty) return null;
    return Uint8List.fromList(data);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(
          widget.fileName.isEmpty ? '分享的笔记' : widget.fileName,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '导出 PDF',
            onPressed: _loading || _exporting ? null : _exportPdf,
            icon: _exporting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(text: '正在加载分享的笔记…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    if (_pages.isEmpty) {
      return const EmptyView(
        icon: Icons.auto_stories_outlined,
        text: '这份笔记还没有页资源',
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            children: [
              Text(
                '共 ${_pages.length} 页',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Spacer(),
              Chip(label: Text('${_index + 1} / ${_pages.length}')),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (value) => setState(() => _index = value),
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.all(12),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: _renderer.buildPage(context, _pages[index]),
                  ),
                ),
              ),
              if (_pages.length > 1)
                Positioned(
                  left: 8,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: IconButton.filledTonal(
                      tooltip: '上一页',
                      onPressed: _index > 0 ? _previous : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                  ),
                ),
              if (_pages.length > 1)
                Positioned(
                  right: 8,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: IconButton.filledTonal(
                      tooltip: '下一页',
                      onPressed: _index < _pages.length - 1 ? _next : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  void _previous() {
    _controller.previousPage(
      duration: AppMotion.spatialDefaultDuration,
      curve: AppMotion.spatialDefaultCurve,
    );
  }

  void _next() {
    _controller.nextPage(
      duration: AppMotion.spatialDefaultDuration,
      curve: AppMotion.spatialDefaultCurve,
    );
  }
}
