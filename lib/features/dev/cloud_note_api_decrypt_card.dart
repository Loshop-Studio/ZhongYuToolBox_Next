import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/widgets/common.dart';
import 'cloud_note_api_decrypt.dart';

/// 开发工具里的「云笔记 API 解密」卡片。
///
/// 云笔记接口的请求参数和响应 `data` 都是 AES-ECB/PKCS7 + Base64，
/// 密钥由日期生成，因此这里允许指定日期，并能自动尝试前后 7 天。
class CloudNoteApiDecryptCard extends StatefulWidget {
  const CloudNoteApiDecryptCard({super.key});

  @override
  State<CloudNoteApiDecryptCard> createState() =>
      _CloudNoteApiDecryptCardState();
}

class _CloudNoteApiDecryptCardState extends State<CloudNoteApiDecryptCard> {
  static const TextStyle _monoStyle = TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: ['Consolas', 'Menlo', 'Courier New'],
    fontSize: 13,
    height: 1.45,
  );

  final TextEditingController _input = TextEditingController();
  DateTime _keyDate = DateUtils.dateOnly(DateTime.now());
  bool _autoRange = true;
  CloudNoteDecryptResult? _result;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _keyDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: '选择密文对应的日期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (picked == null) return;
    setState(() {
      _keyDate = DateUtils.dateOnly(picked);
      _result = null;
      _error = null;
    });
  }

  void _useToday() {
    setState(() {
      _keyDate = DateUtils.dateOnly(DateTime.now());
      _result = null;
      _error = null;
    });
  }

  void _setAutoRange(bool value) {
    setState(() => _autoRange = value);
  }

  void _decrypt() {
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _result = null;
    });
    try {
      final input = parseCloudNoteCipherInput(_input.text);
      final result = decryptCloudNote(
        input,
        keyDate: _keyDate,
        autoRangeDays: _autoRange ? 7 : 0,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _keyDate = DateUtils.dateOnly(result.keyDate);
      });
      if (result.dayOffset != 0) {
        showToast(context, '已用 ${_formatDate(result.keyDate)} 的密钥解密');
      }
    } on CloudNoteDecryptException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '解密失败：$error');
    }
  }

  void _clear() {
    setState(() {
      _input.clear();
      _result = null;
      _error = null;
    });
  }

  Future<void> _copyResult() async {
    final text = _result?.formattedText;
    if (text == null || text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showToast(context, '解密结果已复制');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lock_open, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Text('云笔记 API 解密', style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '粘贴云笔记接口的完整请求 URL、响应 JSON，或纯 Base64 密文。'
              '密钥按日期生成，历史密文请选择对应日期。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _input,
              minLines: 3,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              style: _monoStyle,
              decoration: InputDecoration(
                labelText: '密文 / 请求 URL / 响应 JSON',
                hintText:
                    'https://sxz.api.zykj.org/CloudNotes/api/Notes/Search?U2FsdGVk…\n'
                    '或 {"code":0,"data":"U2FsdGVk…"}\n'
                    '或直接粘贴 U2FsdGVk…',
                hintMaxLines: 4,
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event, size: 18),
                  label: Text('密钥日期 ${_formatDate(_keyDate)}'),
                ),
                TextButton(onPressed: _useToday, child: const Text('今天')),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: _autoRange,
                      visualDensity: VisualDensity.compact,
                      onChanged: (value) => _setAutoRange(value ?? true),
                    ),
                    InkWell(
                      onTap: () => _setAutoRange(!_autoRange),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 6,
                        ),
                        child: Text(
                          '自动尝试前后 7 天',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: _decrypt,
                  icon: const Icon(Icons.key, size: 18),
                  label: const Text('解密'),
                ),
                const SizedBox(width: 8),
                TextButton(onPressed: _clear, child: const Text('清空')),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              _ErrorBox(message: _error!),
            ],
            if (_result != null) ...[
              const SizedBox(height: 12),
              _ResultBox(
                result: _result!,
                monoStyle: _monoStyle,
                onCopy: _copyResult,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResultBox extends StatelessWidget {
  const _ResultBox({
    required this.result,
    required this.monoStyle,
    required this.onCopy,
  });

  final CloudNoteDecryptResult result;
  final TextStyle monoStyle;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _InfoPill(text: '来源：${result.source.label}'),
              _InfoPill(text: '密钥日期 ${_formatDate(result.keyDate)}'),
              if (!result.isJson) const _InfoPill(text: '纯文本'),
              if (result.dayOffset != 0)
                _InfoPill(
                  text:
                      '日期偏差 ${result.dayOffset > 0 ? '+' : ''}${result.dayOffset} 天',
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  '密钥 ${result.key}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    fontFamilyFallback: const [
                      'Consolas',
                      'Menlo',
                      'Courier New',
                    ],
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onCopy,
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('复制结果'),
              ),
            ],
          ),
          Divider(height: 16, color: scheme.outlineVariant),
          SelectableText(result.formattedText, style: monoStyle),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 20, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDate(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)}';
}
