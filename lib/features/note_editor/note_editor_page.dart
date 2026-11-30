import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/lifecycle/app_exit.dart';
import '../../core/util/file_saver.dart';
import '../resources/cloud_note_local_preview_page.dart';
import 'mdb/note_mdb_exporter.dart';
import 'mdb/note_mdb_importer.dart';
import '../resources/note_cloud_upload_service.dart';
import 'note_editor_canvas.dart';
import 'note_editor_controller.dart';
import 'note_editor_models.dart';
import 'note_editor_painter.dart';

/// Full-screen note editor modelled after the 中育云笔记 app: left tool rail,
/// floating tool panels, page navigation at the top and a right page drawer.
class NoteEditorPage extends StatefulWidget {
  const NoteEditorPage({
    super.key,
    this.notePath,
    this.noteName,
    this.parentId = '0',
    this.initialFileId,
  });

  /// Existing note directory to load; null starts a blank document.
  final String? notePath;

  /// When set, saving also offers to publish the note to the cloud.
  final String? noteName;
  final String parentId;

  /// Pre-generated cloud file id for a brand-new note.
  final String? initialFileId;

  @override
  State<NoteEditorPage> createState() => _NoteEditorPageState();
}

class _NoteEditorPageState extends State<NoteEditorPage> {
  final NoteEditorController _controller = NoteEditorController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<NoteEditorCanvasState> _canvasKey =
      GlobalKey<NoteEditorCanvasState>();
  String? _savedFileId;
  bool _saving = false;
  bool _uploading = false;
  String? _lastNotePath;
  bool _loading = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _savedFileId = widget.initialFileId;
    // 托盘退出时别把正在保存（含上传云端）的笔记截断。
    AppExitCoordinator.instance.register(_flushBeforeExit);
    final path = widget.notePath;
    if (path != null && path.isNotEmpty) {
      _loadExisting(path);
    }
  }

  Future<void> _loadExisting(String path) async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final pages = await NoteMdbImporter.load(path);
      if (!mounted) return;
      _savedFileId = _fileIdFromNotePath(path) ?? widget.initialFileId;
      _controller.replacePages(pages);
    } catch (error) {
      if (!mounted) return;
      _loadError = '$error';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    AppExitCoordinator.instance.unregister(_flushBeforeExit);
    _controller.dispose();
    super.dispose();
  }

  /// 退出前等在进行中的保存/上传结束；协调器有 900ms 超时兜底。
  Future<void> _flushBeforeExit() async {
    while (_saving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  static String? _fileIdFromNotePath(String path) {
    final parts = path.split(RegExp(r'[\\/]'));
    final noteIndex = parts.lastIndexOf('note');
    if (noteIndex < 0 || noteIndex + 1 >= parts.length) return null;
    final value = parts[noteIndex + 1];
    return value.isEmpty ? null : value;
  }

  Future<void> _pickText(Offset at) async {
    final text = await showDialog<String>(
      context: context,
      builder: (context) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('插入文字'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: '输入文字内容',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(controller.text),
              child: const Text('插入'),
            ),
          ],
        );
      },
    );
    if (text != null && text.trim().isNotEmpty) {
      _controller.addText(text, at);
    }
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null) return;
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    _controller.addImage(bytes, frame.image);
    _controller.setTool(NoteTool.select);
  }

  Future<void> _saveMdb() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final result = await NoteMdbExporter.save(
        pages: _controller.pages,
        fileId: _savedFileId,
      );
      _savedFileId = result.fileId;
      _lastNotePath = result.notePath;
      if (!mounted) return;
      if (widget.noteName != null) {
        await _uploadToCloud();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已保存 ${result.pageCount} 页到 ${result.notePath}'),
          action: SnackBarAction(
            label: '打开',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      CloudNoteLocalPreviewPage(path: result.notePath),
                ),
              );
            },
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('保存失败：$error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _uploadToCloud() async {
    if (_uploading) return false;
    final name = widget.noteName;
    final path = _lastNotePath ?? widget.notePath;
    if (name == null || name.isEmpty || path == null) return false;
    _uploading = true;
    final progress = ValueNotifier<(int, String)>((0, '准备上传…'));
    BuildContext? dialogContext;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) {
          dialogContext = context;
          return AlertDialog(
            title: const Text('上传到云端'),
            content: ValueListenableBuilder<(int, String)>(
              valueListenable: progress,
              builder: (context, value, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(value: value.$1 / 100),
                  const SizedBox(height: 12),
                  Text(value.$2),
                ],
              ),
            ),
          );
        },
      ),
    );
    try {
      await NoteCloudUploadService.upload(
        notePath: path,
        noteName: name,
        parentId: widget.parentId,
        onProgress: (percent, text) => progress.value = (percent, text),
      );
      if (!mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已保存并上传「${name}」'),
          action: SnackBarAction(
            label: '打开',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CloudNoteLocalPreviewPage(path: path),
                ),
              );
            },
          ),
        ),
      );
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('本地已保存，上传失败：$error')));
      }
      return false;
    } finally {
      final currentDialogContext = dialogContext;
      if (currentDialogContext != null && currentDialogContext.mounted) {
        Navigator.of(currentDialogContext).pop();
      }
      progress.dispose();
      _uploading = false;
    }
  }

  Future<void> _exportPng() async {
    final page = _controller.activePage;
    final image = await renderNotePage(page);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) return;
    final path = await FileSaver.save(
      '笔记-第${_controller.activePageIndex + 1}页.png',
      data.buffer.asUint8List(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(path == null ? '已取消导出' : '已导出：$path')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Color(0xFF1E1F22),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_loadError != null) {
      return Scaffold(
        backgroundColor: const Color(0xFF1E1F22),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E1F22),
          foregroundColor: Colors.white,
          title: const Text('打开笔记'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline,
                  color: Color(0xFFFF8A80),
                  size: 44,
                ),
                const SizedBox(height: 12),
                Text(
                  '无法打开笔记：$_loadError',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => _loadExisting(widget.notePath!),
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFF1E1F22),
      endDrawer: _PageDrawer(
        controller: _controller,
        onClose: () => _scaffoldKey.currentState?.closeEndDrawer(),
      ),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Stack(
            children: [
              Positioned.fill(
                child: NoteEditorCanvas(
                  key: _canvasKey,
                  controller: _controller,
                  onRequestText: _pickText,
                  onRequestImage: _pickImage,
                ),
              ),
              Positioned(
                left: 8,
                top: 8,
                child: _CircleButton(
                  icon: Icons.arrow_back,
                  tooltip: '返回',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _PageIndicator(
                    controller: _controller,
                    onOpenPages: () =>
                        _scaffoldKey.currentState?.openEndDrawer(),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: Row(
                  children: [
                    _CircleButton(
                      icon: Icons.undo,
                      tooltip: '撤销',
                      onPressed: _controller.canUndo ? _controller.undo : null,
                    ),
                    const SizedBox(width: 6),
                    _CircleButton(
                      icon: Icons.redo,
                      tooltip: '重做',
                      onPressed: _controller.canRedo ? _controller.redo : null,
                    ),
                    const SizedBox(width: 6),
                    _CircleButton(
                      icon: Icons.photo_library_outlined,
                      tooltip: '页面',
                      onPressed: () =>
                          _scaffoldKey.currentState?.openEndDrawer(),
                    ),
                    const SizedBox(width: 6),
                    if (widget.noteName != null) ...[
                      _CircleButton(
                        icon: _uploading
                            ? Icons.hourglass_top
                            : Icons.cloud_upload_outlined,
                        tooltip: '上传到云端',
                        onPressed: _uploading ? null : _uploadToCloud,
                      ),
                      const SizedBox(width: 6),
                    ],
                    _CircleButton(
                      icon: _saving ? Icons.hourglass_top : Icons.save_outlined,
                      tooltip: '保存到本地笔记（mdb）',
                      onPressed: _saving ? null : _saveMdb,
                    ),
                    const SizedBox(width: 6),
                    _CircleButton(
                      icon: Icons.ios_share,
                      tooltip: '导出当前页 PNG',
                      onPressed: _exportPng,
                    ),
                  ],
                ),
              ),
              if (_controller.selected != null)
                Positioned(
                  top: 66,
                  right: 8,
                  child: _SmallAction(
                    icon: Icons.delete_outline,
                    label: '删除选中',
                    onPressed: _controller.deleteSelected,
                  ),
                ),
              Positioned(
                left: 10,
                top: 0,
                bottom: 0,
                width: 52,
                child: Center(child: _ToolRail(controller: _controller)),
              ),
              Positioned(
                left: 70,
                top: 0,
                bottom: 0,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _ToolPanel(
                    controller: _controller,
                    onPickImage: _pickImage,
                  ),
                ),
              ),
              Positioned(
                right: 10,
                bottom: 12,
                child: Column(
                  children: [
                    _CircleButton(
                      icon: Icons.add,
                      tooltip: '放大',
                      onPressed: () => _canvasKey.currentState?.zoomIn(),
                    ),
                    const SizedBox(height: 6),
                    _CircleButton(
                      icon: Icons.remove,
                      tooltip: '缩小',
                      onPressed: () => _canvasKey.currentState?.zoomOut(),
                    ),
                    const SizedBox(height: 6),
                    _CircleButton(
                      icon: Icons.center_focus_strong,
                      tooltip: '适应页面',
                      onPressed: () => _canvasKey.currentState?.resetZoom(),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xE6FFFFFF),
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(
              icon,
              size: 20,
              color: onPressed == null ? Colors.black26 : Colors.black87,
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: Colors.redAccent),
              const SizedBox(width: 6),
              Text(label, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({required this.controller, required this.onOpenPages});

  final NoteEditorController controller;
  final VoidCallback onOpenPages;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xF2FFFFFF),
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      child: SizedBox(
        height: 36,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              tooltip: '上一页',
              onPressed: controller.activePageIndex > 0
                  ? () =>
                        controller.setActivePage(controller.activePageIndex - 1)
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
            InkWell(
              onTap: onOpenPages,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '${controller.activePageIndex + 1} / ${controller.pages.length}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              tooltip: '下一页',
              onPressed:
                  controller.activePageIndex < controller.pages.length - 1
                  ? () =>
                        controller.setActivePage(controller.activePageIndex + 1)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolRail extends StatelessWidget {
  const _ToolRail({required this.controller});

  final NoteEditorController controller;

  @override
  Widget build(BuildContext context) {
    final tools = <({NoteTool tool, IconData icon, String label})>[
      (tool: NoteTool.touch, icon: Icons.pan_tool_outlined, label: '触摸/缩放'),
      (tool: NoteTool.select, icon: Icons.near_me_outlined, label: '选择'),
      (tool: NoteTool.pen, icon: Icons.edit_outlined, label: '笔'),
      (tool: NoteTool.eraser, icon: Icons.auto_fix_normal, label: '橡皮'),
      (
        tool: NoteTool.insert,
        icon: Icons.add_photo_alternate_outlined,
        label: '插入',
      ),
      (tool: NoteTool.background, icon: Icons.format_color_fill, label: '背景'),
    ];
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in tools)
              _RailButton(
                icon: item.icon,
                label: item.label,
                active: controller.tool == item.tool,
                onPressed: () => controller.setTool(item.tool),
              ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4, horizontal: 8),
              child: Divider(height: 1),
            ),
            _RailButton(
              icon: Icons.delete_outline,
              label: '清空本页',
              active: false,
              onPressed: controller.clearPage,
            ),
          ],
        ),
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Material(
          color: active ? const Color(0xFFE3F0FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onPressed,
            child: SizedBox(
              width: 42,
              height: 42,
              child: Icon(
                icon,
                size: 21,
                color: active ? const Color(0xFF1F6FEB) : Colors.black87,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolPanel extends StatelessWidget {
  const _ToolPanel({required this.controller, required this.onPickImage});

  final NoteEditorController controller;
  final VoidCallback onPickImage;

  @override
  Widget build(BuildContext context) {
    final child = switch (controller.tool) {
      NoteTool.pen => _PenPanel(controller: controller),
      NoteTool.eraser => _EraserPanel(controller: controller),
      NoteTool.insert => _InsertPanel(
        controller: controller,
        onPickImage: onPickImage,
      ),
      NoteTool.background => _BackgroundPanel(controller: controller),
      _ => const SizedBox.shrink(),
    };
    if (child is SizedBox) return child;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      elevation: 0,
      child: Padding(padding: const EdgeInsets.all(6), child: child),
    );
  }
}

class _PenPanel extends StatelessWidget {
  const _PenPanel({required this.controller});

  final NoteEditorController controller;

  @override
  Widget build(BuildContext context) {
    final kinds = <({PenKind kind, IconData icon, String label})>[
      (kind: PenKind.freehand, icon: Icons.gesture, label: '手写'),
      (kind: PenKind.line, icon: Icons.show_chart, label: '直线'),
      (kind: PenKind.dashed, icon: Icons.more_horiz, label: '虚线'),
      (kind: PenKind.highlighter, icon: Icons.brush_outlined, label: '荧光笔'),
    ];
    return SizedBox(
      width: 54,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in kinds)
            _PanelIcon(
              icon: item.icon,
              label: item.label,
              active: controller.penKind == item.kind,
              onPressed: () => controller.setPenKind(item.kind),
            ),
          const _PanelDivider(),
          for (
            var index = 0;
            index < NoteEditorController.penWidths.length;
            index++
          )
            _SizeDot(
              size: 6.0 + index * 4,
              active: controller.penWidthIndex == index,
              onPressed: () => controller.setPenWidthIndex(index),
            ),
          const _PanelDivider(),
          for (final color in NoteEditorController.penColors)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: _ColorDot(
                color: color,
                active: controller.penColor.toARGB32() == color.toARGB32(),
                onPressed: () => controller.setPenColor(color),
              ),
            ),
        ],
      ),
    );
  }
}

class _EraserPanel extends StatelessWidget {
  const _EraserPanel({required this.controller});

  final NoteEditorController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PanelIcon(
          icon: Icons.timeline,
          label: '擦除笔画',
          active: controller.eraserMode == EraserMode.stroke,
          onPressed: () => controller.setEraserMode(EraserMode.stroke),
        ),
        _PanelIcon(
          icon: Icons.select_all,
          label: '整块擦除',
          active: controller.eraserMode == EraserMode.element,
          onPressed: () => controller.setEraserMode(EraserMode.element),
        ),
        const _PanelDivider(),
        for (
          var index = 0;
          index < NoteEditorController.eraserWidths.length;
          index++
        )
          _SizeDot(
            size: 8.0 + index * 6,
            active: controller.eraserWidthIndex == index,
            onPressed: () => controller.setEraserWidthIndex(index),
          ),
      ],
    );
  }
}

class _InsertPanel extends StatelessWidget {
  const _InsertPanel({required this.controller, required this.onPickImage});

  final NoteEditorController controller;
  final VoidCallback onPickImage;

  @override
  Widget build(BuildContext context) {
    final items = <({InsertKind kind, IconData icon, String label})>[
      (kind: InsertKind.image, icon: Icons.photo_outlined, label: '相册'),
      (kind: InsertKind.text, icon: Icons.text_fields, label: '文字'),
      (kind: InsertKind.rectangle, icon: Icons.crop_square, label: '矩形'),
      (kind: InsertKind.oval, icon: Icons.circle_outlined, label: '椭圆'),
      (kind: InsertKind.triangle, icon: Icons.change_history, label: '三角形'),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in items)
          _PanelIcon(
            icon: item.icon,
            label: item.label,
            active: controller.insertKind == item.kind,
            onPressed: () {
              controller.setInsertKind(item.kind);
              controller.setTool(NoteTool.insert);
              if (item.kind == InsertKind.image) onPickImage();
            },
          ),
        const _PanelDivider(),
        _PanelIcon(
          icon: Icons.add_a_photo_outlined,
          label: '导入图片',
          active: false,
          onPressed: onPickImage,
        ),
      ],
    );
  }
}

class _BackgroundPanel extends StatelessWidget {
  const _BackgroundPanel({required this.controller});

  final NoteEditorController controller;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final style in BackgroundStyle.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Tooltip(
                message: style.name,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => controller.setBackground(style),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: style.color,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: controller.activePage.background == style
                            ? const Color(0xFF1F6FEB)
                            : const Color(0xFFDDDDDD),
                        width: controller.activePage.background == style
                            ? 2
                            : 1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PanelIcon extends StatelessWidget {
  const _PanelIcon({
    required this.icon,
    required this.label,
    required this.active,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Material(
        color: active ? const Color(0xFFE3F0FF) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onPressed,
          child: SizedBox(
            width: 38,
            height: 36,
            child: Icon(
              icon,
              size: 19,
              color: active ? const Color(0xFF1F6FEB) : Colors.black87,
            ),
          ),
        ),
      ),
    );
  }
}

class _SizeDot extends StatelessWidget {
  const _SizeDot({
    required this.size,
    required this.active,
    required this.onPressed,
  });

  final double size;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onPressed,
      child: SizedBox(
        width: 38,
        height: 30,
        child: Center(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? const Color(0xFF1F6FEB) : Colors.black87,
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.active,
    required this.onPressed,
  });

  final Color color;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onPressed,
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: active ? const Color(0xFF1F6FEB) : const Color(0xFFCCCCCC),
            width: active ? 2 : 1,
          ),
        ),
      ),
    );
  }
}

class _PanelDivider extends StatelessWidget {
  const _PanelDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: SizedBox(width: 32, child: Divider(height: 1)),
    );
  }
}

class _PageDrawer extends StatelessWidget {
  const _PageDrawer({required this.controller, required this.onClose});

  final NoteEditorController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: 300,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
              child: Row(
                children: [
                  const Text(
                    '页面',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '新增页面',
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      controller.addPage();
                      onClose();
                    },
                  ),
                  IconButton(
                    tooltip: '复制当前页',
                    icon: const Icon(Icons.copy_all_outlined),
                    onPressed: () {
                      controller.copyActivePage();
                      onClose();
                    },
                  ),
                  IconButton(
                    tooltip: '删除当前页',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: controller.pages.length > 1
                        ? () {
                            controller.deleteActivePage();
                            onClose();
                          }
                        : null,
                  ),
                  IconButton(icon: const Icon(Icons.close), onPressed: onClose),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(10),
                itemCount: controller.pages.length,
                itemBuilder: (context, index) {
                  final page = controller.pages[index];
                  final active = index == controller.activePageIndex;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        controller.setActivePage(index);
                        onClose();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFFE3F0FF)
                              : const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: active
                                ? const Color(0xFF1F6FEB)
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 84,
                              height: 54,
                              child: FittedBox(
                                child: RepaintBoundary(
                                  child: SizedBox(
                                    width: page.width.toDouble(),
                                    height: page.height.toDouble(),
                                    child: CustomPaint(
                                      painter: NotePagePainter(
                                        page: page,
                                        showSelection: false,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '第 ${index + 1} 页',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${page.elements.length} 个元素',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
