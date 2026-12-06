import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/storage/session_manager.dart';
import '../../data/api/oss_api.dart';
import '../../data/api/tb_api.dart';
import '../../shared/widgets/md3e_surfaces.dart';
import '../../shared/widgets/tb_progress.dart';

/// 问题反馈：正文 + 联系方式 + 截图附件（先传中育 OSS，再把 URL 交给 TBT API）。
///
/// 以前是 [showDialog] 弹窗，输入区太窄、截图一多就顶到屏幕上沿；
/// 现在改成独立页面，走根导航、版式和关于 / 设置统一成 M3E 面板。
class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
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
    if (result == null || !mounted) return;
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
    FocusScope.of(context).unfocus();
    // 提交成功要 pop 回上一页，SnackBar 得挂在 pop 之前抓到的那条链上。
    final messenger = ScaffoldMessenger.maybeOf(context);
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
        version: AppConfig.effectiveVersion,
        platform: TbApi.platform,
      );
      if (!mounted) return;
      Navigator.of(context).maybePop();
      messenger?.showSnackBar(const SnackBar(content: Text('已提交，感谢反馈')));
    } catch (error) {
      _toast('提交失败：$error');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }

  InputDecoration _fieldDecoration({
    required String label,
    required String hint,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide.none,
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('问题反馈'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              Md3ePanel(
                color: scheme.primaryContainer,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: scheme.onPrimaryContainer.withValues(
                          alpha: 0.12,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.support_agent,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '遇到问题了？',
                            style: textTheme.titleMedium?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '描述得越具体越好；截图会一起上传，方便我们定位。',
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onPrimaryContainer.withValues(
                                alpha: 0.8,
                              ),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Md3eSectionCard(
                title: '问题描述',
                child: TextField(
                  controller: _content,
                  enabled: !_submitting,
                  maxLines: 8,
                  minLines: 5,
                  maxLength: 1000,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: _fieldDecoration(
                    label: '发生了什么',
                    hint: '例如：Windows 端托盘图标偶现消失，重启后恢复',
                  ),
                ),
              ),
              Md3eSectionCard(
                title: '联系方式（可选）',
                child: TextField(
                  controller: _contact,
                  enabled: !_submitting,
                  decoration: _fieldDecoration(
                    label: 'QQ / 邮箱',
                    hint: '方便我们跟进时联系你',
                  ),
                ),
              ),
              Md3eSectionCard(
                title: '截图',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _submitting ? null : _pickFiles,
                          icon: const Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 18,
                          ),
                          label: const Text('添加图片'),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            shape: const StadiumBorder(),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${_files.length}/9',
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    if (_files.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var i = 0; i < _files.length; i++)
                            InputChip(
                              avatar: const Icon(
                                Icons.image_outlined,
                                size: 16,
                              ),
                              label: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 180,
                                ),
                                child: Text(
                                  _files[i].name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              onDeleted: _submitting
                                  ? null
                                  : () => setState(() => _files.removeAt(i)),
                            ),
                        ],
                      ),
                    ] else
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          '最多 9 张图片，会先传到中育 OSS 再随反馈提交。',
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: _submitting ? null : _submit,
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                    textStyle: textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: _submitting
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            TbCircularProgress(
                              size: 18,
                              strokeWidth: 2,
                              color: scheme.onPrimary,
                              trackColor: scheme.onPrimary.withValues(
                                alpha: 0.28,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text('提交中…'),
                          ],
                        )
                      : const Text('提交反馈'),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '提交后会进后台工单，我们处理后不再单独回复；'
                '急事可以直接在交流群（${AppConfig.supportQqGroup}）里说。',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
