import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/api_exception.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/util/urls.dart';
import '../../data/api/mistake_v2_api.dart';
import '../../data/api/oss_api.dart';
import '../../data/models/mistake_filter.dart';
import '../../data/models/mistake_v2.dart';
import '../../shared/widgets/common.dart';

/// 打开「添加错题」：桌面端对话框，移动端页面。
Future<int?> showCreateMistake(BuildContext context) {
  final form = _CreateMistakeForm(desktop: context.isDesktopLayout);
  if (context.isDesktopLayout) {
    return showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _dialogShell(context, form),
    );
  }
  return Navigator.of(context).push<int>(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('添加错题')),
        body: form,
      ),
    ),
  );
}

/// 打开「编辑错题」：普通错题只改标题/科目/可选标签，自定义错题还能改图片。
Future<bool> showEditMistake(
  BuildContext context, {
  required Map<String, dynamic> detail,
  required bool custom,
  required int itemId,
  int? topicId,
  String? title,
}) async {
  final form = _CreateMistakeForm(
    desktop: context.isDesktopLayout,
    edit: true,
    custom: custom,
    editId: itemId,
    initialDetail: detail,
    initialTopicId: topicId,
    initialTitle: title,
  );
  if (context.isDesktopLayout) {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _dialogShell(context, form),
    );
    return result ?? false;
  }
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('编辑错题')),
        body: form,
      ),
    ),
  );
  return result ?? false;
}

Widget _dialogShell(BuildContext context, Widget form) {
  return Dialog(
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      width: 680,
      height: math.min(720, MediaQuery.sizeOf(context).height * 0.86),
      child: form,
    ),
  );
}

enum _PickSource { camera, gallery }

/// 表单里的一张图：已有网络图（编辑）或新选的本地图。
class _EditorImage {
  const _EditorImage({this.bytes, this.url, required this.name});

  final Uint8List? bytes;
  final String? url;
  final String name;

  bool get isRemote => url != null;
}

class _CreateMistakeForm extends StatefulWidget {
  const _CreateMistakeForm({
    required this.desktop,
    this.edit = false,
    this.custom = true,
    this.editId,
    this.initialDetail,
    this.initialTopicId,
    this.initialTitle,
  });

  final bool desktop;
  final bool edit;
  final bool custom;
  final int? editId;
  final Map<String, dynamic>? initialDetail;
  final int? initialTopicId;
  final String? initialTitle;

  @override
  State<_CreateMistakeForm> createState() => _CreateMistakeFormState();
}

class _CreateMistakeFormState extends State<_CreateMistakeForm> {
  static const List<String> _diffLabels = ['简单', '一般', '困难'];
  static const List<String> _attainedLabels = ['不懂', '基本懂', '完全懂'];
  static const List<String> _errorLabels = ['概念', '审题', '运算', '粗心'];

  final TextEditingController _title = TextEditingController();
  late final List<_EditorImage> _stems;
  late final List<_EditorImage> _answers;

  bool _loading = true;
  String? _loadError;
  List<MistakeTopic> _topics = const [];
  List<MistakeTag> _tags = const [];

  int? _topicId;
  int? _diff;
  int? _attained;
  int? _error;
  late final Set<int> _tagIds;

  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final detail = widget.initialDetail;
    _title.text = (detail?['title'] ?? widget.initialTitle ?? '').toString();
    _stems = _initialStems(detail);
    _answers = widget.custom ? _initialAnswers(detail) : <_EditorImage>[];
    _diff = (detail?['diff'] as num?)?.toInt();
    _attained = (detail?['attainedLevel'] as num?)?.toInt();
    _error = (detail?['errorReason'] as num?)?.toInt();
    _tagIds = _initialTagIds(detail);
    _topicId = widget.initialTopicId ?? (detail?['topicId'] as num?)?.toInt();
    _load();
  }

  static List<_EditorImage> _initialStems(Map<String, dynamic>? detail) {
    final out = <_EditorImage>[];
    final seen = <String>{};
    void add(Object? value) {
      final url = (value ?? '').toString().trim();
      if (url.isEmpty || !seen.add(url) || out.length >= 2) return;
      out.add(_EditorImage(url: url, name: '题目图片'));
    }

    add(detail?['stemShoot']);
    final extra = detail?['extraStems'];
    if (extra is List) {
      for (final value in extra) {
        add(value);
      }
    }
    return out;
  }

  static List<_EditorImage> _initialAnswers(Map<String, dynamic>? detail) {
    final out = <_EditorImage>[];
    final seen = <String>{};
    final infos = detail?['answerInfos'];
    if (infos is List) {
      for (final info in infos.whereType<Map>()) {
        final values = info['examAnswers'];
        if (values is! List) continue;
        for (final value in values) {
          final url = (value ?? '').toString().trim();
          if (url.isEmpty || !seen.add(url)) continue;
          if (out.length >= 2) return out;
          out.add(_EditorImage(url: url, name: '答案图片'));
        }
      }
    }
    return out;
  }

  static Set<int> _initialTagIds(Map<String, dynamic>? detail) {
    final out = <int>{};
    final tags = detail?['mistakeTags'];
    if (tags is List) {
      for (final tag in tags.whereType<Map>()) {
        final id = (tag['id'] as num?)?.toInt();
        if (id != null) out.add(id);
      }
    }
    return out;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        MistakeV2Api.getMyTopics(),
        MistakeV2Api.getMyTags(),
      ]);
      if (!mounted) return;
      final topics = results[0] as List<MistakeTopic>;
      setState(() {
        _topics = topics;
        _tags = results[1] as List<MistakeTag>;
        if (_topics.isNotEmpty &&
            !_topics.any((topic) => topic.id == _topicId)) {
          _topicId = _topics.first.id;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = errorText(e);
        _loading = false;
      });
    }
  }

  String _formatFileName(String name, String fallback) {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return '$fallback-${DateTime.now().millisecondsSinceEpoch}.jpg';
  }

  String _mimeOf(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.bmp')) return 'image/bmp';
    return 'image/jpeg';
  }

  Future<void> _pickImages({required bool stem}) async {
    final target = stem ? _stems : _answers;
    final remaining = 2 - target.length;
    if (remaining <= 0) {
      showToast(context, '最多上传 2 张');
      return;
    }
    final _PickSource source;
    if (widget.desktop) {
      // 桌面端直接弹系统文件选择框，不走拍照/相册抽屉。
      source = _PickSource.gallery;
    } else {
      final picked = await showModalBottomSheet<_PickSource>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('拍照'),
                onTap: () => Navigator.pop(sheetContext, _PickSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('从相册选择'),
                onTap: () => Navigator.pop(sheetContext, _PickSource.gallery),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
      if (picked == null || !mounted) return;
      source = picked;
    }
    if (!mounted) return;

    final picked = <_EditorImage>[];
    if (source == _PickSource.camera) {
      final image = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 88,
        maxWidth: 2000,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (bytes.isEmpty) return;
      picked.add(
        _EditorImage(
          bytes: bytes,
          name: _formatFileName(image.name, 'mistake'),
        ),
      );
    } else {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: true,
        withData: true,
      );
      if (result == null) return;
      for (final file in result.files.take(remaining)) {
        var bytes = file.bytes;
        if (bytes == null && file.path != null) {
          bytes = await File(file.path!).readAsBytes();
        }
        if (bytes == null || bytes.isEmpty) continue;
        picked.add(
          _EditorImage(
            bytes: bytes,
            name: _formatFileName(file.name, 'mistake'),
          ),
        );
      }
    }
    if (!mounted || picked.isEmpty) return;
    setState(() => target.addAll(picked.take(remaining)));
    if (picked.length > remaining) {
      showToast(context, '最多上传 2 张，已添加前 $remaining 张');
    }
  }

  Future<String?> _askTagName({required String title, String initial = ''}) {
    return showDialog<String>(
      context: context,
      builder: (_) => _TagNameDialog(title: title, initial: initial),
    );
  }

  Future<void> _createTag() async {
    final name = await _askTagName(title: '新建标签');
    if (name == null || !mounted) return;
    try {
      final id = await MistakeV2Api.createOrUpdateTag(name: name);
      final tags = await MistakeV2Api.getMyTags();
      if (!mounted) return;
      setState(() {
        _tags = tags;
        if (id > 0) _tagIds.add(id);
      });
      showToast(context, '标签已创建');
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  Future<void> _renameTag(MistakeTag tag) async {
    final name = await _askTagName(title: '重命名标签', initial: tag.name);
    if (name == null || !mounted) return;
    try {
      await MistakeV2Api.createOrUpdateTag(id: tag.id, name: name);
      final tags = await MistakeV2Api.getMyTags();
      if (!mounted) return;
      setState(() => _tags = tags);
      showToast(context, '标签已重命名');
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  Future<List<String>> _resolveImages(List<_EditorImage> images) async {
    if (images.isEmpty) return const [];
    final local = images.where((image) => !image.isRemote).toList();
    final userId = local.isEmpty ? '' : await OssApi.fetchUserId();
    final urls = <String>[];
    for (final image in images) {
      final url = image.url;
      if (url != null) {
        urls.add(url);
        continue;
      }
      urls.add(
        await OssApi.uploadBytes(
          bytes: image.bytes!,
          fileName: image.name,
          userId: userId,
          fc: 'mistake_v2',
          mime: _mimeOf(image.name),
        ),
      );
    }
    return urls;
  }

  Future<void> _submit() async {
    final title = _title.text.trim();
    if (widget.custom && _stems.isEmpty) {
      showToast(context, '请至少上传一张题干图片');
      return;
    }
    if (title.isEmpty) {
      showToast(context, '请填写标题');
      return;
    }
    final topicId = _topicId;
    if (topicId == null) {
      showToast(context, '请选择科目');
      return;
    }

    setState(() => _submitting = true);
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 16),
              Expanded(child: Text(widget.edit ? '正在保存错题…' : '正在上传图片并创建错题…')),
            ],
          ),
        ),
      ),
    );

    var progressOpen = true;
    void closeProgress() {
      if (!progressOpen) return;
      progressOpen = false;
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }

    try {
      if (widget.edit) {
        final id = widget.editId ?? 0;
        if (widget.custom) {
          final stems = await _resolveImages(_stems);
          final answers = await _resolveImages(_answers);
          await MistakeV2Api.updateCustomMistake(
            id: id,
            title: title,
            topicId: topicId,
            extraStems: stems,
            extraAnswers: answers,
            diff: _diff,
            attainedLevel: _attained,
            errorReason: _error,
            tagIds: _tagIds.toList(),
          );
        } else {
          await MistakeV2Api.updateMistake(
            id: id,
            title: title,
            topicId: topicId,
            diff: _diff,
            attainedLevel: _attained,
            errorReason: _error,
            tagIds: _tagIds.toList(),
          );
        }
        closeProgress();
        if (!mounted) return;
        showToast(context, '错题已保存');
        Navigator.of(context).pop(true);
        return;
      }

      final stems = await _resolveImages(_stems);
      final answers = await _resolveImages(_answers);
      final id = await MistakeV2Api.addCustomMistake(
        title: title,
        topicId: topicId,
        extraStems: stems,
        extraAnswers: answers,
        diff: _diff,
        attainedLevel: _attained,
        errorReason: _error,
        tagIds: _tagIds.toList(),
      );
      closeProgress();
      if (!mounted) return;
      showToast(context, '错题已添加');
      Navigator.of(context).pop(id);
    } catch (e) {
      closeProgress();
      if (!mounted) return;
      setState(() => _submitting = false);
      showToast(context, errorText(e));
    }
  }

  Widget _sectionTitle(String title, {String? hint, Widget? trailing}) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            title,
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (hint != null) ...[
            const SizedBox(width: 8),
            Text(
              hint,
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (trailing != null) ...[const Spacer(), trailing],
        ],
      ),
    );
  }

  Widget _imagePicker({
    required String title,
    required String hint,
    required bool stem,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final images = stem ? _stems : _answers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(title, hint: hint),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (var i = 0; i < images.length; i++)
              _ImageThumb(
                image: images[i],
                onRemove: () => setState(() => images.removeAt(i)),
              ),
            if (images.length < 2)
              InkWell(
                onTap: _submitting ? null : () => _pickImages(stem: stem),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.add_photo_alternate_outlined,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '添加',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: textTheme.labelLarge?.copyWith(
              color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _singleOptions({
    required String title,
    required List<String> labels,
    required int? value,
    required ValueChanged<int?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(title, hint: '可选'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chip(
              label: '不设置',
              selected: value == null,
              onTap: () => setState(() => onChanged(null)),
            ),
            _chip(
              label: '未打标签',
              selected: value == 0,
              onTap: () => setState(() => onChanged(0)),
            ),
            for (var i = 0; i < labels.length; i++)
              _chip(
                label: labels[i],
                selected: value == i + 1,
                onTap: () => setState(() => onChanged(i + 1)),
              ),
          ],
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildBody() {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      children: [
        if (widget.custom) ...[
          _imagePicker(title: '题干图片', hint: '必填，最多 2 张', stem: true),
          _imagePicker(title: '答案图片', hint: '可选，最多 2 张', stem: false),
        ],
        _sectionTitle('标题'),
        TextField(
          controller: _title,
          maxLength: 50,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            hintText: '例如：高三数学作业第 3 题',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        _sectionTitle('科目'),
        DropdownButtonFormField<int>(
          initialValue: _topicId,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: [
            for (final topic in _topics)
              DropdownMenuItem(value: topic.id, child: Text(topic.name)),
          ],
          onChanged: (value) => setState(() => _topicId = value),
        ),
        const SizedBox(height: 20),
        _singleOptions(
          title: '难易度',
          labels: _diffLabels,
          value: _diff,
          onChanged: (value) => _diff = value,
        ),
        _singleOptions(
          title: '掌握度',
          labels: _attainedLabels,
          value: _attained,
          onChanged: (value) => _attained = value,
        ),
        _singleOptions(
          title: '错误原因',
          labels: _errorLabels,
          value: _error,
          onChanged: (value) => _error = value,
        ),
        _sectionTitle(
          '自定义标签',
          hint: '可选，可多选',
          trailing: TextButton.icon(
            onPressed: _submitting ? null : _createTag,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('新建'),
          ),
        ),
        if (_tags.isEmpty)
          Text(
            '暂无自定义标签',
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in _tags)
                GestureDetector(
                  onLongPress: _submitting ? null : () => _renameTag(tag),
                  onSecondaryTapDown: _submitting
                      ? null
                      : (_) => _renameTag(tag),
                  child: _chip(
                    label: tag.name,
                    selected: _tagIds.contains(tag.id),
                    onTap: () => setState(() {
                      if (!_tagIds.add(tag.id)) _tagIds.remove(tag.id);
                    }),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 8),
        Text(
          '长按 / 右键标签可重命名',
          style: textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _bottomBar() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Row(
          children: [
            TextButton(
              onPressed: _submitting ? null : () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            const Spacer(),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(minimumSize: const Size(132, 46)),
              child: _submitting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(widget.edit ? '保存' : '保存并添加'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingView(text: '正在加载科目…');
    if (_loadError != null) {
      return ErrorView(message: _loadError!, onRetry: _load);
    }

    final textTheme = Theme.of(context).textTheme;
    final title = widget.edit ? '编辑错题' : '添加错题';
    return Column(
      children: [
        if (widget.desktop)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: _submitting
                      ? null
                      : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        Expanded(child: _buildBody()),
        _bottomBar(),
      ],
    );
  }
}

class _ImageThumb extends StatelessWidget {
  const _ImageThumb({required this.image, required this.onRemove});

  final _EditorImage image;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url = image.url;
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: image.bytes != null
                ? Image.memory(
                    image.bytes!,
                    width: 84,
                    height: 84,
                    fit: BoxFit.cover,
                  )
                : CachedNetworkImage(
                    imageUrl: imageDisplayUrl(absoluteOssUrl(url ?? '')),
                    width: 84,
                    height: 84,
                    fit: BoxFit.cover,
                    placeholder: (_, _) =>
                        ColoredBox(color: scheme.surfaceContainerHighest),
                    errorWidget: (_, _, _) => ColoredBox(
                      color: scheme.surfaceContainerHighest,
                      child: const Icon(Icons.broken_image_outlined),
                    ),
                  ),
          ),
          Positioned(
            right: -6,
            top: -6,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.surface, width: 1.5),
                ),
                child: Icon(Icons.close, size: 14, color: scheme.onSurface),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TagNameDialog extends StatefulWidget {
  const _TagNameDialog({required this.title, this.initial = ''});

  final String title;
  final String initial;

  @override
  State<_TagNameDialog> createState() => _TagNameDialogState();
}

class _TagNameDialogState extends State<_TagNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void initState() {
    super.initState();
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty || name == widget.initial.trim()) return;
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 20,
        decoration: const InputDecoration(
          hintText: '请输入标签名称',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) => FilledButton(
            onPressed:
                value.text.trim().isEmpty ||
                    value.text.trim() == widget.initial.trim()
                ? null
                : _submit,
            child: const Text('保存'),
          ),
        ),
      ],
    );
  }
}
