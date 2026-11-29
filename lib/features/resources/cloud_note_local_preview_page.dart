import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_motion.dart';
import '../../shared/widgets/common.dart';
import 'cloud_note_interactive_view.dart';
import 'cloud_note_local_document.dart';

/// Standalone viewer for the native 中育云笔记 directory format.
///
/// This page deliberately does not route the local data through the network
/// note model or the legacy ZIP/blackboard renderer. It rasterizes the local
/// vector data (`snapshot.bin` + sources) page by page and only falls back to
/// the recorded screenshot when a page cannot be resolved.
class CloudNoteLocalPreviewPage extends StatefulWidget {
  const CloudNoteLocalPreviewPage({super.key, required this.path});

  /// Note root directory, or a single page directory.
  final String path;

  @override
  State<CloudNoteLocalPreviewPage> createState() =>
      _CloudNoteLocalPreviewPageState();
}

class _CloudNoteLocalPreviewPageState extends State<CloudNoteLocalPreviewPage> {
  late Future<CloudNoteLocalDocument> _document;
  final PageController _pageController = PageController();
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _document = _openDocument();
  }

  @override
  void didUpdateWidget(covariant CloudNoteLocalPreviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _index = 0;
      _document = _openDocument();
    }
  }

  Future<CloudNoteLocalDocument> _openDocument() async {
    final document = await CloudNoteLocalDocument.open(widget.path);
    return document;
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('本地云笔记'),
        actions: [
          FutureBuilder<CloudNoteLocalDocument>(
            future: _document,
            builder: (context, snapshot) {
              final count = snapshot.data?.pages.length;
              if (count == null) return const SizedBox.shrink();
              return Center(
                child: Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Text('$count 页'),
                ),
              );
            },
          ),
        ],
      ),
      body: FutureBuilder<CloudNoteLocalDocument>(
        future: _document,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView(text: '正在读取本地云笔记…');
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: '读取失败：${snapshot.error}',
              onRetry: () => setState(() => _document = _openDocument()),
            );
          }
          final document = snapshot.data;
          if (document == null || document.pages.isEmpty) {
            return const EmptyView(
              icon: Icons.note_outlined,
              text: '目录中没有找到 snapshot.bin 或 screenshot.png',
            );
          }
          final pageIndex = _index.clamp(0, document.pages.length - 1);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    Text(
                      '${pageIndex + 1} / ${document.pages.length}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const Spacer(),
                    if (document.pages.length > 1)
                      IconButton(
                        tooltip: '上一页',
                        onPressed: pageIndex == 0
                            ? null
                            : () => _pageController.previousPage(
                                duration: AppMotion.spatialDefaultDuration,
                                curve: AppMotion.spatialDefaultCurve,
                              ),
                        icon: const Icon(Icons.chevron_left),
                      ),
                    if (document.pages.length > 1)
                      IconButton(
                        tooltip: '下一页',
                        onPressed: pageIndex == document.pages.length - 1
                            ? null
                            : () => _pageController.nextPage(
                                duration: AppMotion.spatialDefaultDuration,
                                curve: AppMotion.spatialDefaultCurve,
                              ),
                        icon: const Icon(Icons.chevron_right),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  physics: switch (defaultTargetPlatform) {
                    TargetPlatform.windows ||
                    TargetPlatform.linux ||
                    TargetPlatform.macOS =>
                      const NeverScrollableScrollPhysics(),
                    _ => null,
                  },
                  itemCount: document.pages.length,
                  onPageChanged: (value) => setState(() => _index = value),
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: _CloudNoteLocalPageView(page: document.pages[index]),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CloudNoteLocalPageView extends StatelessWidget {
  const _CloudNoteLocalPageView({required this.page});

  final CloudNoteLocalPage page;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: CloudNoteInteractivePageView(page: page),
    );
  }
}
