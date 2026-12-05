import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network/api_exception.dart';
import '../../core/storage/image_cache_manager.dart';
import '../../core/util/file_saver.dart';
import '../../core/util/urls.dart';
import 'common.dart';

/// 通用图片预览：灰色遮罩 + 手势/Ctrl+滚轮缩放 + 左上关闭 + 右上下载。
///
/// 所有内容图片（头像、课程封面、应用图标除外）统一走这里，
/// WebView 里的 `<img>` 也通过 [showImagePreview] 打开同一个界面。
Future<void> showImagePreview(
  BuildContext context, {
  required String url,
  String name = '',
  Uint8List? bytes,
  String overlayUrl = '',
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭图片预览',
    barrierColor: const Color(0xD9363636),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (_, _, _) => ImagePreviewOverlay(
      url: url,
      name: name,
      bytes: bytes,
      overlayUrl: overlayUrl,
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(opacity: animation, child: child);
    },
  );
}

class ImagePreviewOverlay extends StatefulWidget {
  const ImagePreviewOverlay({
    super.key,
    required this.url,
    this.name = '',
    this.bytes,
    this.overlayUrl = '',
  });

  /// 原始地址：可以是 OSS 相对路径、完整 http(s) 地址或 data:image/...。
  final String url;

  /// 下载时使用的文件名，留空则从地址推断。
  final String name;

  /// 本地图片（截图、剪贴板）优先于 [url]。
  final Uint8List? bytes;

  /// 批改 PNG 等叠加层：按底图尺寸原样叠在上面一起预览。
  final String overlayUrl;

  @override
  State<ImagePreviewOverlay> createState() => _ImagePreviewOverlayState();
}

class _ImagePreviewOverlayState extends State<ImagePreviewOverlay> {
  static const double _minScale = 0.5;
  static const double _maxScale = 8;

  final TransformationController _transform = TransformationController();
  bool _saving = false;
  late final Uint8List? _bytes;
  late final String _displayUrl;
  late final String _overlayUrl;
  late final String _name;

  @override
  void initState() {
    super.initState();
    final raw = widget.url.trim();
    final isData = raw.startsWith('data:');
    _bytes = widget.bytes ?? (isData ? _decodeDataUri(raw) : null);
    _displayUrl = _bytes != null || isData || raw.startsWith('blob:')
        ? ''
        : imageDisplayUrl(absoluteOssUrl(raw));
    final overlayRaw = widget.overlayUrl.trim();
    _overlayUrl = overlayRaw.isEmpty
        ? ''
        : imageDisplayUrl(absoluteOssUrl(overlayRaw));
    _name = _saveName(widget.name, raw);
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  bool get _canDownload => _bytes != null || _displayUrl.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _close,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  onPointerSignal: _onPointerSignal,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: InteractiveViewer(
                      transformationController: _transform,
                      minScale: _minScale,
                      maxScale: _maxScale,
                      boundaryMargin: const EdgeInsets.all(80),
                      clipBehavior: Clip.none,
                      child: SizedBox.expand(child: _buildImage()),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: padding.left + 8,
                top: padding.top + 8,
                child: _roundButton(
                  tooltip: '关闭',
                  onPressed: _close,
                  icon: const Icon(Icons.close),
                ),
              ),
              Positioned(
                right: padding.right + 8,
                top: padding.top + 8,
                child: _roundButton(
                  tooltip: '下载',
                  onPressed: _saving || !_canDownload ? null : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.download_outlined),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImage() {
    final bytes = _bytes;
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => _errorView('图片解码失败'),
      );
    }
    if (_displayUrl.isEmpty) return _errorView('图片地址不可用');
    if (_overlayUrl.isEmpty) {
      return CachedNetworkImage(
        imageUrl: _displayUrl,
        cacheManager: ZyImageCacheManager.instance,
        fit: BoxFit.contain,
        placeholder: (_, _) =>
            const Center(child: CircularProgressIndicator(color: Colors.white)),
        errorWidget: (_, _, _) => _errorView('图片加载失败'),
      );
    }

    // 带批改层：先按答案图的原始比例排好 Stack，再整体缩放到屏幕，
    // 这样批改 PNG 和答案图在预览里仍然严丝合缝。
    return FittedBox(
      fit: BoxFit.contain,
      child: Stack(
        children: [
          CachedNetworkImage(
            imageUrl: _displayUrl,
            cacheManager: ZyImageCacheManager.instance,
            fit: BoxFit.contain,
            placeholder: (_, _) => const SizedBox(
              width: 320,
              height: 240,
              child: Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
            errorWidget: (_, _, _) =>
                SizedBox(width: 320, height: 240, child: _errorView('图片加载失败')),
          ),
          Positioned.fill(
            child: CachedNetworkImage(
              imageUrl: _overlayUrl,
              cacheManager: ZyImageCacheManager.instance,
              fit: BoxFit.fill,
              placeholder: (_, _) => const SizedBox.shrink(),
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorView(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.broken_image_outlined,
            color: Colors.white70,
            size: 42,
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _roundButton({
    required String tooltip,
    required VoidCallback? onPressed,
    required Widget icon,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: 0.38),
        foregroundColor: Colors.white,
        disabledBackgroundColor: Colors.black.withValues(alpha: 0.22),
        disabledForegroundColor: Colors.white70,
        minimumSize: const Size.square(44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: icon,
    );
  }

  void _close() {
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    final pressed =
        keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight) ||
        keys.contains(LogicalKeyboardKey.metaLeft) ||
        keys.contains(LogicalKeyboardKey.metaRight);
    if (!pressed || event.scrollDelta.dy == 0) return;
    _zoomAt(event.localPosition, event.scrollDelta.dy < 0 ? 1.12 : 1 / 1.12);
  }

  /// 以鼠标位置为中心缩放，避免缩放时图片跳走。
  void _zoomAt(Offset focal, double factor) {
    final current = _transform.value.getMaxScaleOnAxis();
    final next = (current * factor).clamp(_minScale, _maxScale);
    if ((next - current).abs() < 0.001) return;
    final zoom = Matrix4.identity()
      ..translateByDouble(focal.dx, focal.dy, 0, 1)
      ..scaleByDouble(next / current, next / current, 1, 1)
      ..translateByDouble(-focal.dx, -focal.dy, 0, 1);
    _transform.value = zoom * _transform.value;
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final data = _bytes ?? await _downloadBytes();
      final path = await FileSaver.save(_name, data);
      if (!mounted) return;
      showToast(context, path == null ? '已取消保存' : '已保存：$path');
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<Uint8List> _downloadBytes() async {
    if (_displayUrl.isEmpty) throw ApiException('图片地址不可用');
    final response = await Dio().get<List<int>>(
      _displayUrl,
      options: Options(
        responseType: ResponseType.bytes,
        validateStatus: (_) => true,
      ),
    );
    final status = response.statusCode ?? 0;
    if (status >= 400) {
      throw ApiException('图片下载失败（HTTP $status）');
    }
    final data = response.data;
    if (data == null || data.isEmpty) throw ApiException('图片内容为空');
    return Uint8List.fromList(data);
  }

  static Uint8List? _decodeDataUri(String value) {
    final comma = value.indexOf(',');
    if (comma < 0) return null;
    final meta = value.substring(5, comma).toLowerCase();
    final payload = value.substring(comma + 1);
    try {
      if (meta.contains(';base64')) {
        return base64Decode(payload.replaceAll(RegExp(r'\s'), ''));
      }
      return Uint8List.fromList(utf8.encode(Uri.decodeComponent(payload)));
    } catch (_) {
      return null;
    }
  }

  static String _saveName(String name, String url) {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) {
      if (trimmed.contains('.')) return trimmed;
      final extension = _extensionOf(url);
      return '$trimmed.${extension.isEmpty ? 'png' : extension}';
    }
    if (url.startsWith('data:')) {
      final comma = url.indexOf(',');
      final meta = url
          .substring(5, comma < 0 ? url.length : comma)
          .toLowerCase();
      if (meta.contains('jpeg') || meta.contains('jpg')) return 'image.jpg';
      if (meta.contains('webp')) return 'image.webp';
      if (meta.contains('gif')) return 'image.gif';
      return 'image.png';
    }
    final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
    if (segments.isEmpty || segments.last.isEmpty) return 'image.png';
    final last = segments.last;
    if (last.contains('.')) return last;
    final extension = _extensionOf(url);
    return '$last.${extension.isEmpty ? 'png' : extension}';
  }

  static String _extensionOf(String url) {
    if (url.startsWith('data:')) {
      final comma = url.indexOf(',');
      final meta = comma < 0 ? url : url.substring(0, comma);
      if (meta.contains('jpeg') || meta.contains('jpg')) return 'jpg';
      if (meta.contains('webp')) return 'webp';
      if (meta.contains('gif')) return 'gif';
      return 'png';
    }
    final path = Uri.tryParse(url)?.path ?? '';
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return '';
    return path.substring(dot + 1).toLowerCase();
  }
}
