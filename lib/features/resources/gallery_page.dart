import 'dart:io';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/api_exception.dart';
import '../../core/plugins/plugin_manager.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/storage/image_cache_manager.dart';
import '../../core/util/feature_access.dart';
import '../../core/util/formatters.dart';
import '../../core/util/urls.dart';
import '../../core/watermark/watermark_service.dart';
import '../../data/api/oss_api.dart';
import '../../data/api/picture_api.dart';
import '../../data/models/picture.dart';
import '../../shared/widgets/app_actions.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/fab_menu.dart';
import '../../shared/widgets/image_preview.dart';
import '../../shared/widgets/plugin_actions.dart';
import '../../shared/widgets/tb_progress.dart';
import 'picture_detail_page.dart';

/// 图库（网格 + 大图查看）
class GalleryTab extends StatefulWidget {
  const GalleryTab({super.key, this.recycle = false});

  final bool recycle;

  @override
  State<GalleryTab> createState() => GalleryTabState();
}

class GalleryTabState extends State<GalleryTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _controller = ScrollController();

  final List<PictureItem> _items = <PictureItem>[];
  bool _loading = false;
  bool _loadingMore = false;
  bool _uploading = false;
  String? _error;
  bool _hasMore = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    reload();
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_controller.position.pixels >=
        _controller.position.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  Future<void> reload() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await PictureApi.getPictures(
        recycle: widget.recycle,
        skip: 0,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _hasMore = _items.length < page.total && page.items.isNotEmpty;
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

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await PictureApi.getPictures(
        recycle: widget.recycle,
        skip: _items.length,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _hasMore = page.items.isNotEmpty && _items.length < page.total;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const LoadingView(text: '正在加载图库…');
    if (_error != null) return ErrorView(message: _error!, onRetry: reload);
    if (_items.isEmpty) {
      return Stack(
        children: [
          EmptyView(
            icon: Icons.photo_library_outlined,
            text: widget.recycle ? '回收站是空的' : '图库里还没有图片',
          ),
          if (!widget.recycle) _buildFabMenu(),
        ],
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1200
        ? 6
        : (width >= 900 ? 5 : (width >= 600 ? 4 : 3));

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: reload,
          child: GridView.builder(
            controller: _controller,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            physics: const AlwaysScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1,
            ),
            itemCount: _items.length + (_loadingMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= _items.length) {
                return const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              }
              final item = _items[index];
              return _GalleryTile(
                item: item,
                recycle: widget.recycle,
                onTap: () => showImagePreview(
                  context,
                  url: item.picture,
                  name: item.name,
                ),
                onMore: (position) =>
                    _showActions(item, index: index, anchor: position),
              );
            },
          ),
        ),
        if (!widget.recycle) _buildFabMenu(),
      ],
    );
  }

  Widget _buildFabMenu() {
    return Positioned.fill(
      child: ListenableBuilder(
        listenable: PluginManager.instance,
        builder: (context, _) {
          final actions = PluginManager.instance.actionsFor(
            PluginPositions.galleryAdd,
          );
          final pageContext = {
            'posId': PluginPositions.galleryAdd,
            'recycle': widget.recycle,
            'pictureCount': _items.length,
          };
          final items = <FabMenuItem>[
            if (FeatureAccess.canSeeOwnerOnlyFeatures)
              FabMenuItem(
                label: '上传图片',
                icon: Icons.add_photo_alternate_outlined,
                enabled: !_uploading,
                onSelected: _chooseUploadSource,
              ),
            for (final action in actions)
              FabMenuItem(
                label: action.action.label,
                icon: pluginIcon(action.action.icon),
                onSelected: () =>
                    openPluginAction(context, action, pageContext),
              ),
          ];
          if (items.isEmpty) return const SizedBox.shrink();
          return FabMenu(
            tooltip: '图库操作',
            heroTag: widget.recycle
                ? 'gallery-recycle-menu'
                : 'gallery-add-menu',
            items: items,
          );
        },
      ),
    );
  }

  void _openViewer(int index) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PictureDetailPage(items: _items, initialIndex: index),
      ),
    );
  }

  Future<void> _chooseUploadSource() async {
    // 桌面端和其它桌面界面一致：直接打开文件选择，不弹移动端底部抽屉。
    // 平板横屏虽然也超过桌面断点，但它是触摸设备（还有相机），仍走移动端抽屉。
    if (!context.isTouchPlatform && context.isDesktopLayout) {
      await _upload();
      return;
    }
    final source = await showModalBottomSheet<_GalleryUploadSource>(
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
              onTap: () =>
                  Navigator.of(sheetContext).pop(_GalleryUploadSource.gallery),
            ),
            if (Platform.isAndroid || Platform.isIOS)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('拍照'),
                onTap: () =>
                    Navigator.of(sheetContext).pop(_GalleryUploadSource.camera),
              ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    if (source == _GalleryUploadSource.camera) {
      await _capture();
    } else {
      await _upload();
    }
  }

  Future<void> _capture() async {
    if (_uploading) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 88,
      maxWidth: 2000,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) return;
    await _uploadBatch([
      (bytes: bytes, name: picked.name.isEmpty ? 'gallery.jpg' : picked.name),
    ]);
  }

  /// 从相册/文件选择上传（复刻 PictureView.beforeUpload）。
  Future<void> _upload() async {
    if (_uploading) return;
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final files = <({Uint8List bytes, String name})>[];
    for (final file in picked.files) {
      var bytes = file.bytes;
      if (bytes == null && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (bytes == null || bytes.isEmpty) continue;
      files.add((bytes: bytes, name: file.name));
    }
    await _uploadBatch(files);
  }

  Future<void> _uploadBatch(
    List<({Uint8List bytes, String name})> files,
  ) async {
    if (files.isEmpty) {
      showToast(context, '没有可上传的图片');
      return;
    }
    setState(() => _uploading = true);
    final totalBytes = files.fold<int>(
      0,
      (sum, file) => sum + file.bytes.length,
    );
    final progress = ValueNotifier<(double, int, int)>((0, 0, 0));
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: ValueListenableBuilder<(double, int, int)>(
            valueListenable: progress,
            builder: (context, value, _) {
              final count =
                  '第 ${(value.$2 + 1).clamp(1, files.length)}/${files.length} 张';
              return TbProgressView(
                label: '正在上传图片',
                value: value.$1 <= 0 ? null : value.$1,
                detail: value.$3 <= 0
                    ? count
                    : '$count · ${formatFileSize(value.$3)}/'
                          '${formatFileSize(totalBytes)}',
              );
            },
          ),
        ),
      ),
    );
    var uploaded = 0;
    var uploadedBytes = 0;
    try {
      for (var index = 0; index < files.length; index++) {
        final file = files[index];
        progress.value = (
          totalBytes == 0 ? 0 : uploadedBytes / totalBytes,
          index,
          uploadedBytes,
        );
        await _uploadOne(
          file.bytes,
          file.name,
          onProgress: (sent, total) {
            if (!mounted) return;
            // 水印重编码后字节数会变，这里统一按「原始大小 × 本文件进度」
            // 折算，保证总进度单调、不会来回跳。
            final fraction = total <= 0 ? 0.0 : (sent / total).clamp(0.0, 1.0);
            final currentBytes = (fraction * file.bytes.length).round();
            final overall = totalBytes == 0
                ? 0.0
                : (uploadedBytes + currentBytes) / totalBytes;
            progress.value = (
              overall.clamp(0.0, 1.0),
              index,
              uploadedBytes + currentBytes,
            );
          },
        );
        uploaded++;
        uploadedBytes += file.bytes.length;
        progress.value = (
          totalBytes == 0 ? 0 : uploadedBytes / totalBytes,
          index + 1,
          uploadedBytes,
        );
      }
      if (!mounted) return;
      // 让圆环把最后一段缓动走完再关，避免「还没到 100% 就消失」。
      progress.value = (1, files.length, totalBytes);
      await Future<void>.delayed(const Duration(milliseconds: 260));
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      showToast(context, '已上传 $uploaded 张');
      await reload();
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      showToast(context, errorText(e));
    } finally {
      progress.dispose();
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// OSS note_v2 → 非空 nonce → 登记图库。
  ///
  /// 上传前先打隐藏水印（学校 + 用户 + 时间），格式随源图：PNG 保持 PNG，
  /// 其余转 JPEG；动图与过小的图按原文件上传。
  Future<void> _uploadOne(
    Uint8List bytes,
    String name, {
    void Function(int sent, int total)? onProgress,
  }) async {
    final userId = await OssApi.fetchUserId();
    final stamped = await WatermarkService.stampImage(
      bytes,
      fileName: name,
      userId: userId,
    );
    final uploadName = _withExtension(name, stamped.extension);
    final url = await OssApi.uploadBytes(
      bytes: stamped.bytes,
      fileName: uploadName,
      userId: userId,
      fc: 'note_v2',
      mime: stamped.mime,
      onProgress: onProgress,
    );
    final segments = Uri.parse(url).pathSegments;
    final nonce = segments.length >= 2 ? segments[segments.length - 2] : '';
    await PictureApi.addPicture(
      url,
      nonce,
      formatFileSize(stamped.bytes.length),
    );
  }

  /// 把文件名的扩展名换成水印输出的格式。
  String _withExtension(String name, String extension) {
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    return '$base.$extension';
  }

  Future<void> _showActions(
    PictureItem item, {
    required int index,
    Offset? anchor,
  }) async {
    final action = await showAppActions(
      context,
      title: item.name.isEmpty ? '图片操作' : item.name,
      anchor: anchor,
      actions: [
        AppAction(value: 'detail', label: '查看详情', icon: Icons.info_outline),
        AppAction(
          value: 'delete',
          label: widget.recycle ? '彻底删除' : '移入回收站',
          icon: widget.recycle
              ? Icons.delete_forever_outlined
              : Icons.delete_outline,
          danger: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    if (action == 'detail') {
      _openViewer(index);
      return;
    }
    if (action != 'delete') return;
    final ok = await confirmDialog(
      context,
      title: widget.recycle ? '彻底删除' : '移入回收站',
      content: widget.recycle ? '删除后无法恢复，确定继续？' : '将「${item.name}」移入图库回收站？',
      confirmText: widget.recycle ? '删除' : '移入',
      danger: true,
    );
    if (!ok) return;
    try {
      if (widget.recycle) {
        await PictureApi.deletePermanently([item.id]);
      } else {
        await PictureApi.moveToRecycleBin([item.id]);
      }
      if (!mounted) return;
      showToast(context, widget.recycle ? '已删除' : '已移入回收站');
      reload();
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    }
  }
}

String galleryImageUrl(String picture) {
  return imageDisplayUrl(absoluteOssUrl(picture));
}

class _GalleryTile extends StatelessWidget {
  const _GalleryTile({
    required this.item,
    required this.recycle,
    required this.onTap,
    required this.onMore,
  });

  final PictureItem item;
  final bool recycle;
  final VoidCallback onTap;

  /// 移动端长按 / 桌面端右键
  final void Function(Offset? position) onMore;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // 长按和右键同时保留：平板横屏宽度会超过桌面断点，但同样没有右键，
      // 所以不能按 isDesktopLayout 关掉长按（那样长按会完全没有反应）。
      onSecondaryTapDown: (details) => onMore(details.globalPosition),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: () => onMore(null),
          child: GridTile(
            footer: GridTileBar(
              title: Text(
                item.name.isEmpty ? item.sizeText : item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            child: CachedNetworkImage(
              imageUrl: galleryImageUrl(item.picture),
              cacheManager: ZyImageCacheManager.instance,
              fit: BoxFit.cover,
              placeholder: (_, __) =>
                  const Center(child: CircularProgressIndicator()),
              errorWidget: (_, __, ___) =>
                  const Icon(Icons.broken_image_outlined),
            ),
          ),
        ),
      ),
    );
  }
}

enum _GalleryUploadSource { gallery, camera }
