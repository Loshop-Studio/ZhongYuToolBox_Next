import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:zy_board_renderer/board_renderer.dart';

import '../../core/responsive/breakpoints.dart';
import '../../shared/widgets/common.dart';
import 'local_board_store.dart';
import 'qa_board_viewer_page.dart';

/// 在画板编辑完成后执行外部提交（例如发起提问 / 回复）。
class BoardSubmitRequest {
  const BoardSubmitRequest({required this.onSubmit, this.label = '提交'});

  final Future<Object?> Function(Uint8List zip, Uint8List png) onSubmit;
  final String label;
}

enum _Tool { select, pan, pen, eraser, text, rectangle, oval, triangle }

enum _Panel { none, pen, eraser, add, background, record }

enum _ResizeHandle {
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
  textWidth,
  rotate,
}

Rect _displayBounds(BoardItem item) => item.visualBounds();

Offset _unrotatePoint(Offset point, Offset center, double radians) {
  final d = point - center;
  final cos = math.cos(-radians), sin = math.sin(-radians);
  return center + Offset(d.dx * cos - d.dy * sin, d.dx * sin + d.dy * cos);
}

/// 随身答画板编辑器（MD3 Expressive 风格）。
///
/// 对齐官方随身答：画笔/直线/虚线/荧光笔、三档粗细、黑/灰/红/自定义色、
/// 橡皮、选择与移动、缩放平移、图片、文字、矩形/椭圆/三角形、背景色与网格、
/// 录制/录音、内容裁剪。默认保存本地 ZIP；带 [submit] 时右上角为提交。
class BoardEditorPage extends StatefulWidget {
  const BoardEditorPage({super.key, required this.sessionId, this.submit});

  final String sessionId;
  final BoardSubmitRequest? submit;

  @override
  State<BoardEditorPage> createState() => _BoardEditorPageState();
}

class _BoardEditorPageState extends State<BoardEditorPage> {
  static const List<int> _penColors = [0xFF000000, 0xFFEEEEEE, 0xFFFF4931];
  static const List<int> _backgroundColors = [
    0xFFFFFFFF,
    0xFF1A1A1A,
    0xFF435772,
    0xFF4C7068,
  ];
  static const List<double> _penWidths = [3, 7, 14];
  static const List<double> _eraserSizes = [16, 30, 50];
  static const int _lineColor = 0xFFEEEEEE;

  BoardDraft? _draft;
  _Tool _tool = _Tool.pen;
  _Panel _panel = _Panel.none;
  StrokeKind _strokeKind = StrokeKind.free;
  BoardShapeKind _shapeKind = BoardShapeKind.rectangle;
  int _color = 0xFF000000;
  double _penWidth = 7;
  double _eraserSize = 30;

  BoardItem? _selected;
  BoardItem? _movingBase;
  Offset _movingFrom = Offset.zero;
  _ResizeHandle? _resizeHandle;
  BoardItem? _resizeBase;
  Offset _rotateCenter = Offset.zero;
  double _rotateStartAngle = 0;
  double _rotateBaseRotation = 0;

  int? _activePointer;
  int _pointerEpoch = 0;
  Duration _pointerStamp = Duration.zero;
  final List<Offset> _livePoints = <Offset>[];
  final List<int> _liveTimes = <int>[];
  Offset? _strokeStart;
  Offset? _eraserPoint;
  Offset? _shapeStart;
  Offset? _shapeCurrent;
  int _strokeStartMs = 0;

  double _scale = 1;
  Offset _offset = Offset.zero;
  Size? _lastArea;
  Size? _lastPage;
  Offset? _panStart;
  Offset? _panOrigin;
  final Map<int, Offset> _pointers = <int, Offset>{};
  double? _pinchDistance;
  double _pinchScale = 1;
  Offset _pinchOrigin = Offset.zero;
  Offset _pinchFocal = Offset.zero;

  bool _saving = false;
  bool _dirty = false;
  bool _allowPop = false;

  bool _recording = false;
  bool _recordedSomething = false;
  final Stopwatch _recordClock = Stopwatch();
  Timer? _recordTicker;
  AudioRecorder? _audioRecorder;
  bool _audioRecording = false;
  Uint8List? _audioBytes;
  String? _audioName;
  int _audioDurationMs = 0;
  int _audioStartMs = 0;
  int? _trimStartMs;
  int? _trimEndMs;

  @override
  void dispose() {
    _recordTicker?.cancel();
    final recorder = _audioRecorder;
    if (recorder != null) {
      unawaited(recorder.dispose().catchError((_) {}));
    }
    _draft?.removeListener(_onDraftChanged);
    _draft?.dispose();
    super.dispose();
  }

  void _onDraftChanged() {
    if (mounted) setState(() {});
  }

  BoardDraft _draftFor(Size area) {
    final width = area.width.clamp(320.0, 4096.0).floorToDouble();
    final height = area.height.clamp(240.0, 4096.0).floorToDouble();
    final desired = Size(width, height);
    final existing = _draft;
    if (existing != null && (!existing.isEmpty || existing.size == desired)) {
      return existing;
    }
    if (existing != null) {
      existing
        ..removeListener(_onDraftChanged)
        ..dispose();
    }
    final draft = BoardDraft(size: desired)..addListener(_onDraftChanged);
    _draft = draft;
    return draft;
  }

  void _markDirty() {
    _dirty = true;
  }

  int _nowMs() => _recording ? _recordClock.elapsedMilliseconds : 0;

  int get _totalRecordMs {
    var total = math.max(_recordClock.elapsedMilliseconds, _audioDurationMs);
    for (final item in _draft?.items ?? const <BoardItem>[]) {
      total = math.max(total, item.timeMs + item.durationMs);
    }
    return total;
  }

  bool get _hasRecording => _recordedSomething || _audioBytes != null;

  Future<bool> _confirmLeave() async {
    if (!_dirty || (_draft?.isEmpty ?? true)) return true;
    final submitting = widget.submit != null;
    return confirmDialog(
      context,
      title: submitting ? '退出提问' : '退出画板',
      content: submitting ? '当前提问还没有提交，退出后内容会丢失。' : '当前画板还没有保存，退出后内容会丢失。',
      confirmText: '退出',
      danger: true,
    );
  }

  Future<void> _requestExit() async {
    if (_saving) return;
    if (!await _confirmLeave()) return;
    if (!mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop();
  }

  Future<void> _undo() async {
    final draft = _draft;
    if (draft == null || !draft.undo()) return;
    _selected = null;
    _markDirty();
  }

  Future<void> _redo() async {
    final draft = _draft;
    if (draft == null || !draft.redo()) return;
    _selected = null;
    _markDirty();
  }

  Future<void> _clear() async {
    final draft = _draft;
    if (draft == null || draft.isEmpty) return;
    if (!await confirmDialog(
      context,
      title: '清空画板',
      content: '画板上的所有内容都会被清除，可以撤销。',
      confirmText: '清空',
      danger: true,
    )) {
      return;
    }
    draft.clear();
    _selected = null;
    _markDirty();
  }

  String _fmtMs(int ms) =>
      '${(ms ~/ 60000).toString().padLeft(2, '0')}:'
      '${((ms ~/ 1000) % 60).toString().padLeft(2, '0')}';

  /// 裁剪录制：只保留 [start, end] 时间段内的笔迹与录音结尾。
  Future<void> _openRecordingCrop() async {
    if (_recording) {
      showToast(context, '请先停止录制再裁剪');
      return;
    }
    final total = _totalRecordMs;
    if (_hasRecording == false || total < 500) {
      showToast(context, '先录制一段内容再裁剪');
      return;
    }
    var start = (_trimStartMs ?? 0).clamp(0, total - 1).toInt();
    var end = (_trimEndMs ?? total).clamp(start + 1, total).toInt();
    final hasAudio = _audioBytes != null && _audioDurationMs > 0;
    final result = await showDialog<({int start, int end})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('裁剪录制'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_fmtMs(start)} - ${_fmtMs(end)} / ${_fmtMs(total)}',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                RangeSlider(
                  min: 0,
                  max: total.toDouble(),
                  values: RangeValues(start.toDouble(), end.toDouble()),
                  divisions: math.max(1, total ~/ 100),
                  labels: RangeLabels(_fmtMs(start), _fmtMs(end)),
                  onChanged: (values) {
                    setLocal(() {
                      start = hasAudio
                          ? 0
                          : values.start.round().clamp(0, total - 1).toInt();
                      end = values.end.round().clamp(start + 1, total).toInt();
                    });
                  },
                ),
                Text(
                  hasAudio ? '录音只支持裁掉结尾；裁掉开头会移除录音。' : '只保留所选时间段内的笔迹与录制内容。',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop((start: start, end: end)),
              child: const Text('应用裁剪'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _trimStartMs = result.start;
      _trimEndMs = result.end;
    });
    showToast(context, '已裁剪录制 ${_fmtMs(result.start)} - ${_fmtMs(result.end)}');
  }

  void _pickColor() {
    final desktop = context.isDesktopLayout;
    unawaited(_pickColorFor(desktop));
  }

  Future<void> _pickColorFor(bool desktop) async {
    final result = desktop ? await _showColorDialog() : await _showColorSheet();
    if (result != null && mounted) {
      setState(() {
        _color = result.toARGB32();
        _tool = _Tool.pen;
        _panel = _Panel.pen;
        if (_strokeKind == StrokeKind.highlighter) {
          _strokeKind = StrokeKind.free;
        }
      });
    }
  }

  Widget _buildColorPicker({
    required Color initial,
    required ValueChanged<Color> onChanged,
    required double width,
  }) {
    return ColorPicker(
      pickerColor: initial,
      // 强制竖排，避免桌面横屏下色相 slider 被挤到右边。
      portraitOnly: true,
      colorPickerWidth: width,
      pickerAreaHeightPercent: 0.62,
      enableAlpha: false,
      hexInputBar: true,
      labelTypes: const [],
      onColorChanged: onChanged,
    );
  }

  Future<Color?> _showColorDialog([Color? initial]) {
    var picked = initial ?? Color(_color);
    return showDialog<Color>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('自定义颜色'),
        content: SizedBox(
          width: 340,
          child: SingleChildScrollView(
            child: _buildColorPicker(
              initial: picked,
              onChanged: (color) => picked = color,
              width: 300,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(picked),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  Future<Color?> _showColorSheet([Color? initial]) {
    var picked = initial ?? Color(_color);
    return showModalBottomSheet<Color>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        final width = math.min(300.0, MediaQuery.sizeOf(ctx).width - 48);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.78,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('自定义颜色', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Center(
                      child: _buildColorPicker(
                        initial: picked,
                        onChanged: (color) => picked = color,
                        width: width,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('取消'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(picked),
                      child: const Text('确定'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _askText(Offset at) {
    final desktop = context.isDesktopLayout;
    unawaited(_askTextFor(desktop, at));
  }

  Future<void> _askTextFor(bool desktop, Offset at) async {
    final controller = TextEditingController();
    final field = TextField(
      controller: controller,
      autofocus: true,
      maxLines: 4,
      maxLength: 300,
      decoration: const InputDecoration(
        hintText: '输入要显示的文字',
        border: OutlineInputBorder(),
      ),
    );
    final Future<String?> pending = desktop
        ? showDialog<String>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('插入文本'),
              content: SizedBox(width: 360, child: field),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () =>
                      Navigator.of(ctx).pop(controller.text.trim()),
                  child: const Text('插入'),
                ),
              ],
            ),
          )
        : showModalBottomSheet<String>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            useSafeArea: true,
            showDragHandle: true,
            builder: (ctx) => Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                16 + MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('插入文本', style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  field,
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('取消'),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () =>
                            Navigator.of(ctx).pop(controller.text.trim()),
                        child: const Text('插入'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
    final text = await pending;
    controller.dispose();
    if (text == null || text.isEmpty || !mounted) return;
    final draft = _draft;
    if (draft == null) return;
    draft.add(
      BoardText(
        position: at,
        text: text,
        argb: _color,
        size: math.max(18, _penWidth * 4),
        timeMs: _nowMs(),
      ),
    );
    _markDirty();
  }

  Future<void> _insertImage(ImageSource source) async {
    final draft = _draft;
    if (draft == null) return;
    try {
      Uint8List? bytes;
      var name = 'answer-image.png';
      if (source == ImageSource.camera) {
        if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
          showToast(context, '桌面端请从相册选择图片');
          return;
        }
        final picked = await ImagePicker().pickImage(
          source: source,
          maxWidth: 2400,
          imageQuality: 90,
        );
        if (picked == null) return;
        bytes = await picked.readAsBytes();
        if (picked.name.isNotEmpty) name = picked.name;
      } else {
        // Windows 的 image_picker 依赖 file_selector 通道，改用项目里已在
        // 使用的 file_picker，避免插件未注册时直接报 channel-error。
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.image,
          withData: true,
        );
        if (picked == null || picked.files.isEmpty) return;
        final file = picked.files.first;
        bytes = file.bytes;
        if (bytes == null && file.path != null) {
          bytes = await File(file.path!).readAsBytes();
        }
        if (file.name.isNotEmpty) name = file.name;
      }
      if (bytes == null || bytes.isEmpty) {
        if (mounted) showToast(context, '没有读取到图片');
        return;
      }
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final maxW = draft.size.width * 0.55;
      final maxH = draft.size.height * 0.55;
      final ratio = math.min(maxW / image.width, maxH / image.height);
      final w = image.width * ratio;
      final h = image.height * ratio;
      final rect = Rect.fromCenter(
        center: Offset(draft.size.width / 2, draft.size.height / 2),
        width: w,
        height: h,
      );
      draft.add(
        BoardImage(
          rect: rect,
          bytes: bytes,
          name: 'answer-${DateTime.now().millisecondsSinceEpoch}-$name',
          image: image,
          timeMs: _nowMs(),
        ),
      );
      _markDirty();
    } catch (error) {
      if (mounted) showToast(context, '插入图片失败：$error');
    }
  }

  Future<void> _toggleAudio() async {
    if (_audioRecording) {
      try {
        final path = await _audioRecorder?.stop().timeout(
          const Duration(seconds: 5),
        );
        _audioRecording = false;
        _audioDurationMs = (_recordClock.elapsedMilliseconds - _audioStartMs)
            .clamp(0, 1 << 30);
        if (path != null && path.isNotEmpty) {
          final file = File(path);
          if (await file.exists()) {
            _audioBytes = await file.readAsBytes();
            _audioName = path.split(RegExp(r'[\\/]')).last;
          }
        }
        if (mounted) showToast(context, '录音已停止');
      } catch (error) {
        _audioRecording = false;
        if (mounted) showToast(context, '录音失败：$error');
      }
      if (mounted) setState(() {});
      return;
    }
    if (!_recording) _startRecording();
    AudioRecorder? recorder;
    try {
      recorder = _audioRecorder ??= AudioRecorder();
      final allowed = await recorder.hasPermission().timeout(
        const Duration(seconds: 4),
        onTimeout: () => false,
      );
      if (!allowed) {
        if (mounted) showToast(context, '没有麦克风权限');
        return;
      }
      final dir = await getTemporaryDirectory();
      final ext = Platform.isWindows ? 'wav' : 'm4a';
      final path =
          '${dir.path}/qa_audio_'
          '${DateTime.now().millisecondsSinceEpoch}.$ext';
      _audioStartMs = _recordClock.elapsedMilliseconds;
      await recorder
          .start(
            RecordConfig(
              encoder: Platform.isWindows
                  ? AudioEncoder.wav
                  : AudioEncoder.aacLc,
              sampleRate: 44100,
              numChannels: 1,
            ),
            path: path,
          )
          .timeout(const Duration(seconds: 5));
      _audioRecording = true;
      _audioDurationMs = 0;
      _audioBytes = null;
      _audioName = null;
      if (mounted) setState(() {});
    } on TimeoutException {
      _audioRecording = false;
      try {
        await recorder?.stop().timeout(const Duration(seconds: 2));
      } catch (_) {}
      _audioRecorder = null;
      unawaited(recorder?.dispose().catchError((_) {}) ?? Future<void>.value());
      if (mounted) showToast(context, '当前平台录音无响应，已取消');
    } catch (error) {
      _audioRecording = false;
      if (mounted) showToast(context, '无法开始录音：$error');
    }
  }

  void _startRecording() {
    _recordClock
      ..reset()
      ..start();
    _recordedSomething = true;
    _recording = true;
    _trimStartMs = null;
    _trimEndMs = null;
    _recordTicker?.cancel();
    _recordTicker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted && _recording) setState(() {});
    });
    setState(() {});
  }

  Future<void> _stopRecording() async {
    if (_audioRecording) {
      await _toggleAudio();
    }
    _recordClock.stop();
    _recordTicker?.cancel();
    _recordTicker = null;
    _recording = false;
    if (mounted) setState(() {});
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      await _stopRecording();
      return;
    }
    _startRecording();
    showToast(context, '开始录制');
  }

  Future<void> _save() async {
    final draft = _draft;
    final submit = widget.submit;
    if (draft == null || _saving) return;
    if (draft.isEmpty) {
      showToast(context, '画板还是空的，先写点什么吧');
      return;
    }
    if (_recording) await _stopRecording();
    setState(() => _saving = true);
    try {
      final zip = await draft.buildZip(
        record: _hasRecording,
        trimStartMs: _trimStartMs ?? 0,
        trimEndMs: _trimEndMs,
        audioBytes: _audioBytes,
        audioName: _audioName,
        audioDurationMs: _audioDurationMs,
      );
      if (submit != null) {
        final png = await draft.renderPng(scale: 2, crop: draft.contentRect());
        final result = await submit.onSubmit(zip, png);
        if (!mounted) return;
        setState(() {
          _saving = false;
          _allowPop = true;
        });
        Navigator.of(context).pop(result);
        return;
      }
      final saved = await LocalBoardStore.instance.save(
        zip,
        sessionId: widget.sessionId,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _dirty = false;
      });
      await _showSaved(saved, zip);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, '${submit == null ? '保存' : '提交'}失败：$error');
    }
  }

  Future<void> _showSaved(SavedBoard saved, Uint8List bytes) async {
    final navigator = Navigator.of(context);
    final view = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('已保存到本地'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('画板 ZIP 已写入应用数据目录，可以随时回来查看。'),
            const SizedBox(height: 12),
            SelectableText(
              saved.path,
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('继续编辑'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.visibility_outlined, size: 18),
            label: const Text('查看画板'),
          ),
        ],
      ),
    );
    if (view != true || !context.mounted) return;
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => QaBoardViewerPage(title: '画板预览', bytes: bytes),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;
    final tablet = media.shortestSide >= 600;
    final sideTools = media.width >= 900 || tablet || landscape;
    final compactTools = !sideTools && media.width < 560;

    return PopScope<Object?>(
      canPop: _allowPop || !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        final navigator = Navigator.of(context);
        if (!await _confirmLeave()) return;
        if (!mounted) return;
        setState(() => _allowPop = true);
        navigator.pop();
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        body: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                _undo,
            const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _undo,
            const SingleActivator(
              LogicalKeyboardKey.keyZ,
              control: true,
              shift: true,
            ): _redo,
            const SingleActivator(
              LogicalKeyboardKey.keyZ,
              meta: true,
              shift: true,
            ): _redo,
            const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                _redo,
            const SingleActivator(LogicalKeyboardKey.delete): _deleteSelected,
          },
          child: Focus(
            autofocus: true,
            child: SafeArea(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: sideTools ? 0 : (compactTools ? 128 : 84),
                      ),
                      child: _buildCanvasArea(),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    top: 8,
                    child: _RoundButton(
                      key: const ValueKey('board-back'),
                      tooltip: '返回',
                      icon: Icons.arrow_back,
                      onPressed: _requestExit,
                    ),
                  ),
                  Positioned(right: 10, top: 8, child: _buildSaveButton()),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 10,
                    child: sideTools
                        ? Center(child: _buildZoomPill())
                        : const SizedBox.shrink(),
                  ),
                  if (!sideTools)
                    Positioned(
                      right: 8,
                      bottom: compactTools ? 126 : 84,
                      child: _buildZoomPill(),
                    ),
                  if (!sideTools)
                    Positioned(right: 8, top: 60, child: _buildZoomPill()),
                  if (_selected != null) _buildSelectionOverlay(),
                  if (sideTools) ...[
                    Positioned(
                      left: 10,
                      top: 64,
                      bottom: 10,
                      child: _buildSideRail(),
                    ),
                    if (_panel != _Panel.none)
                      Positioned(
                        left: 80,
                        top: 64,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: math.max(
                              200,
                              MediaQuery.sizeOf(context).height - 80,
                            ),
                          ),
                          child: _buildPanel(vertical: true),
                        ),
                      ),
                  ] else ...[
                    if (_panel != _Panel.none)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: compactTools ? 118 : 74,
                        child: Center(child: _buildPanel(vertical: false)),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _buildBottomRail(compact: compactTools),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _deleteSelected() {
    final selected = _selected;
    final draft = _draft;
    if (selected == null || draft == null) return;
    draft.remove(selected);
    setState(() => _selected = null);
    _markDirty();
  }

  Widget _buildSelectionOverlay() {
    final area = _lastArea;
    final selected = _selected;
    if (area == null || selected == null) return const SizedBox.shrink();
    final bounds = _displayBounds(selected);
    final leftPx = bounds.left * _scale + _offset.dx;
    final topPx = bounds.top * _scale + _offset.dy;
    final bottomPx = bounds.bottom * _scale + _offset.dy;
    const barHeight = 48.0;
    const barWidth = 300.0;
    final media = MediaQuery.sizeOf(context);
    final sideTools =
        media.width >= 900 ||
        media.shortestSide >= 600 ||
        media.width > media.height;
    final limit = area.height - (sideTools ? 8 : 96);
    final below = bottomPx + 8;
    final top = below + barHeight <= limit
        ? below
        : math.max(8.0, topPx - barHeight - 8);
    final left = leftPx
        .clamp(8.0, math.max(8.0, area.width - barWidth - 8))
        .toDouble();
    return Positioned(
      left: left,
      top: top,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: barWidth),
        child: _buildSelectionActions(selected),
      ),
    );
  }

  Widget _buildSelectionActions(BoardItem item) {
    final children = <Widget>[];
    if (item is BoardText) {
      children.add(_selectionButton('编辑', Icons.tune, _editSelected));
    } else if (item is BoardStroke) {
      children.add(_selectionButton('编辑', Icons.tune, _editSelected));
    } else if (item is BoardShape) {
      children.add(
        _selectionButton('边框', Icons.border_color_outlined, _editSelected),
      );
    }
    children.add(
      _selectionButton(
        '删除',
        Icons.delete_outline,
        _deleteSelected,
        danger: true,
      ),
    );
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  Widget _selectionButton(
    String label,
    IconData icon,
    VoidCallback onTap, {
    bool danger = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: danger ? scheme.error : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: danger ? scheme.error : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _editSelected() {
    final desktop = context.isDesktopLayout;
    unawaited(_editSelectedFor(desktop));
  }

  Future<void> _editSelectedFor(bool desktop) async {
    final selected = _selected;
    final draft = _draft;
    if (selected == null || draft == null) return;
    var argb = switch (selected) {
      BoardStroke stroke => stroke.argb,
      BoardText text => text.argb,
      BoardShape shape => shape.argb,
      BoardImage _ => 0xFF000000,
    };
    var size = switch (selected) {
      BoardStroke stroke => stroke.width,
      BoardText text => text.size,
      BoardShape shape => shape.width,
      BoardImage _ => 3.0,
    };
    var content = selected is BoardText ? selected.text : '';
    final controller = TextEditingController(text: content);
    final isText = selected is BoardText;
    final isStroke = selected is BoardStroke;
    final title = isText
        ? '编辑文字'
        : isStroke
        ? '编辑笔迹'
        : '编辑边框';

    Widget form(BuildContext ctx, StateSetter setLocal) {
      final scheme = Theme.of(ctx).colorScheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isText)
            TextField(
              controller: controller,
              maxLines: 3,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: '文字',
                border: OutlineInputBorder(),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final color in _penColors)
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => setLocal(() => argb = color),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Color(color),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: argb == color
                            ? scheme.primary
                            : scheme.outlineVariant,
                        width: argb == color ? 2 : 1,
                      ),
                    ),
                  ),
                ),
              IconButton.filledTonal(
                tooltip: '自定义颜色',
                onPressed: () async {
                  final picked = desktop
                      ? await _showColorDialog(Color(argb))
                      : await _showColorSheet(Color(argb));
                  if (picked != null && ctx.mounted) {
                    setLocal(() => argb = picked.toARGB32());
                  }
                },
                icon: const Icon(Icons.palette_outlined, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            isText ? '字号 ${size.round()}' : '粗细 ${size.round()}',
            style: Theme.of(ctx).textTheme.labelMedium,
          ),
          Slider(
            min: isText ? 12 : 2,
            max: isText ? 72 : 40,
            divisions: isText ? 60 : 38,
            value: size.clamp(isText ? 12 : 2, isText ? 72 : 40).toDouble(),
            onChanged: (value) => setLocal(() => size = value),
          ),
        ],
      );
    }

    if (!mounted) return;
    final Future<bool?> pending = desktop
        ? showDialog<bool>(
            context: context,
            builder: (ctx) => StatefulBuilder(
              builder: (ctx, setLocal) => AlertDialog(
                title: Text(title),
                content: SizedBox(
                  width: 360,
                  child: SingleChildScrollView(child: form(ctx, setLocal)),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('应用'),
                  ),
                ],
              ),
            ),
          )
        : showModalBottomSheet<bool>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            useSafeArea: true,
            showDragHandle: true,
            builder: (ctx) => StatefulBuilder(
              builder: (ctx, setLocal) => ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.82,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    0,
                    20,
                    16 + MediaQuery.viewInsetsOf(ctx).bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(title, style: Theme.of(ctx).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Flexible(
                        child: SingleChildScrollView(
                          child: form(ctx, setLocal),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('取消'),
                          ),
                          const Spacer(),
                          FilledButton(
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: const Text('应用'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
    final result = await pending;
    content = controller.text.trim();
    controller.dispose();
    if (result != true || !mounted) return;
    final BoardItem next = switch (selected) {
      BoardStroke stroke => BoardStroke(
        points: stroke.points,
        argb: argb,
        width: size,
        kind: stroke.kind,
        eventTimes: stroke.eventTimes,
        timeMs: stroke.timeMs,
        durationMs: stroke.durationMs,
      ),
      BoardText text => BoardText(
        position: text.position,
        text: content.isEmpty ? text.text : content,
        argb: argb,
        size: size,
        width: text.width,
        timeMs: text.timeMs,
        durationMs: text.durationMs,
      ),
      BoardShape shape => BoardShape(
        rect: shape.rect,
        kind: shape.kind,
        argb: argb,
        width: size,
        rotation: shape.rotation,
        timeMs: shape.timeMs,
        durationMs: shape.durationMs,
      ),
      BoardImage image => image,
    };
    draft.replace(selected, next);
    setState(() => _selected = next);
    _markDirty();
  }

  Widget _buildSaveButton() {
    final submit = widget.submit;
    final busyLabel = submit == null ? '保存中' : '提交中';
    final idleLabel = submit?.label ?? '保存';
    return Material(
      elevation: 0,
      color: Theme.of(context).colorScheme.primary,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        key: const ValueKey('board-save'),
        borderRadius: BorderRadius.circular(24),
        onTap: _saving ? null : _save,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_saving)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              else
                Icon(
                  submit == null ? Icons.save_alt : Icons.send,
                  size: 18,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              const SizedBox(width: 6),
              Text(
                _saving ? busyLabel : idleLabel,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildZoomPill() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    decoration: _panelDecoration(),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: '缩小',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.remove, size: 18),
          onPressed: () => _zoomBy(1 / 1.25),
        ),
        Text(
          '${(_scale * 100).round()}%',
          style: Theme.of(context).textTheme.labelMedium,
        ),
        IconButton(
          tooltip: '放大',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.add, size: 18),
          onPressed: () => _zoomBy(1.25),
        ),
        IconButton(
          tooltip: '适应画板',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.fit_screen_outlined, size: 18),
          onPressed: _fitView,
        ),
      ],
    ),
  );

  void _zoomBy(double factor, {Offset? focal}) {
    final draft = _draft;
    if (draft == null) return;
    final area = _lastArea;
    if (area == null) return;
    final center = focal ?? Offset(area.width / 2, area.height / 2);
    final next = (_scale * factor).clamp(0.25, 6.0);
    final pagePoint = (center - _offset) / _scale;
    setState(() {
      _scale = next;
      _offset = center - pagePoint * next;
    });
  }

  void _fitView() {
    final draft = _draft;
    final area = _lastArea;
    if (draft == null || area == null) return;
    final scale = math.min(
      area.width / draft.size.width,
      area.height / draft.size.height,
    );
    setState(() {
      _scale = scale;
      _offset = Offset(
        (area.width - draft.size.width * scale) / 2,
        (area.height - draft.size.height * scale) / 2,
      );
    });
  }

  Widget _buildCanvasArea() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = constraints.biggest;
        final draft = _draftFor(area);
        final areaChanged = _lastArea != null && _lastArea != area;
        _lastArea = area;
        if (_lastPage != draft.size || areaChanged) {
          _lastPage = draft.size;
          final scale = math.min(
            area.width / draft.size.width,
            area.height / draft.size.height,
          );
          _scale = scale;
          _offset = Offset(
            (area.width - draft.size.width * scale) / 2,
            (area.height - draft.size.height * scale) / 2,
          );
        }
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) => _onPointerDown(event, draft),
          onPointerMove: (event) => _onPointerMove(event, draft),
          onPointerUp: (event) => _onPointerUp(event, draft),
          onPointerCancel: (event) => _onPointerUp(event, draft),
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              final factor = math.exp(-event.scrollDelta.dy * 0.0015);
              _zoomBy(factor, focal: event.localPosition);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _BoardSurfacePainter(
                  draft: draft,
                  scale: _scale,
                  offset: _offset,
                  livePoints: List<Offset>.of(_livePoints),
                  liveColor: _color,
                  liveWidth: _penWidth,
                  liveKind: _strokeKind,
                  previewShape: _shapeStart != null && _shapeCurrent != null
                      ? BoardShape(
                          rect: Rect.fromPoints(_shapeStart!, _shapeCurrent!),
                          kind: _shapeKind,
                          argb: _color,
                          width: _penWidth,
                        )
                      : null,
                  selected: _selected,
                  eraserPoint: _eraserPoint,
                  eraserRadius: _eraserSize / 2,
                ),
              ),
              if (draft.isEmpty && _livePoints.isEmpty && _shapeStart == null)
                IgnorePointer(
                  child: Center(
                    child: Text(
                      '在这里写下你的问题',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Offset _toPage(Offset local) => (local - _offset) / _scale;

  bool _inside(Offset local, BoardDraft draft) {
    final rect = Rect.fromLTWH(
      _offset.dx,
      _offset.dy,
      draft.size.width * _scale,
      draft.size.height * _scale,
    );
    return rect.contains(local);
  }

  void _onPointerDown(PointerDownEvent event, BoardDraft draft) {
    if (_saving) return;
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length == 1) {
      if (!_inside(event.localPosition, draft)) return;
      _activePointer = event.pointer;
      _pointerEpoch = DateTime.now().millisecondsSinceEpoch;
      _pointerStamp = event.timeStamp;
      final point = _toPage(event.localPosition);
      if (_tool == _Tool.pan) {
        _panStart = event.localPosition;
        _panOrigin = _offset;
        return;
      }
      if (_tool == _Tool.select) {
        final handle = _hitResizeHandle(point);
        if (handle != null) {
          _beginResize(handle, point, draft);
        } else {
          _beginSelect(point, draft);
        }
        return;
      }
      if (_tool == _Tool.eraser) {
        _eraserPoint = point;
        draft.beginEdit();
        setState(() => draft.eraseAt(point, _eraserSize / 2));
        _markDirty();
        return;
      }
      if (_tool == _Tool.text) {
        _activePointer = null;
        _askText(point);
        return;
      }
      if (_tool == _Tool.rectangle ||
          _tool == _Tool.oval ||
          _tool == _Tool.triangle) {
        setState(() {
          _shapeStart = point;
          _shapeCurrent = point;
        });
        return;
      }
      _strokeStart = point;
      _strokeStartMs = _nowMs();
      setState(() {
        _livePoints
          ..clear()
          ..add(point);
        _liveTimes
          ..clear()
          ..add(_pointerEpoch);
      });
      return;
    }
    if (_pointers.length == 2) {
      _cancelStroke();
      final points = _pointers.values.toList();
      _pinchDistance = (points[0] - points[1]).distance;
      _pinchScale = _scale;
      _pinchOrigin = _offset;
      _pinchFocal = (points[0] + points[1]) / 2;
    }
  }

  void _onPointerMove(PointerMoveEvent event, BoardDraft draft) {
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length >= 2) {
      final points = _pointers.values.toList();
      final distance = (points[0] - points[1]).distance;
      if (_pinchDistance != null && _pinchDistance! > 0) {
        final scale = (_pinchScale * distance / _pinchDistance!).clamp(
          0.25,
          6.0,
        );
        final pageFocal = (_pinchFocal - _pinchOrigin) / _pinchScale;
        final focal = (points[0] + points[1]) / 2;
        setState(() {
          _scale = scale;
          _offset = focal - pageFocal * scale;
        });
      }
      return;
    }
    if (_activePointer != event.pointer || _saving) return;
    final point = _toPage(event.localPosition);
    if (_tool == _Tool.pan) {
      if (_panStart != null && _panOrigin != null) {
        setState(
          () => _offset = _panOrigin! + (event.localPosition - _panStart!),
        );
      }
      return;
    }
    if (_tool == _Tool.select) {
      if (_resizeHandle != null) {
        _resizeSelected(point, draft);
      } else {
        _moveSelected(point, draft);
      }
      return;
    }
    if (_tool == _Tool.eraser) {
      setState(() {
        _eraserPoint = point;
        draft.eraseAt(point, _eraserSize / 2);
      });
      _markDirty();
      return;
    }
    if (_tool == _Tool.rectangle ||
        _tool == _Tool.oval ||
        _tool == _Tool.triangle) {
      setState(() => _shapeCurrent = point);
      return;
    }
    if (_livePoints.isEmpty) return;
    if (_strokeKind == StrokeKind.line || _strokeKind == StrokeKind.dotted) {
      setState(() {
        _livePoints
          ..clear()
          ..add(_strokeStart ?? point)
          ..add(point);
      });
      return;
    }
    final last = _livePoints.last;
    if ((point - last).distance < 0.7) return;
    final time =
        _pointerEpoch + (event.timeStamp - _pointerStamp).inMilliseconds;
    setState(() {
      _livePoints.add(point);
      _liveTimes.add(time);
    });
  }

  void _onPointerUp(PointerEvent event, BoardDraft draft) {
    _pointers.remove(event.pointer);
    if (_pointers.length < 2) {
      _pinchDistance = null;
    }
    if (_activePointer != event.pointer) return;
    _activePointer = null;
    if (_tool == _Tool.pan) {
      _panStart = null;
      _panOrigin = null;
      return;
    }
    if (_tool == _Tool.select) {
      if (_resizeHandle != null) {
        draft.endEdit();
        _resizeHandle = null;
        _resizeBase = null;
      } else if (_movingBase != null) {
        draft.endEdit();
        _movingBase = null;
      }
      return;
    }
    if (_tool == _Tool.eraser) {
      draft.endEdit();
      setState(() => _eraserPoint = null);
      return;
    }
    if (_tool == _Tool.rectangle ||
        _tool == _Tool.oval ||
        _tool == _Tool.triangle) {
      final start = _shapeStart, end = _shapeCurrent;
      setState(() {
        _shapeStart = null;
        _shapeCurrent = null;
      });
      if (start == null || end == null) return;
      final rect = Rect.fromPoints(start, end);
      if (rect.width < 6 || rect.height < 6) return;
      draft.add(
        BoardShape(
          rect: rect,
          kind: _shapeKind,
          argb: _color,
          width: _penWidth,
          timeMs: _nowMs(),
        ),
      );
      _markDirty();
      return;
    }
    if (_livePoints.isEmpty) return;
    final duration = _recording
        ? math.max(1, _recordClock.elapsedMilliseconds - _strokeStartMs)
        : 0;
    final stroke = BoardStroke(
      points: List<Offset>.of(_livePoints),
      argb: _strokeKind == StrokeKind.highlighter
          ? (_color & 0x00FFFFFF) | 0x66000000
          : _color,
      width: _strokeKind == StrokeKind.highlighter
          ? _penWidth * 2.4
          : _penWidth,
      kind: _strokeKind,
      eventTimes: List<int>.of(_liveTimes),
      timeMs: _strokeStartMs,
      durationMs: duration,
    );
    setState(() {
      _livePoints.clear();
      _liveTimes.clear();
      _strokeStart = null;
      draft.add(stroke);
    });
    _markDirty();
  }

  void _cancelStroke() {
    _activePointer = null;
    _livePoints.clear();
    _liveTimes.clear();
    _strokeStart = null;
    _shapeStart = null;
    _shapeCurrent = null;
    if (mounted) setState(() {});
  }

  void _beginSelect(Offset point, BoardDraft draft) {
    final hit = _hitTest(point, draft);
    setState(() => _selected = hit);
    if (hit == null) return;
    _movingBase = hit;
    _movingFrom = point;
    draft.beginEdit();
  }

  void _moveSelected(Offset point, BoardDraft draft) {
    final base = _movingBase;
    if (base == null) return;
    final delta = point - _movingFrom;
    if (delta == Offset.zero) return;
    final next = base.shifted(delta);
    final index = draft.items.indexOf(_selected!);
    if (index < 0) return;
    draft.replace(_selected!, next);
    setState(() => _selected = next);
  }

  _ResizeHandle? _hitResizeHandle(Offset point) {
    final selected = _selected;
    if (selected == null) return null;
    final bounds = _displayBounds(selected);
    final tolerance = 14 / _scale;
    if (selected is BoardText) {
      final handle = Offset(bounds.right, bounds.center.dy);
      return (point - handle).distance <= tolerance
          ? _ResizeHandle.textWidth
          : null;
    }
    final rotateHandle = Offset(bounds.center.dx, bounds.top - 24 / _scale);
    if ((point - rotateHandle).distance <= tolerance) {
      return _ResizeHandle.rotate;
    }
    final corners = <_ResizeHandle, Offset>{
      _ResizeHandle.topLeft: bounds.topLeft,
      _ResizeHandle.topRight: bounds.topRight,
      _ResizeHandle.bottomLeft: bounds.bottomLeft,
      _ResizeHandle.bottomRight: bounds.bottomRight,
    };
    for (final entry in corners.entries) {
      if ((point - entry.value).distance <= tolerance) return entry.key;
    }
    return null;
  }

  void _beginResize(_ResizeHandle handle, Offset point, BoardDraft draft) {
    final selected = _selected;
    if (selected == null) return;
    if (handle == _ResizeHandle.rotate) {
      _rotateCenter = _displayBounds(selected).center;
      _rotateStartAngle = math.atan2(
        point.dy - _rotateCenter.dy,
        point.dx - _rotateCenter.dx,
      );
      _rotateBaseRotation = switch (selected) {
        BoardShape shape => shape.rotation,
        BoardImage image => image.rotation,
        _ => 0,
      };
    }
    setState(() {
      _resizeHandle = handle;
      _resizeBase = selected;
      _movingBase = null;
    });
    draft.beginEdit();
  }

  void _resizeSelected(Offset point, BoardDraft draft) {
    final base = _resizeBase;
    final handle = _resizeHandle;
    final current = _selected;
    if (base == null || handle == null || current == null) return;

    if (base is BoardText && handle == _ResizeHandle.textWidth) {
      final next = BoardText(
        position: base.position,
        text: base.text,
        argb: base.argb,
        size: base.size,
        width: math.max(24.0, point.dx - base.position.dx),
        timeMs: base.timeMs,
        durationMs: base.durationMs,
      );
      draft.replace(current, next);
      setState(() => _selected = next);
      _markDirty();
      return;
    }

    if (handle == _ResizeHandle.rotate) {
      final start = math.atan2(
        point.dy - _rotateCenter.dy,
        point.dx - _rotateCenter.dx,
      );
      final delta = start - _rotateStartAngle;
      final next = switch (base) {
        BoardShape shape => BoardShape(
          rect: shape.rect,
          kind: shape.kind,
          argb: shape.argb,
          width: shape.width,
          rotation: _rotateBaseRotation + delta,
          timeMs: shape.timeMs,
          durationMs: shape.durationMs,
        ),
        BoardImage image => BoardImage(
          rect: image.rect,
          bytes: image.bytes,
          name: image.name,
          image: image.image,
          rotation: _rotateBaseRotation + delta,
          timeMs: image.timeMs,
          durationMs: image.durationMs,
        ),
        BoardStroke stroke => _rotateStroke(stroke, _rotateCenter, delta),
        BoardText text => text,
      };
      draft.replace(current, next);
      setState(() => _selected = next);
      _markDirty();
      return;
    }

    final from = base.bounds();
    final anchor = switch (handle) {
      _ResizeHandle.topLeft => from.bottomRight,
      _ResizeHandle.topRight => from.bottomLeft,
      _ResizeHandle.bottomLeft => from.topRight,
      _ResizeHandle.bottomRight => from.topLeft,
      _ResizeHandle.textWidth => from.bottomRight,
      _ResizeHandle.rotate => from.bottomRight,
    };
    var to = Rect.fromPoints(anchor, point);
    if (to.width < 16) {
      to = handle == _ResizeHandle.topLeft || handle == _ResizeHandle.bottomLeft
          ? Rect.fromLTRB(to.right - 16, to.top, to.right, to.bottom)
          : Rect.fromLTRB(to.left, to.top, to.left + 16, to.bottom);
    }
    if (to.height < 16) {
      to = handle == _ResizeHandle.topLeft || handle == _ResizeHandle.topRight
          ? Rect.fromLTRB(to.left, to.bottom - 16, to.right, to.bottom)
          : Rect.fromLTRB(to.left, to.top, to.right, to.top + 16);
    }
    final next = _scaledItem(base, from, to);
    draft.replace(current, next);
    setState(() => _selected = next);
    _markDirty();
  }

  BoardItem _scaledItem(BoardItem base, Rect from, Rect to) {
    final sx = to.width / math.max(1, from.width);
    final sy = to.height / math.max(1, from.height);
    final strokeScale = math.max(sx, sy).clamp(0.2, 8.0);
    Offset mapPoint(Offset point) => Offset(
      to.left + (point.dx - from.left) * sx,
      to.top + (point.dy - from.top) * sy,
    );
    Rect mapRect(Rect rect) => Rect.fromLTRB(
      to.left + (rect.left - from.left) * sx,
      to.top + (rect.top - from.top) * sy,
      to.left + (rect.right - from.left) * sx,
      to.top + (rect.bottom - from.top) * sy,
    );
    return switch (base) {
      BoardStroke stroke => BoardStroke(
        points: [for (final point in stroke.points) mapPoint(point)],
        argb: stroke.argb,
        width: (stroke.width * strokeScale).clamp(0.5, 256.0),
        kind: stroke.kind,
        eventTimes: stroke.eventTimes,
        timeMs: stroke.timeMs,
        durationMs: stroke.durationMs,
      ),
      BoardShape shape => BoardShape(
        rect: mapRect(shape.rect),
        kind: shape.kind,
        argb: shape.argb,
        width: (shape.width * strokeScale).clamp(0.5, 256.0),
        rotation: shape.rotation,
        timeMs: shape.timeMs,
        durationMs: shape.durationMs,
      ),
      BoardImage image => BoardImage(
        rect: mapRect(image.rect),
        bytes: image.bytes,
        name: image.name,
        image: image.image,
        rotation: image.rotation,
        timeMs: image.timeMs,
        durationMs: image.durationMs,
      ),
      BoardText text => text,
    };
  }

  BoardStroke _rotateStroke(BoardStroke stroke, Offset center, double radians) {
    final cos = math.cos(radians), sin = math.sin(radians);
    Offset rotate(Offset point) {
      final d = point - center;
      return center + Offset(d.dx * cos - d.dy * sin, d.dx * sin + d.dy * cos);
    }

    return BoardStroke(
      points: [for (final point in stroke.points) rotate(point)],
      argb: stroke.argb,
      width: stroke.width,
      kind: stroke.kind,
      eventTimes: stroke.eventTimes,
      timeMs: stroke.timeMs,
      durationMs: stroke.durationMs,
    );
  }

  BoardItem? _hitTest(Offset point, BoardDraft draft) {
    for (final item in draft.items.reversed) {
      switch (item) {
        case BoardStroke stroke:
          if (_hitStroke(stroke, point)) return stroke;
        case BoardText _:
          if (item.bounds().contains(point)) return item;
        case BoardShape shape:
          final local = _unrotatePoint(
            point,
            shape.rect.center,
            shape.rotation,
          );
          if (shape.rect.inflate(shape.width / 2 + 4).contains(local)) {
            return item;
          }
        case BoardImage image:
          final local = _unrotatePoint(
            point,
            image.rect.center,
            image.rotation,
          );
          if (image.rect.contains(local)) return item;
      }
    }
    return null;
  }

  bool _hitStroke(BoardStroke stroke, Offset point) {
    final threshold = stroke.width / 2 + 8;
    if (stroke.points.length == 1) {
      return (stroke.points.first - point).distance <= threshold;
    }
    for (var i = 1; i < stroke.points.length; i++) {
      if (_distanceToSegment(point, stroke.points[i - 1], stroke.points[i]) <=
          threshold) {
        return true;
      }
    }
    return false;
  }

  double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final length = ab.distanceSquared;
    if (length <= 0) return (p - a).distance;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / length)
        .clamp(0.0, 1.0)
        .toDouble();
    return (p - (a + ab * t)).distance;
  }

  Widget _buildSideRail() {
    return Container(
      key: const ValueKey('board-tools-side'),
      width: 62,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: _panelDecoration(),
      child: SingleChildScrollView(
        child: Column(
          children: [
            _railIcon(
              Icons.undo,
              '撤销',
              _undo,
              enabled: _draft?.canUndo ?? false,
            ),
            _railIcon(
              Icons.redo,
              '重做',
              _redo,
              enabled: _draft?.canRedo ?? false,
            ),
            _divider(),
            _railIcon(
              Icons.near_me_outlined,
              '选择',
              () => setState(() {
                _tool = _Tool.select;
                _panel = _Panel.none;
              }),
              selected: _tool == _Tool.select,
            ),
            _railIcon(
              Icons.pan_tool_outlined,
              '移动画板',
              () => setState(() {
                _tool = _Tool.pan;
                _panel = _Panel.none;
              }),
              selected: _tool == _Tool.pan,
            ),
            _divider(),
            _railIcon(
              Icons.edit_outlined,
              '画笔',
              () => setState(() {
                _tool = _Tool.pen;
                _panel = _Panel.pen;
              }),
              selected: _tool == _Tool.pen,
            ),
            _railIcon(
              Icons.auto_fix_normal,
              '橡皮',
              () => setState(() {
                _tool = _Tool.eraser;
                _panel = _Panel.eraser;
              }),
              selected: _tool == _Tool.eraser,
            ),
            _railIcon(
              Icons.add_box_outlined,
              '插入',
              () => setState(() => _panel = _Panel.add),
              selected: _panel == _Panel.add,
            ),
            _railIcon(
              Icons.format_color_fill,
              '背景',
              () => setState(() => _panel = _Panel.background),
              selected: _panel == _Panel.background,
            ),
            _railIcon(Icons.crop_outlined, '裁剪', _openRecordingCrop),
            _railIcon(
              Icons.delete_sweep_outlined,
              '清空',
              _clear,
              enabled: _draft?.isEmpty == false,
            ),
            _divider(),
            _railIcon(
              Icons.fiber_manual_record,
              '录制',
              () => setState(() => _panel = _Panel.record),
              selected: _panel == _Panel.record || _recording,
              danger: _recording,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomRail({required bool compact}) {
    final actions = <Widget>[
      _railIcon(Icons.undo, '撤销', _undo, enabled: _draft?.canUndo ?? false),
      _railIcon(Icons.redo, '重做', _redo, enabled: _draft?.canRedo ?? false),
      _railIcon(
        Icons.near_me_outlined,
        '选择',
        () => setState(() {
          _tool = _Tool.select;
          _panel = _Panel.none;
        }),
        selected: _tool == _Tool.select,
      ),
      _railIcon(
        Icons.pan_tool_outlined,
        '移动画板',
        () => setState(() {
          _tool = _Tool.pan;
          _panel = _Panel.none;
        }),
        selected: _tool == _Tool.pan,
      ),
      _railIcon(
        Icons.edit_outlined,
        '画笔',
        () => setState(() {
          _tool = _Tool.pen;
          _panel = _Panel.pen;
        }),
        selected: _tool == _Tool.pen,
      ),
      _railIcon(
        Icons.auto_fix_normal,
        '橡皮',
        () => setState(() {
          _tool = _Tool.eraser;
          _panel = _Panel.eraser;
        }),
        selected: _tool == _Tool.eraser,
      ),
      _railIcon(
        Icons.add_box_outlined,
        '插入',
        () => setState(() => _panel = _Panel.add),
        selected: _panel == _Panel.add,
      ),
      _railIcon(
        Icons.format_color_fill,
        '背景',
        () => setState(() => _panel = _Panel.background),
        selected: _panel == _Panel.background,
      ),
      _railIcon(Icons.crop_outlined, '裁剪', _openRecordingCrop),
      _railIcon(
        Icons.delete_sweep_outlined,
        '清空',
        _clear,
        enabled: _draft?.isEmpty == false,
      ),
      _railIcon(
        Icons.fiber_manual_record,
        '录制',
        () => setState(() => _panel = _Panel.record),
        selected: _panel == _Panel.record || _recording,
        danger: _recording,
      ),
    ];
    return Container(
      key: const ValueKey('board-tools-bottom'),
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: _panelDecoration(),
      child: compact
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: actions.take(6).toList(),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: actions.skip(6).toList(),
                ),
              ],
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: actions),
            ),
    );
  }

  Widget _buildPanel({required bool vertical}) {
    final children = <Widget>[];
    switch (_panel) {
      case _Panel.none:
        return const SizedBox.shrink();
      case _Panel.pen:
        children.addAll([
          _panelTitle('画笔'),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _typeChip(
                '手写',
                Icons.gesture,
                _strokeKind == StrokeKind.free,
                () => setState(() {
                  _strokeKind = StrokeKind.free;
                  _tool = _Tool.pen;
                }),
              ),
              _typeChip(
                '直线',
                Icons.horizontal_rule,
                _strokeKind == StrokeKind.line,
                () => setState(() {
                  _strokeKind = StrokeKind.line;
                  _tool = _Tool.pen;
                }),
              ),
              _typeChip(
                '虚线',
                Icons.more_horiz,
                _strokeKind == StrokeKind.dotted,
                () => setState(() {
                  _strokeKind = StrokeKind.dotted;
                  _tool = _Tool.pen;
                }),
              ),
              _typeChip(
                '荧光笔',
                Icons.border_color_outlined,
                _strokeKind == StrokeKind.highlighter,
                () => setState(() {
                  _strokeKind = StrokeKind.highlighter;
                  _tool = _Tool.pen;
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _sizeRow(_penWidths, _penWidth, (value) {
            setState(() => _penWidth = value);
          }),
          const SizedBox(height: 8),
          _colorRow(),
        ]);
      case _Panel.eraser:
        children.addAll([
          _panelTitle('橡皮'),
          _sizeRow(_eraserSizes, _eraserSize, (value) {
            setState(() => _eraserSize = value);
          }),
        ]);
      case _Panel.add:
        children.addAll([
          _panelTitle('插入'),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _typeChip(
                '相册',
                Icons.photo_library_outlined,
                false,
                () => _insertImage(ImageSource.gallery),
              ),
              _typeChip(
                '拍照',
                Icons.photo_camera_outlined,
                false,
                () => _insertImage(ImageSource.camera),
              ),
              _typeChip(
                '文字',
                Icons.text_fields,
                _tool == _Tool.text,
                () => setState(() {
                  _tool = _Tool.text;
                  _panel = _Panel.none;
                }),
              ),
              _typeChip(
                '矩形',
                Icons.crop_square,
                _tool == _Tool.rectangle,
                () => setState(() {
                  _tool = _Tool.rectangle;
                  _shapeKind = BoardShapeKind.rectangle;
                  _panel = _Panel.none;
                }),
              ),
              _typeChip(
                '椭圆',
                Icons.circle_outlined,
                _tool == _Tool.oval,
                () => setState(() {
                  _tool = _Tool.oval;
                  _shapeKind = BoardShapeKind.oval;
                  _panel = _Panel.none;
                }),
              ),
              _typeChip(
                '三角形',
                Icons.change_history,
                _tool == _Tool.triangle,
                () => setState(() {
                  _tool = _Tool.triangle;
                  _shapeKind = BoardShapeKind.triangle;
                  _panel = _Panel.none;
                }),
              ),
            ],
          ),
        ]);
      case _Panel.background:
        children.addAll([
          _panelTitle('背景'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final color in _backgroundColors) _backgroundColorDot(color),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _typeChip(
                '纯色',
                Icons.crop_din,
                _draft?.ruling == PaperRuling.plain,
                () => _draft?.setBackground(paper: PaperRuling.plain),
              ),
              _typeChip(
                '横线',
                Icons.format_align_left,
                _draft?.ruling == PaperRuling.horizontal,
                () => _draft?.setBackground(
                  paper: PaperRuling.horizontal,
                  line: _lineColor,
                ),
              ),
              _typeChip(
                '网格',
                Icons.grid_on,
                _draft?.ruling == PaperRuling.grid,
                () => _draft?.setBackground(
                  paper: PaperRuling.grid,
                  line: _lineColor,
                ),
              ),
            ],
          ),
        ]);
      case _Panel.record:
        final ms = _recordClock.elapsedMilliseconds;
        children.addAll([
          _panelTitle('录制'),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.tonalIcon(
                onPressed: _toggleRecording,
                icon: Icon(
                  _recording
                      ? Icons.stop_circle_outlined
                      : Icons.fiber_manual_record,
                ),
                label: Text(_recording ? '停止' : '开始录制'),
              ),
              const SizedBox(width: 8),
              Text(
                '${(ms ~/ 60000).toString().padLeft(2, '0')}:'
                '${((ms ~/ 1000) % 60).toString().padLeft(2, '0')}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _typeChip(
                _audioRecording ? '录音中' : '录音',
                Icons.mic_none,
                _audioRecording,
                _toggleAudio,
              ),
              const SizedBox(width: 8),
              if (_audioBytes != null)
                Text(
                  '已录 ${(_audioDurationMs / 1000).toStringAsFixed(1)}s',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _openRecordingCrop,
            icon: const Icon(Icons.crop_outlined, size: 18),
            label: const Text('裁剪录制'),
          ),
        ]);
    }
    return Container(
      constraints: BoxConstraints(maxWidth: vertical ? 240 : 520),
      padding: const EdgeInsets.all(12),
      decoration: _panelDecoration(),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  Widget _panelTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _typeChip(
    String label,
    IconData icon,
    bool selected,
    VoidCallback onTap,
  ) => Material(
    color: selected
        ? Theme.of(context).colorScheme.secondaryContainer
        : Colors.transparent,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected
                  ? Theme.of(context).colorScheme.onSecondaryContainer
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 5),
            Text(label, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
      ),
    ),
  );

  Widget _sizeRow(
    List<double> sizes,
    double current,
    ValueChanged<double> onSelected,
  ) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final size in sizes)
        Tooltip(
          message: '粗细 ${size.round()}',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => onSelected(size),
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: size == current
                    ? Theme.of(context).colorScheme.secondaryContainer
                    : Colors.transparent,
              ),
              child: Container(
                width: _dotSize(size),
                height: _dotSize(size),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
    ],
  );

  double _dotSize(double size) => (size * 0.9).clamp(4.0, 22.0);

  Widget _colorRow() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final color in _penColors) _penColorDot(color),
      Tooltip(
        message: '自定义颜色',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _pickColor,
          child: Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle),
            child: const Icon(Icons.colorize, size: 18),
          ),
        ),
      ),
    ],
  );

  Widget _penColorDot(int color) {
    final selected = _color == color;
    return Tooltip(
      message: '#${color.toRadixString(16).substring(2).toUpperCase()}',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => setState(() {
          _color = color;
          _tool = _Tool.pen;
          _panel = _Panel.pen;
        }),
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Colors.transparent,
              width: 2,
            ),
          ),
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Color(color),
              shape: BoxShape.circle,
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _backgroundColorDot(int color) {
    final selected = _draft?.backgroundColor == color;
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: () => _draft?.setBackground(color: color),
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Colors.transparent,
            width: 2,
          ),
        ),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: Color(color),
            shape: BoxShape.circle,
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _railIcon(
    IconData icon,
    String tooltip,
    VoidCallback onTap, {
    bool selected = false,
    bool enabled = true,
    bool danger = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final color = !enabled
        ? scheme.onSurface.withValues(alpha: 0.3)
        : danger
        ? scheme.error
        : selected
        ? scheme.onSecondaryContainer
        : scheme.onSurfaceVariant;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? scheme.secondaryContainer : Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onTap : null,
          child: SizedBox.square(
            dimension: 42,
            child: Icon(icon, size: 20, color: color),
          ),
        ),
      ),
    );
  }

  Widget _divider() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: SizedBox(
      width: 28,
      height: 1,
      child: ColoredBox(color: Theme.of(context).colorScheme.outlineVariant),
    ),
  );

  BoxDecoration _panelDecoration() => BoxDecoration(
    color: Theme.of(context).colorScheme.surfaceContainerHigh,
    borderRadius: BorderRadius.circular(24),
    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    elevation: 0,
    color: Theme.of(context).colorScheme.surfaceContainerHigh,
    shape: CircleBorder(
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onPressed,
      child: Tooltip(
        message: tooltip,
        child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 22)),
      ),
    ),
  );
}

class _BoardSurfacePainter extends CustomPainter {
  const _BoardSurfacePainter({
    required this.draft,
    required this.scale,
    required this.offset,
    required this.livePoints,
    required this.liveColor,
    required this.liveWidth,
    required this.liveKind,
    required this.previewShape,
    required this.selected,
    required this.eraserPoint,
    required this.eraserRadius,
  });

  final BoardDraft draft;
  final double scale;
  final Offset offset;
  final List<Offset> livePoints;
  final int liveColor;
  final double liveWidth;
  final StrokeKind liveKind;
  final BoardShape? previewShape;
  final BoardItem? selected;
  final Offset? eraserPoint;
  final double eraserRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final pageRect = Rect.fromLTWH(
      offset.dx,
      offset.dy,
      draft.size.width * scale,
      draft.size.height * scale,
    );
    canvas.drawRect(pageRect, Paint()..color = const Color(0xFFFFFFFF));
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    canvas.clipRect(Offset.zero & draft.size);
    draft.paint(
      canvas,
      live: livePoints.isEmpty
          ? null
          : BoardStroke(
              points: List<Offset>.of(livePoints),
              argb: liveColor,
              width: liveWidth,
              kind: liveKind,
            ),
      previewShape: previewShape,
    );
    canvas.restore();
    if (selected case final item?) {
      final bounds = _displayBounds(item);
      final rect = Rect.fromLTWH(
        offset.dx + bounds.left * scale,
        offset.dy + bounds.top * scale,
        bounds.width * scale,
        bounds.height * scale,
      );
      final border = Paint()
        ..color = const Color(0xFF4797F3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawRect(rect, border);
      if (item is BoardText) {
        _drawResizeHandle(canvas, rect.centerRight);
      } else {
        _drawResizeHandle(canvas, rect.topLeft);
        _drawResizeHandle(canvas, rect.topRight);
        _drawResizeHandle(canvas, rect.bottomLeft);
        _drawResizeHandle(canvas, rect.bottomRight);
        final rotateCenter = Offset(rect.center.dx, rect.top - 24);
        canvas.drawLine(Offset(rect.center.dx, rect.top), rotateCenter, border);
        _drawResizeHandle(canvas, rotateCenter);
      }
    }
    canvas.drawRect(
      pageRect,
      Paint()
        ..color = const Color(0xFFDADCE0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    if (eraserPoint case final point?) {
      canvas.drawCircle(
        offset + point * scale,
        eraserRadius * scale,
        Paint()
          ..color = const Color(0x22000000)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        offset + point * scale,
        eraserRadius * scale,
        Paint()
          ..color = const Color(0x99000000)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  void _drawResizeHandle(Canvas canvas, Offset center) {
    final rect = Rect.fromCenter(center: center, width: 9, height: 9);
    canvas.drawRect(rect, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xFF4797F3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_BoardSurfacePainter oldDelegate) => true;
}
