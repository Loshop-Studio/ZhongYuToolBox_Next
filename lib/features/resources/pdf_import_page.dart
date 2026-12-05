import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/util/formatters.dart';
import '../../shared/widgets/common.dart';
import 'pdf_note_service.dart';

/// 把 PDF / 图片合并导入为一条云笔记。
///
/// 一次可以选多个文件：PDF 按页展开，图片各占一页，页面顺序与文件顺序一致。
class PdfImportPage extends StatefulWidget {
  const PdfImportPage({
    super.key,
    this.parentId = '0',
    this.parentName = '根目录',
  });

  final String parentId;
  final String parentName;

  @override
  State<PdfImportPage> createState() => _PdfImportPageState();
}

/// 选择器里的一个文件；id 只用于列表 key / 重排，不与业务相关。
class _PickedFile {
  _PickedFile(this.id, this.file);

  final int id;
  final NoteImportFile file;
}

class _PdfImportPageState extends State<PdfImportPage> {
  static const List<String> _extensions = [
    'pdf',
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
  ];

  final TextEditingController _nameController = TextEditingController();
  final List<_PickedFile> _files = <_PickedFile>[];

  int _nextId = 0;
  bool _busy = false;
  bool _picking = false;
  int _percent = 0;
  String _status = '';
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _baseName(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final base = dot > 0 ? fileName.substring(0, dot) : fileName;
    return base.trim().isEmpty ? '导入笔记' : base.trim();
  }

  Future<void> _pick() async {
    if (_busy || _picking) return;
    setState(() => _picking = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: _extensions,
        allowMultiple: true,
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        if (mounted) setState(() => _picking = false);
        return;
      }
      final added = <NoteImportFile>[];
      var duplicates = 0;
      for (final file in result.files) {
        Uint8List? bytes = file.bytes;
        if ((bytes == null || bytes.isEmpty) && file.path != null) {
          try {
            bytes = await File(file.path!).readAsBytes();
          } catch (_) {
            bytes = null;
          }
        }
        if (bytes == null || bytes.isEmpty) continue;
        final data = bytes;
        // 同名同大小视为重复选择（再点一次「继续添加」时很常见）。
        final duplicate =
            _files.any(
              (picked) =>
                  picked.file.name == file.name &&
                  picked.file.bytes.length == data.length,
            ) ||
            added.any(
              (item) =>
                  item.name == file.name && item.bytes.length == data.length,
            );
        if (duplicate) {
          duplicates++;
          continue;
        }
        added.add(NoteImportFile(name: file.name, bytes: data));
      }
      if (!mounted) return;
      setState(() {
        _picking = false;
        if (added.isNotEmpty) {
          _files.addAll(added.map((file) => _PickedFile(_nextId++, file)));
          _error = null;
          _percent = 0;
          _status = '';
          if (_nameController.text.trim().isEmpty) {
            _nameController.text = _baseName(_files.first.file.name);
          }
        } else {
          _error = duplicates > 0 ? '所选文件已经在列表里了' : '没有读取到可导入的文件';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _picking = false;
        _error = errorText(e);
      });
    }
  }

  Future<void> _import() async {
    if (_busy) return;
    if (_files.isEmpty) {
      showToast(context, '请先选择 PDF 或图片');
      return;
    }
    if (_nameController.text.trim().isEmpty) {
      showToast(context, '请输入笔记名称');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _percent = 0;
      _status = '准备导入…';
    });
    try {
      await PdfNoteService.importFiles(
        files: [for (final picked in _files) picked.file],
        noteName: _nameController.text,
        parentId: widget.parentId,
        onProgress: (percent, text) {
          if (!mounted) return;
          setState(() {
            _percent = percent;
            _status = text;
          });
        },
      );
      if (!mounted) return;
      showToast(context, '导入成功');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
        _status = '导入失败';
      });
    }
  }

  void _remove(int index) {
    setState(() {
      _files.removeAt(index);
      if (_files.isEmpty) {
        _percent = 0;
        _status = '';
      }
    });
  }

  void _clear() {
    setState(() {
      _files.clear();
      _percent = 0;
      _status = '';
      _error = null;
    });
  }

  void _reorder(int oldIndex, int newIndex) {
    if (_busy) return;
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _files.removeAt(oldIndex);
      _files.insert(newIndex, item);
    });
  }

  Widget _buildFileTile(int index) {
    final picked = _files[index];
    final file = picked.file;
    return Card(
      key: ValueKey(picked.id),
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.only(left: 12, right: 4),
        leading: Icon(
          file.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
        ),
        title: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${file.isPdf ? 'PDF · 按页展开' : '图片 · 1 页'}'
          ' · ${formatFileSize(file.bytes.length)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: '移除',
              visualDensity: VisualDensity.compact,
              onPressed: _busy ? null : () => _remove(index),
              icon: const Icon(Icons.close, size: 18),
            ),
            ReorderableDragStartListener(
              index: index,
              enabled: !_busy,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Icon(Icons.drag_handle, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFileList() {
    if (_files.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: const Column(
          children: [
            Icon(Icons.upload_file_outlined, size: 32),
            SizedBox(height: 8),
            Text('支持一次选择多个 PDF 和图片', textAlign: TextAlign.center),
            SizedBox(height: 4),
            Text(
              'PDF、JPG、PNG、WebP、GIF、BMP',
              style: TextStyle(fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            '已选择 ${_files.length} 个文件，按下面顺序合并为一条笔记',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: _files.length,
          onReorder: _reorder,
          itemBuilder: (context, index) => _buildFileTile(index),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasFiles = _files.isNotEmpty;
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _busy) showToast(context, '正在导入，请等待完成');
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: const Text('导入 PDF/图片到云笔记', overflow: TextOverflow.ellipsis),
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 32),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: const Text('目标文件夹'),
                    subtitle: Text(
                      widget.parentName.isEmpty ? '根目录' : widget.parentName,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: (_busy || _picking) ? null : _pick,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(hasFiles ? '继续添加文件' : '选择 PDF / 图片'),
                      ),
                    ),
                    if (hasFiles) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: '清空文件',
                        onPressed: _busy ? null : _clear,
                        icon: const Icon(Icons.delete_sweep_outlined),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                _buildFileList(),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _nameController,
                  label: '笔记名称',
                  hint: '导入后显示的笔记名',
                  enabled: !_busy,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: (_busy || _picking) ? null : _import,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_file_outlined),
                  label: Text(_busy ? '正在导入…' : '开始导入'),
                ),
                const SizedBox(height: 20),
                if (_status.isNotEmpty) ...[
                  LinearProgressIndicator(value: _percent / 100),
                  const SizedBox(height: 8),
                  Text('$_percent% · $_status'),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const Text(
                  '每个 PDF 会按页拆开，每张图片占一页，全部页面按上面的顺序'
                  '合并进同一条笔记；每页渲染成 2880×1800 的画布再上传，'
                  '文件越多耗时越长，导入期间请保持网络稳定。',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
