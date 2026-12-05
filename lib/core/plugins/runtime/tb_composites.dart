import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:zy_board_renderer/board_renderer.dart';

import '../../../shared/widgets/content_html_view.dart';
import '../../../features/study/pdf_viewer_page.dart';
import '../../../features/study/pptx_viewer_page.dart';
import '../../../features/resources/note_detail_page.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// zip 画板渲染（只读/回放），复用 zy_board_renderer 的 BoardZipViewer。
class TbBoardView extends StatefulWidget {
  const TbBoardView({super.key, required this.url});

  final String url;

  @override
  State<TbBoardView> createState() => _TbBoardViewState();
}

class _TbBoardViewState extends State<TbBoardView> {
  Future<Uint8List> _load(String url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode >= 400) {
        throw HttpException('HTTP ${response.statusCode}', uri: Uri.parse(url));
      }
      return consolidateHttpClientResponseBytes(response);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BoardZipViewer(url: widget.url, loadBytes: _load);
  }
}

/// 视频播放，复用 media_kit。
class TbVideoPlayer extends StatefulWidget {
  const TbVideoPlayer({
    super.key,
    required this.url,
    this.autoPlay = false,
    this.loop = false,
  });

  final String url;
  final bool autoPlay;
  final bool loop;

  @override
  State<TbVideoPlayer> createState() => _TbVideoPlayerState();
}

class _TbVideoPlayerState extends State<TbVideoPlayer> {
  late final Player _player;
  late final VideoController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _controller = VideoController(_player);
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      await _player.open(Media(widget.url), play: widget.autoPlay);
      await _player.setPlaylistMode(
        widget.loop ? PlaylistMode.single : PlaylistMode.none,
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Center(child: Text('视频播放失败：$_error')),
        ),
      );
    }
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Video(controller: _controller),
    );
  }
}

/// HTML 渲染，复用宿主 ContentHtmlView。
class TbHtmlView extends StatelessWidget {
  const TbHtmlView({super.key, required this.html, this.baseUrl});

  final String html;
  final String? baseUrl;

  @override
  Widget build(BuildContext context) {
    return ContentHtmlView(
      html: html,
      baseUrl: baseUrl ?? 'https://hagateway.zykj.org/',
      autoHeight: true,
    );
  }
}

/// 尚未接入的复合组件占位。
class TbCompositePlaceholder extends StatelessWidget {
  const TbCompositePlaceholder({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text('$label（宿主组件待接入）'),
    );
  }
}

class TbPdfView extends StatelessWidget {
  const TbPdfView({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => PdfDocumentView(url: url);
}

class TbPptxView extends StatelessWidget {
  const TbPptxView({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => PptxDocumentView(url: url);
}

class TbWebView extends StatelessWidget {
  const TbWebView({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(url)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
      ),
    );
  }
}

class TbNoteView extends StatelessWidget {
  const TbNoteView({super.key, required this.fileId, this.fileName = ''});

  final String fileId;
  final String fileName;

  @override
  Widget build(BuildContext context) {
    return NoteDetailPage(fileId: fileId, fileName: fileName);
  }
}
