import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:zy_board_renderer/board_renderer.dart';

import '../../core/network/api_exception.dart';
import '../../core/util/file_saver.dart';
import '../../core/util/urls.dart';
import '../../shared/widgets/common.dart';

/// 「微课」（type 11）播放页。
///
/// 微课不是云笔记页面，而是随身答/画板那套 **sketch 板式录制包**：
/// `page_router.bin` + 页目录（`snapshot.bin`、`router.bin`、
/// `*_command.bin`、`*_matrix.bin`、`*_touch.bin`、`res/image/*`）。
///
/// 所以这里直接交给 `BoardZipViewer`——项目里已有的画板渲染/回放组件
/// （问答里的随身答画板也是它），而不是云笔记的本地页面渲染器：
/// 有录音的微课会按时间轴回放，没有录音的只显示板书快照。
class TeacherShareMicroClassPage extends StatefulWidget {
  const TeacherShareMicroClassPage({
    super.key,
    required this.url,
    this.name = '',
    this.loadBytes,
  });

  /// 微课 zip 地址（可以是相对 OSS 键）。
  final String url;
  final String name;

  /// 可选：替换下载逻辑（测试用）。
  final Future<Uint8List> Function(String url)? loadBytes;

  @override
  State<TeacherShareMicroClassPage> createState() =>
      _TeacherShareMicroClassPageState();
}

class _TeacherShareMicroClassPageState
    extends State<TeacherShareMicroClassPage> {
  late Future<Uint8List> _bytes;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _bytes = _download();
  }

  Future<Uint8List> _download() async {
    if (widget.loadBytes != null) return widget.loadBytes!(widget.url);
    final response = await Dio().get<List<int>>(
      imageDisplayUrl(absoluteOssUrl(widget.url)),
      options: Options(
        responseType: ResponseType.bytes,
        validateStatus: (_) => true,
        receiveTimeout: const Duration(minutes: 2),
      ),
    );
    final data = response.data;
    if (data == null || data.isEmpty) throw ApiException('微课内容为空');
    return Uint8List.fromList(data);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final bytes = await _bytes;
      final path = await FileSaver.save(
        '${widget.name.isEmpty ? '微课' : widget.name}.zip',
        bytes,
      );
      if (!mounted) return;
      showToast(context, path == null ? '已取消保存' : '已保存：$path');
    } catch (error) {
      if (!mounted) return;
      showToast(context, errorText(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(
          widget.name.isEmpty ? '微课' : widget.name,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '保存资源包',
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: FutureBuilder<Uint8List>(
            future: _bytes,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LoadingView(text: '正在加载微课…');
              }
              if (snapshot.hasError || snapshot.data == null) {
                return ErrorView(
                  message: errorText(snapshot.error),
                  onRetry: () => setState(() => _bytes = _download()),
                );
              }
              final bytes = snapshot.data!;
              return BoardZipViewer(
                key: ValueKey('micro-${widget.url}'),
                url: widget.name.isEmpty ? 'micro-class.zip' : widget.name,
                loadBytes: (_) async => bytes,
              );
            },
          ),
        ),
      ),
    );
  }
}
