import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/storage/session_manager.dart';
import '../../data/api/oss_api.dart';
import '../../data/api/tb_api.dart';

/// 问题反馈：正文 + 附件（先传中育 OSS，再把 URL 交给 TBT API）
class FeedbackDialog extends StatefulWidget {
  const FeedbackDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const FeedbackDialog(),
    );
  }

  @override
  State<FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<FeedbackDialog> {
  final TextEditingController _content = TextEditingController();
  final TextEditingController _contact = TextEditingController();
  final List<PlatformFile> _files = <PlatformFile>[];
  bool _submitting = false;

  @override
  void dispose() {
    _content.dispose();
    _contact.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.image,
      withData: false,
    );
    if (result == null) return;
    setState(() {
      for (final file in result.files) {
        if (file.path == null) continue;
        if (_files.length >= 9) break;
        _files.add(file);
      }
    });
  }

  String _mimeOf(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'application/octet-stream';
  }

  Future<void> _submit() async {
    final content = _content.text.trim();
    if (content.isEmpty) {
      _toast('请先填写问题描述');
      return;
    }
    setState(() => _submitting = true);
    try {
      final session = SessionManager.instance;
      final token = await session.ensureTbToken();
      if (token.isEmpty) {
        _toast('登录状态已失效，请重新登录后再反馈');
        return;
      }
      final userId = session.session.userId;
      final urls = <String>[];
      for (final file in _files) {
        final path = file.path;
        if (path == null) continue;
        final url = await OssApi.uploadFilePath(
          path: path,
          fileName: file.name,
          userId: userId.isEmpty ? 'anonymous' : userId,
          fc: 'manage_v2',
          mime: _mimeOf(file.name),
        );
        urls.add(url);
      }
      await TbApi.reportProblem(
        tbtoken: token,
        content: content,
        attachments: urls,
        contact: _contact.text.trim(),
        version: AppConfig.appVersion,
        platform: TbApi.platform,
      );
      if (mounted) {
        Navigator.of(context).pop();
        _toast('已提交，感谢反馈');
      }
    } catch (error) {
      _toast('提交失败：$error');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('问题反馈'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _content,
                maxLines: 6,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: '问题描述',
                  hintText: '例如：Windows 端托盘图标偶现消失，重启后恢复',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _contact,
                decoration: const InputDecoration(
                  labelText: '联系方式（可选）',
                  hintText: 'QQ / 邮箱，方便我们跟进',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _submitting ? null : _pickFiles,
                    icon: const Icon(Icons.image_outlined, size: 18),
                    label: Text('添加截图（${_files.length}/9）'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '截图会随反馈一起上传，便于定位问题',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              if (_files.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _files.length; i++)
                      InputChip(
                        label: Text(
                          _files[i].name,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onDeleted: _submitting
                            ? null
                            : () => setState(() => _files.removeAt(i)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('提交'),
        ),
      ],
    );
  }
}
