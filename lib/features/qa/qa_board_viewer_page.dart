import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:zy_board_renderer/board_renderer.dart';

/// 本地画板 ZIP 的只读预览页（复用问答里同一套画板渲染/回放）。
class QaBoardViewerPage extends StatelessWidget {
  const QaBoardViewerPage({
    super.key,
    required this.title,
    required this.bytes,
  });

  final String title;
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(title),
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: BoardZipViewer(
            url: 'local-board.zip',
            loadBytes: (_) async => bytes,
          ),
        ),
      ),
    );
  }
}
