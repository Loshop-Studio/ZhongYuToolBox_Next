import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/util/urls.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/plugin_actions.dart';
import 'attachment_opener.dart';
import 'pdf_viewer_page.dart';
import 'pptx_viewer_page.dart';
import 'video_player_page.dart';

/// 附件查看器（kind = video / pdf / pptx / image / 其它）
///
/// 全部走 App 内实现，且右上角都能下载：
/// - pdf  → PDFium 渲染 + 下载
/// - pptx → WebView + 内置 pptx 渲染引擎
/// - video → media_kit 原生播放 + 下载
/// - image → 原生图片 + 手势缩放 + 下载
/// - 其它   → 文件信息页，提供显式「下载文件」按钮
class LessonViewerPage extends StatefulWidget {
  const LessonViewerPage({
    super.key,
    required this.kind,
    required this.url,
    required this.name,
  });

  final String kind;
  final String url;
  final String name;

  @override
  State<LessonViewerPage> createState() => _LessonViewerPageState();
}

class _LessonViewerPageState extends State<LessonViewerPage> {
  bool _downloading = false;

  String get _displayUrl => imageDisplayUrl(absoluteOssUrl(widget.url));

  bool get _isVideo => widget.kind == 'video';
  bool get _isPdf => widget.kind == 'pdf';

  bool get _isPptx {
    if (widget.kind == 'ppt' || widget.kind == 'pptx') return true;
    final path = _path;
    return path.endsWith('.ppt') || path.endsWith('.pptx');
  }

  bool get _isImage {
    if (widget.kind == 'image') return true;
    final path = _path;
    return path.endsWith('.png') ||
        path.endsWith('.jpg') ||
        path.endsWith('.jpeg') ||
        path.endsWith('.gif') ||
        path.endsWith('.webp') ||
        path.endsWith('.bmp');
  }

  String get _path => Uri.tryParse(widget.url)?.path.toLowerCase() ?? '';

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final path = await downloadAttachment(widget.url, widget.name);
      if (!mounted) return;
      showToast(context, path == null ? '已取消保存' : '已保存：$path');
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  String get _title {
    if (widget.name.isNotEmpty) return widget.name;
    if (_isVideo) return '视频';
    if (_isPdf) return 'PDF';
    if (_isPptx) return 'PPT';
    return '附件';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(_title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: '下载',
            onPressed: _downloading ? null : _download,
            icon: _downloading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
          PluginActionButton(
            posId: PluginPositions.columnAttachmentDetail,
            pageContext: {
              'posId': PluginPositions.columnAttachmentDetail,
              'kind': widget.kind,
              'url': widget.url,
              'displayUrl': _displayUrl,
              'name': widget.name,
            },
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
    if (_isPdf) return PdfDocumentView(url: widget.url);
    if (_isPptx) return PptxDocumentView(url: widget.url);
    if (_isVideo) return NativeVideoView(url: widget.url, title: widget.name);
    if (_isImage) return _buildImageView();
    return _UnknownAttachmentView(
      url: widget.url,
      name: widget.name,
      downloading: _downloading,
      onDownload: _download,
    );
  }

  Widget _buildImageView() {
    return InteractiveViewer(
      maxScale: 4,
      minScale: 0.5,
      child: Center(
        child: CachedNetworkImage(
          imageUrl: _displayUrl,
          fit: BoxFit.contain,
          placeholder: (_, _) =>
              const Center(child: CircularProgressIndicator()),
          errorWidget: (_, _, _) => const Text('图片加载失败'),
        ),
      ),
    );
  }
}

/// 未知文件类型的兜底页：不再自动跳浏览器，先展示文件信息并让用户明确点「下载文件」。
class _UnknownAttachmentView extends StatelessWidget {
  const _UnknownAttachmentView({
    required this.url,
    required this.name,
    required this.downloading,
    required this.onDownload,
  });

  final String url;
  final String name;
  final bool downloading;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final displayName = name.trim().isEmpty ? _fileNameOf(url) : name.trim();
    final nameExtension = _extensionOf(displayName);
    final extension = nameExtension.isNotEmpty
        ? nameExtension
        : _extensionOf(url);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 92,
                height: 92,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _iconForExtension(extension),
                  size: 44,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                displayName,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                extension.isEmpty ? '未知格式' : extension.toUpperCase(),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '该文件暂不支持在线预览，下载后可用本地应用打开。',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: downloading ? null : onDownload,
                  icon: downloading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_outlined),
                  label: Text(downloading ? '正在下载…' : '下载文件'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _fileNameOf(String value) {
    final segments = Uri.tryParse(value)?.pathSegments ?? const <String>[];
    return segments.isEmpty ? '附件' : segments.last;
  }

  static String _extensionOf(String value) {
    final path = Uri.tryParse(value)?.path ?? value;
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return '';
    final extension = path.substring(dot + 1).toLowerCase();
    return extension.contains('/') ? '' : extension;
  }

  static IconData _iconForExtension(String extension) {
    if (extension == 'doc' || extension == 'docx') {
      return Icons.description_outlined;
    }
    if (extension == 'xls' || extension == 'xlsx' || extension == 'csv') {
      return Icons.table_chart_outlined;
    }
    if (extension == 'zip' ||
        extension == 'rar' ||
        extension == '7z' ||
        extension == 'tar' ||
        extension == 'gz') {
      return Icons.folder_zip_outlined;
    }
    if (extension == 'txt' ||
        extension == 'md' ||
        extension == 'json' ||
        extension == 'xml') {
      return Icons.text_snippet_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }
}
