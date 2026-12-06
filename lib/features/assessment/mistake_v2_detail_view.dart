import 'dart:collection';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/mcp/mcp_webview_registry.dart';
import '../../core/network/api_client.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/storage/session_manager.dart';
import '../../core/theme/app_theme.dart';
import '../../core/util/urls.dart';
import '../../core/web/app_webview_environment.dart';
import '../../core/web/image_preview_bridge.dart';
import '../../data/api/mistake_api.dart';
import '../../data/api/mistake_v2_api.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/image_preview.dart';
import '../study/teacher_share_micro_class_page.dart';

/// 错题详情（新版）：上「题目」、下「答案/讲解/笔记」的可拖拽分栏。
///
/// 顶部：有题目页时加载题目 WebView，自定义错题则展示题干图片。
/// 底部：像底部抽屉一样的答案面板，拖动把手可调整高度；
/// 三个 tab：我的答案 / 补充讲解 / 笔记。
class MistakeV2DetailView extends StatefulWidget {
  const MistakeV2DetailView({
    super.key,
    required this.itemId,
    required this.custom,
    this.fallbackStem = '',
    this.initialDetail,
    this.showAnalysis = true,
    this.showPanel = true,
    this.panelAxis = Axis.vertical,
    this.panelPlaceholder,
    this.panelFooter,
    this.initialPanelFraction = 0.42,
    this.detailLoader,
    this.noteScreenshotLoader,
  });

  final String itemId;
  final bool custom;
  final String fallbackStem;

  /// 复习练习中先隐藏答案与解析，交卷后再由用户主动查看。
  final bool showAnalysis;

  /// 练习页只保留题目区域，不展示答案面板。
  final bool showPanel;

  /// 答案面板相对题目的方向：详情页上下，练习页桌面端左右。
  final Axis panelAxis;

  /// 左右分栏且面板收起时，右侧占位内容（例如「点击显示答案查看」）。
  final Widget? panelPlaceholder;

  /// 答案面板底部附加内容（例如练习页的判题按钮）。
  final Widget? panelFooter;

  /// 答案面板初始高度占整体高度的比例。
  final double initialPanelFraction;

  /// 复习接口已经带回题目详情时直接使用，避免重复请求。
  final Map<String, dynamic>? initialDetail;

  /// 可选：替换详情 / 笔记截图加载（测试或复用）。
  final Future<Map<String, dynamic>?> Function(String itemId, bool custom)?
  detailLoader;
  final Future<String?> Function(String noteUrl)? noteScreenshotLoader;

  @override
  State<MistakeV2DetailView> createState() => _MistakeV2DetailViewState();
}

class _MistakeV2DetailViewState extends State<MistakeV2DetailView> {
  static const double _handleHeight = 22;
  static const double _minPanelHeight = 172;
  static const double _minQuestionHeight = 132;
  static const double _minPanelWidth = 320;
  static const double _minQuestionWidth = 360;

  bool _loading = true;
  String? _error;
  String? _questionError;
  Map<String, dynamic>? _detail;
  int _reloadKey = 0;

  /// 答案面板占整体高度的比例。拖动时只通知分栏重排，不重建题目/面板子树。
  late final ValueNotifier<double> _panelFraction;
  double _splitTotal = 0;
  double _splitMinPanel = _minPanelHeight;
  double _splitMaxPanel = 0;

  @override
  void initState() {
    super.initState();
    _panelFraction = ValueNotifier<double>(
      widget.initialPanelFraction.clamp(0.15, 0.8),
    );
    final initial = widget.initialDetail;
    if (initial != null) {
      _detail = initial;
      _loading = false;
      return;
    }
    _load();
  }

  @override
  void dispose() {
    _panelFraction.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final loader = widget.detailLoader;
      final detail = loader != null
          ? await loader(widget.itemId, widget.custom)
          : await MistakeV2Api.getDetail(widget.itemId, custom: widget.custom);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _questionError = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (widget.custom && widget.fallbackStem.isNotEmpty) {
        setState(() {
          _error = null;
          _loading = false;
        });
      } else {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  void _retry() {
    setState(() {
      _loading = true;
      _error = null;
      _questionError = null;
      _reloadKey++;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingView(text: '正在加载错题…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _retry);

    final detail = _detail;
    if (detail == null && (!widget.custom || widget.fallbackStem.isEmpty)) {
      return const EmptyView(text: '该错题详情暂不可用');
    }

    final data = _DetailData(detail, widget.fallbackStem);
    final question = _buildQuestionArea(data);

    if (!widget.showPanel) {
      final placeholder = widget.panelPlaceholder;
      if (widget.panelAxis == Axis.horizontal && placeholder != null) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final total = constraints.maxWidth;
            final maxPanel = math.max(
              _minPanelWidth,
              total - _minQuestionWidth - _handleHeight,
            );
            return ValueListenableBuilder<double>(
              valueListenable: _panelFraction,
              builder: (context, fraction, _) {
                final width = (fraction * total)
                    .clamp(_minPanelWidth, maxPanel)
                    .toDouble();
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: question),
                    SizedBox(width: width, child: placeholder),
                  ],
                );
              },
            );
          },
        );
      }
      return question;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontal = widget.panelAxis == Axis.horizontal;
        final total = horizontal ? constraints.maxWidth : constraints.maxHeight;
        final minPanel = horizontal ? _minPanelWidth : _minPanelHeight;
        final minQuestion = horizontal ? _minQuestionWidth : _minQuestionHeight;
        _splitTotal = total;
        _splitMinPanel = minPanel;
        _splitMaxPanel = math.max(
          minPanel,
          total - minQuestion - _handleHeight,
        );
        // 面板只创建一次；拖动时通过 ValueListenableBuilder 只更新尺寸，
        // 避免每帧重建 WebView 和答案面板，拖动手感才能跟得上指针。
        final panel = _AnswerPanel(
          data: data,
          noteScreenshotLoader: widget.noteScreenshotLoader,
          axis: widget.panelAxis,
          footer: widget.panelFooter,
          onDrag: _resizePanel,
        );

        return ValueListenableBuilder<double>(
          valueListenable: _panelFraction,
          builder: (context, fraction, _) {
            final extent = (fraction * _splitTotal)
                .clamp(minPanel, _splitMaxPanel)
                .toDouble();
            if (horizontal) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: question),
                  SizedBox(
                    key: const ValueKey('mistake-answer-panel'),
                    width: extent,
                    child: panel,
                  ),
                ],
              );
            }
            return Column(
              children: [
                Expanded(child: question),
                SizedBox(
                  key: const ValueKey('mistake-answer-panel'),
                  height: extent,
                  child: panel,
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _resizePanel(double delta) {
    final total = _splitTotal;
    if (total <= 0) return;
    final current = (_panelFraction.value * total).clamp(
      _splitMinPanel,
      _splitMaxPanel,
    );
    final next = (current - delta).clamp(_splitMinPanel, _splitMaxPanel);
    _panelFraction.value = next / total;
  }

  /// 上半部分：题目 WebView，或者自定义错题的题干图片。
  Widget _buildQuestionArea(_DetailData data) {
    if (data.hasQuestionPage) {
      final webViewError = AppWebViewEnvironment.initializationError;
      if (webViewError != null) return ErrorView(message: webViewError);
      if (_questionError != null) {
        return ErrorView(
          message: _questionError!,
          onRetry: () => setState(() {
            _questionError = null;
            _reloadKey++;
          }),
        );
      }
      return _questionWebView(data.qstPath);
    }

    if (data.stemImages.isEmpty) {
      return const EmptyView(
        icon: Icons.image_not_supported_outlined,
        text: '暂无题目图片',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        for (final url in data.stemImages)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showImagePreview(context, url: url),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: CachedNetworkImage(
                  imageUrl: imageDisplayUrl(absoluteOssUrl(url)),
                  fit: BoxFit.contain,
                  placeholder: (_, _) => const SizedBox(
                    height: 180,
                    child: Center(
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                  errorWidget: (_, _, _) => const SizedBox(
                    height: 120,
                    child: Center(child: Text('题目图片加载失败')),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _questionWebView(String qstPath) {
    final uri = Uri.parse(ApiClient.instance.resolveUrl(qstPath, null));
    final url = uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        'showAnalysis': widget.showAnalysis.toString(),
      },
    );
    final token = SessionManager.instance.session.token;
    return InAppWebView(
      key: ValueKey(_reloadKey),
      webViewEnvironment: AppWebViewEnvironment.instance,
      initialUrlRequest: URLRequest(
        url: WebUri(url.toString()),
        headers: token.isEmpty ? null : {'Authorization': 'Bearer $token'},
      ),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        supportZoom: true,
        transparentBackground: true,
      ),
      initialUserScripts: UnmodifiableListView<UserScript>([
        UserScript(
          source: imagePreviewScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
      ]),
      onWebViewCreated: (controller) {
        registerImagePreviewHandler(
          controller,
          context,
          tag: 'MistakeQuestion',
        );
        McpWebViewRegistry.instance.attach(
          controller,
          kind: 'mistake-question',
          title: '错题题目',
          url: url.toString(),
        );
      },
      onLoadStop: (controller, uri) {
        McpWebViewRegistry.instance.markLoaded(controller, url: uri);
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame == true && mounted) {
          setState(() => _questionError = '题目加载失败：${error.description}');
        }
      },
      onReceivedHttpError: (controller, request, response) {
        if (request.isForMainFrame == true &&
            (response.statusCode ?? 0) >= 400 &&
            mounted) {
          setState(
            () => _questionError = '题目加载失败（HTTP ${response.statusCode}）',
          );
        }
      },
    );
  }
}

/// 详情字段的只读视图，避免在 build 里反复取值。
class _DetailData {
  _DetailData(Map<String, dynamic>? detail, String fallbackStem)
    : raw = detail ?? const <String, dynamic>{},
      _fallbackStem = fallbackStem;

  final Map<String, dynamic> raw;
  final String _fallbackStem;

  static List<String> _strings(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Object>()
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static List<Map<String, dynamic>> _maps(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  String get qstPath => (raw['qstPath'] ?? '').toString();
  int get questionId => (raw['questionId'] as num?)?.toInt() ?? 0;
  String get note => (raw['note'] ?? '').toString().trim();
  List<String> get pictureNotes => _strings(raw['pictureNote']);
  List<Map<String, dynamic>> get answers => _maps(raw['answerInfos']);
  List<Map<String, dynamic>> get typicalRight =>
      _maps(raw['typicalRightAnswers']);
  List<Map<String, dynamic>> get typicalWrong =>
      _maps(raw['typicalErrorAnswers']);
  List<Map<String, dynamic>> get microClasses => [
    ..._maps(raw['microClassToQuestionList']),
    ..._maps(raw['microClassToStudentList']),
  ];
  List<Map<String, dynamic>> get qstFlows => _maps(raw['qstFlows']);

  bool get hasQuestionPage => qstPath.isNotEmpty && questionId > 0;

  List<String> get stemImages => <String>{
    if (_fallbackStem.isNotEmpty) _fallbackStem,
    ..._strings(raw['extraStems']),
  }.toList();
}

/// 底部答案面板：拖拽把手 + 三个 tab。
class _AnswerPanel extends StatelessWidget {
  const _AnswerPanel({
    required this.data,
    required this.noteScreenshotLoader,
    required this.axis,
    required this.onDrag,
    this.footer,
  });

  final _DetailData data;
  final Future<String?> Function(String noteUrl)? noteScreenshotLoader;
  final Axis axis;
  final ValueChanged<double> onDrag;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final micros = _dedupeMicros(data.microClasses);
    final horizontal = axis == Axis.horizontal;

    final content = Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.label,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            labelColor: scheme.primary,
            unselectedLabelColor: scheme.onSurfaceVariant,
            labelStyle: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            unselectedLabelStyle: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w500,
            ),
            tabs: const [
              Tab(text: '我的答案'),
              Tab(text: '补充讲解'),
              Tab(text: '笔记'),
            ],
          ),
        ),
        Expanded(
          child: SafeArea(
            top: false,
            child: TabBarView(
              children: [
                _MyAnswerTab(answers: data.answers, flows: data.qstFlows),
                SupplementTab(
                  micros: micros,
                  typicalRight: data.typicalRight,
                  typicalWrong: data.typicalWrong,
                ),
                _MistakeNoteTab(
                  noteUrl: data.note,
                  pictures: data.pictureNotes,
                  screenshotLoader: noteScreenshotLoader,
                ),
              ],
            ),
          ),
        ),
        ?footer,
      ],
    );

    return DefaultTabController(
      length: 3,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: horizontal
              ? const BorderRadius.horizontal(left: Radius.circular(24))
              : const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: horizontal
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PanelDragHandle(axis: axis, onDrag: onDrag),
                  Expanded(child: content),
                ],
              )
            : Column(
                children: [
                  _PanelDragHandle(axis: axis, onDrag: onDrag),
                  Expanded(child: content),
                ],
              ),
      ),
    );
  }

  static List<Map<String, dynamic>> _dedupeMicros(
    List<Map<String, dynamic>> source,
  ) {
    final seen = <String>{};
    return source.where((item) {
      final address = (item['address'] ?? '').toString().trim();
      if (address.isEmpty) return false;
      return seen.add(address);
    }).toList();
  }
}

class _PanelDragHandle extends StatelessWidget {
  const _PanelDragHandle({required this.axis, required this.onDrag});

  final Axis axis;
  final ValueChanged<double> onDrag;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final horizontal = axis == Axis.horizontal;
    return MouseRegion(
      cursor: horizontal
          ? SystemMouseCursors.resizeLeftRight
          : SystemMouseCursors.resizeUpDown,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragUpdate: horizontal
            ? null
            : (details) => onDrag(details.delta.dy),
        onHorizontalDragUpdate: horizontal
            ? (details) => onDrag(details.delta.dx)
            : null,
        child: Semantics(
          label: horizontal ? '拖动调整答案面板宽度' : '拖动调整答案面板高度',
          child: SizedBox(
            key: const ValueKey('mistake-answer-panel-handle'),
            width: horizontal ? _MistakeV2DetailViewState._handleHeight : null,
            height: horizontal ? null : _MistakeV2DetailViewState._handleHeight,
            child: Center(
              child: Container(
                width: horizontal ? 4 : 38,
                height: horizontal ? 38 : 4,
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MyAnswerTab extends StatelessWidget {
  const _MyAnswerTab({required this.answers, required this.flows});

  final List<Map<String, dynamic>> answers;
  final List<Map<String, dynamic>> flows;

  @override
  Widget build(BuildContext context) {
    if (answers.isEmpty) {
      return const EmptyView(icon: Icons.edit_note_rounded, text: '这道题还没有作答记录');
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      itemCount: answers.length,
      itemBuilder: (context, index) => AnswerEntry(
        info: answers[index],
        index: index,
        total: answers.length,
        flows: flows,
      ),
    );
  }
}

class AnswerEntry extends StatelessWidget {
  const AnswerEntry({
    super.key,
    required this.info,
    required this.index,
    required this.total,
    required this.flows,
    this.trailing,
    this.emptyText = '未作答',
    this.hideWhenEmpty = false,
  });

  final Map<String, dynamic> info;
  final int index;
  final int total;
  final List<Map<String, dynamic>> flows;

  /// 没有任何作答/订正内容时整块隐藏（测评里未作答的题用）。
  final bool hideWhenEmpty;

  /// 右上角附加信息（测评里用来放「实得 / 满分」）。
  final Widget? trailing;

  /// 没有作答时的占位文案。
  final String emptyText;

  static List<String> _values(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Object>()
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static bool _looksJudge(List<String> values) {
    if (values.isEmpty) return false;
    const judgeValues = {
      '对',
      '错',
      '正确',
      '错误',
      '√',
      '×',
      '✓',
      '✗',
      'T',
      'F',
      'TRUE',
      'FALSE',
    };
    return values.every(
      (value) => judgeValues.contains(value.trim().toUpperCase()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final number = (info['number'] as num?)?.toInt() ?? (index + 1);
    final mine = _values(info['examAnswers']);
    final mineComments = _values(info['examComments']);
    final revised = _values(info['revisingAnswers']);
    final revisedComments = _values(info['revisingComments']);

    final flow = index < flows.length
        ? flows[index]
        : (flows.isNotEmpty ? flows.first : null);
    // 小标题用大题里的小题号；answerList 的 number 是「第几空」，会重复
    final flowNumber = (flow?['number'] as num?)?.toInt();
    final titleNumber = flowNumber ?? number;
    final qstType = (flow?['qstType'] as num?)?.toInt() ?? 0;
    var options = _values(flow?['options']);
    if (options.isEmpty &&
        (qstType == 3 || _looksJudge(mine) || _looksJudge(revised))) {
      options = const ['对', '错'];
    }
    final grading = mineComments.isNotEmpty ? mineComments : revisedComments;

    // 订正答案只展示订正后的选项（不重复铺一遍全部选项），
    // 对错仍然按正确答案比较后打勾/叉。
    final revisedIsChoice =
        options.isNotEmpty &&
        revised.isNotEmpty &&
        revised.every((value) => !isImageUrl(value));
    final revisedOptions = revisedIsChoice
        ? revised.toSet().toList()
        : const <String>[];
    final revisedCommentsToShow = revisedIsChoice || revised.isEmpty
        ? const <String>[]
        : revisedComments;


    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (total > 1 || trailing != null) ...[
            Row(
              children: [
                if (total > 1)
                  Text(
                    '第 $titleNumber 问',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                const Spacer(),
                ?trailing,
              ],
            ),
            const SizedBox(height: 10),
          ],
          _AnswerSection(
            label: '答案',
            values: mine,
            comments: mineComments,
            options: options,
            emptyText: emptyText,
          ),
          const SizedBox(height: 14),
          _AnswerSection(
            label: '订正答案',
            values: revised,
            comments: revisedCommentsToShow,
            grading: grading,
            options: revisedOptions,
            emptyText: emptyText,
          ),
        ],
      ),
    );
  }
}

class _AnswerSection extends StatelessWidget {
  const _AnswerSection({
    required this.label,
    required this.values,
    required this.comments,
    this.grading = const [],
    this.options = const [],
    this.emptyText = '未作答',
  });

  final String label;
  final String emptyText;
  final List<String> values;
  final List<String> comments;

  /// 用于判断对错的批改结果；为空时退回 [comments]。
  final List<String> grading;

  /// 选择题/判断题的完整选项（包含没选的）。
  final List<String> options;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        AnswerContent(
          values: values,
          comments: comments,
          grading: grading,
          options: options,
          emptyText: emptyText,
        ),
      ],
    );
  }
}

/// 一条待展示的答案媒体：answer 是答案图，comment 是叠在上面的批改 PNG。
class _AnswerMedia {
  const _AnswerMedia({this.answer, this.comment});

  final String? answer;
  final String? comment;
}

/// 答案内容：把批改 PNG 按索引叠到对应答案图上，文字选项/批注单独展示。
class AnswerContent extends StatelessWidget {
  const AnswerContent({
    super.key,
    required this.values,
    required this.comments,
    this.grading = const [],
    this.options = const [],
    this.emptyText = '未作答',
  });

  final List<String> values;
  final List<String> comments;

  /// 判断对错的批改结果；为空时退回 [comments]。
  final List<String> grading;

  /// 选择题/判断题的完整选项。
  final List<String> options;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final gradingValues = grading.isEmpty ? comments : grading;

    // 选择题/判断题：展示完整选项，用右上角勾/叉表示批改结果。
    if (options.isNotEmpty &&
        !values.any(isImageUrl) &&
        !comments.any(isImageUrl)) {
      return _ChoiceAnswerContent(
        values: values,
        grading: gradingValues,
        options: options,
      );
    }

    final media = <_AnswerMedia>[];
    final textValues = <String>[];
    final textComments = <String>[];
    final count = math.max(values.length, comments.length);
    for (var i = 0; i < count; i++) {
      final answer = i < values.length ? values[i] : null;
      final comment = i < comments.length ? comments[i] : null;
      final answerIsImage = answer != null && isImageUrl(answer);
      final commentIsImage = comment != null && isImageUrl(comment);

      if (answerIsImage || commentIsImage) {
        if (answerIsImage && commentIsImage) {
          media.add(
            _AnswerMedia(
              answer: answer,
              comment: comment == answer ? null : comment,
            ),
          );
        } else if (answerIsImage) {
          media.add(_AnswerMedia(answer: answer));
          if (comment != null) textComments.add(comment);
        } else {
          media.add(_AnswerMedia(comment: comment));
          if (answer != null) textValues.add(answer);
        }
      } else {
        if (answer != null) textValues.add(answer);
        if (comment != null) textComments.add(comment);
      }
    }

    if (media.isEmpty && textValues.isEmpty && textComments.isEmpty) {
      return Text(
        emptyText,
        style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (media.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final item in media) _AnswerMediaView(media: item)],
          ),
        if (textValues.isNotEmpty) ...[
          if (media.isNotEmpty) const SizedBox(height: 10),
          _AnswerValues(values: textValues),
        ],
        if (textComments.isNotEmpty) ...[
          if (media.isNotEmpty || textValues.isNotEmpty)
            const SizedBox(height: 12),
          Text(
            '批改',
            style: textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          _AnswerValues(values: textComments),
        ],
      ],
    );
  }
}

/// 答案图 + 批改 PNG 叠加：批改层按答案图的框铺满，左上角对齐。
class _AnswerMediaView extends StatelessWidget {
  const _AnswerMediaView({required this.media});

  final _AnswerMedia media;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final baseUrl = media.answer ?? media.comment!;
    final overlayUrl = media.answer == null ? null : media.comment;

    Widget image(String url, {required bool base}) {
      return CachedNetworkImage(
        imageUrl: imageDisplayUrl(absoluteOssUrl(url)),
        fit: base ? BoxFit.fitWidth : BoxFit.fill,
        placeholder: base
            ? (_, _) => SizedBox(
                width: 240,
                height: 150,
                child: ColoredBox(color: scheme.surfaceContainerHighest),
              )
            : (_, _) => const SizedBox.shrink(),
        errorWidget: base
            ? (_, _, _) => SizedBox(
                width: 240,
                height: 150,
                child: ColoredBox(
                  color: scheme.surfaceContainerHighest,
                  child: const Icon(Icons.broken_image_outlined),
                ),
              )
            : (_, _, _) => const SizedBox.shrink(),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: GestureDetector(
        onTap: () => showImagePreview(
          context,
          url: baseUrl,
          overlayUrl: overlayUrl ?? '',
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              image(baseUrl, base: true),
              if (overlayUrl != null)
                Positioned.fill(child: image(overlayUrl, base: false)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 选择题/判断题：展示完整选项，没选的也显示，右上角标勾/叉。
class _ChoiceAnswerContent extends StatelessWidget {
  const _ChoiceAnswerContent({
    required this.values,
    required this.grading,
    required this.options,
  });

  final List<String> values;
  final List<String> grading;
  final List<String> options;

  static String normalize(String value) {
    final v = value.trim().toUpperCase();
    switch (v) {
      case '正确':
      case '√':
      case '✓':
      case '对':
      case 'T':
      case 'TRUE':
        return '对';
      case '错误':
      case '×':
      case '✗':
      case '错':
      case 'F':
      case 'FALSE':
        return '错';
      default:
        return v;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final selected = values.map(normalize).where((v) => v.isNotEmpty).toSet();
    final correct = grading.map(normalize).where((v) => v.isNotEmpty).toSet();
    final hasGrading = correct.isNotEmpty;
    final isRight =
        hasGrading &&
        selected.isNotEmpty &&
        selected.length == correct.length &&
        selected.containsAll(correct);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final option in options)
              _ChoiceOptionButton(
                label: option,
                selected: selected.contains(normalize(option)),
                correct: correct.contains(normalize(option)),
                hasGrading: hasGrading,
                isRight: isRight,
              ),
          ],
        ),
        if (values.isEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '未作答',
            style: textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _ChoiceOptionButton extends StatelessWidget {
  const _ChoiceOptionButton({
    required this.label,
    required this.selected,
    required this.correct,
    required this.hasGrading,
    required this.isRight,
  });

  final String label;
  final bool selected;
  final bool correct;
  final bool hasGrading;
  final bool isRight;

  static const Color _success = Color(0xFF1B7A4B);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final Color background;
    final Color border;
    final Color foreground;
    if (selected && hasGrading && isRight) {
      // 选对：用固定的成功绿，不跟随主题色（主题是暖色时会变成橙色）。
      // 深色主题下提亮一档，否则暗底上的深绿几乎看不清。
      final success = AppTheme.semantic(_success, scheme);
      background = success.withValues(alpha: 0.12);
      border = success;
      foreground = success;
    } else if (selected && !hasGrading) {
      // 没有批改数据时只表示“选中”，不判断对错。
      background = scheme.primaryContainer;
      border = scheme.primary;
      foreground = scheme.onPrimaryContainer;
    } else if (selected && hasGrading) {
      background = scheme.errorContainer;
      border = scheme.error;
      foreground = scheme.onErrorContainer;
    } else {
      // 没选中的正确项只打勾，不染色；其余保持普通样式。
      background = scheme.surfaceContainerHigh;
      border = scheme.outlineVariant.withValues(alpha: 0.65);
      foreground = scheme.onSurface;
    }

    IconData? badgeIcon;
    Color? badgeColor;
    if (hasGrading) {
      if (selected && isRight) {
        badgeIcon = Icons.check_rounded;
        badgeColor = _success;
      } else if (selected) {
        badgeIcon = Icons.close_rounded;
        badgeColor = scheme.error;
      } else if (correct) {
        badgeIcon = Icons.check_rounded;
        badgeColor = _success;
      }
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: foreground,
                height: 1,
              ),
            ),
          ),
        ),
        if (badgeIcon != null)
          Positioned(
            right: -6,
            top: -6,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                border: Border.all(color: scheme.surface, width: 1.5),
              ),
              child: Icon(badgeIcon, size: 11, color: Colors.white),
            ),
          ),
      ],
    );
  }
}

/// 答案值列表：图片显示缩略图，选择题/判断题选项显示方按钮，其余文字显示标签。
class _AnswerValues extends StatelessWidget {
  const _AnswerValues({required this.values});

  final List<String> values;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final value in values)
          if (isImageUrl(value))
            GestureDetector(
              onTap: () => showImagePreview(context, url: value),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CachedNetworkImage(
                  imageUrl: imageDisplayUrl(absoluteOssUrl(value)),
                  width: 104,
                  height: 104,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => SizedBox(
                    width: 104,
                    height: 104,
                    child: ColoredBox(color: scheme.surfaceContainerHighest),
                  ),
                  errorWidget: (_, _, _) => SizedBox(
                    width: 104,
                    height: 104,
                    child: ColoredBox(
                      color: scheme.surfaceContainerHighest,
                      child: const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
              ),
            )
          else if (isChoiceAnswer(value))
            _ChoiceAnswerButton(value: value)
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                value,
                style: textTheme.labelLarge?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
      ],
    );
  }
}

/// 选择题 / 判断题的选项按钮：方形、带描边，和题目里的选项样式一致。
class _ChoiceAnswerButton extends StatelessWidget {
  const _ChoiceAnswerButton({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final wide = value.trim().length > 1;
    return SizedBox(
      width: wide ? null : 44,
      height: 44,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.65),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: wide ? 14 : 0),
          child: Align(
            alignment: Alignment.center,
            widthFactor: wide ? 1 : null,
            child: Text(
              value,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SupplementTab extends StatelessWidget {
  const SupplementTab({
    super.key,
    required this.micros,
    required this.typicalRight,
    required this.typicalWrong,
  });

  final List<Map<String, dynamic>> micros;
  final List<Map<String, dynamic>> typicalRight;
  final List<Map<String, dynamic>> typicalWrong;

  @override
  Widget build(BuildContext context) {
    if (micros.isEmpty && typicalRight.isEmpty && typicalWrong.isEmpty) {
      return const EmptyView(
        icon: Icons.lightbulb_outline_rounded,
        text: '这道题暂无补充讲解',
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    Widget sectionTitle(String text, IconData icon) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            text,
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        if (micros.isNotEmpty) ...[
          sectionTitle('微课', Icons.play_circle_outline_rounded),
          for (final lesson in micros) ...[
            _MicroLessonTile(lesson: lesson),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
        ],
        if (typicalRight.isNotEmpty) ...[
          sectionTitle('优秀解答', Icons.emoji_events_outlined),
          for (final item in typicalRight) ...[
            _TypicalAnswerCard(info: item, highlight: true),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
        ],
        if (typicalWrong.isNotEmpty) ...[
          sectionTitle('典型错误', Icons.report_gmailerrorred_rounded),
          for (final item in typicalWrong) ...[
            _TypicalAnswerCard(info: item, highlight: false),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}

class _TypicalAnswerCard extends StatelessWidget {
  const _TypicalAnswerCard({required this.info, required this.highlight});

  final Map<String, dynamic> info;
  final bool highlight;

  static List<String> _values(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Object>()
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final name = (info['fullname'] ?? '').toString().trim().isNotEmpty
        ? info['fullname'].toString().trim()
        : (info['userName'] ?? '').toString().trim();
    final answers = _values(info['answers']);
    final comments = _values(info['comments']);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (name.isNotEmpty || highlight) ...[
            Row(
              children: [
                Icon(
                  highlight ? Icons.star_rounded : Icons.error_outline_rounded,
                  size: 16,
                  color: highlight ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  name.isEmpty ? (highlight ? '优秀解答' : '典型错误') : name,
                  style: textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          AnswerContent(
            values: answers,
            comments: comments,
            emptyText: '暂无内容',
          ),
        ],
      ),
    );
  }
}

class _MicroLessonTile extends StatelessWidget {
  const _MicroLessonTile({required this.lesson});

  final Map<String, dynamic> lesson;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final name = (lesson['name'] ?? '').toString().trim();
    final address = (lesson['address'] ?? '').toString().trim();
    final snapshot = (lesson['snapshot'] ?? '').toString().trim();
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: address.isEmpty
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => TeacherShareMicroClassPage(
                    url: address,
                    name: name.isEmpty ? '微课' : name,
                  ),
                ),
              ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 112,
                  height: 72,
                  child: snapshot.isEmpty
                      ? ColoredBox(
                          color: scheme.surfaceContainerHighest,
                          child: Icon(
                            Icons.play_circle_outline,
                            size: 26,
                            color: scheme.onSurfaceVariant,
                          ),
                        )
                      : CachedNetworkImage(
                          imageUrl: imageDisplayUrl(absoluteOssUrl(snapshot)),
                          fit: BoxFit.cover,
                          placeholder: (_, _) =>
                              ColoredBox(color: scheme.surfaceContainerHighest),
                          errorWidget: (_, _, _) => ColoredBox(
                            color: scheme.surfaceContainerHighest,
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? '微课' : name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '点击播放微课',
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.play_circle_fill, size: 26, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

/// 「笔记」tab：旧版云笔记只渲染截图，另附图片笔记。
class _MistakeNoteTab extends StatefulWidget {
  const _MistakeNoteTab({
    required this.noteUrl,
    required this.pictures,
    this.screenshotLoader,
  });

  final String noteUrl;
  final List<String> pictures;
  final Future<String?> Function(String noteUrl)? screenshotLoader;

  @override
  State<_MistakeNoteTab> createState() => _MistakeNoteTabState();
}

class _MistakeNoteTabState extends State<_MistakeNoteTab> {
  late Future<String?> _screenshot;

  @override
  void initState() {
    super.initState();
    _screenshot = _load();
  }

  @override
  void didUpdateWidget(covariant _MistakeNoteTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.noteUrl != widget.noteUrl) _screenshot = _load();
  }

  Future<String?> _load() {
    if (widget.noteUrl.isEmpty) return Future<String?>.value();
    return widget.screenshotLoader?.call(widget.noteUrl) ??
        MistakeApi.fetchNoteScreenshot(widget.noteUrl);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.noteUrl.isEmpty && widget.pictures.isEmpty) {
      return const EmptyView(icon: Icons.auto_stories_outlined, text: '暂无笔记');
    }
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        if (widget.noteUrl.isNotEmpty)
          FutureBuilder<String?>(
            future: _screenshot,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                );
              }
              final url = snapshot.data;
              if (url == null || url.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text('笔记暂时无法加载'),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showImagePreview(context, url: url),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: CachedNetworkImage(
                      imageUrl: imageDisplayUrl(url),
                      fit: BoxFit.fitWidth,
                      placeholder: (_, _) => const SizedBox(
                        height: 180,
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                      errorWidget: (_, _, _) => const SizedBox(
                        height: 120,
                        child: Center(child: Text('笔记图片加载失败')),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        if (widget.pictures.isNotEmpty) ...[
          Text(
            '图片笔记',
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final url in widget.pictures)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showImagePreview(context, url: url),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: CachedNetworkImage(
                      imageUrl: imageDisplayUrl(absoluteOssUrl(url)),
                      width: 104,
                      height: 104,
                      fit: BoxFit.cover,
                      placeholder: (_, _) =>
                          const SizedBox(width: 104, height: 104),
                      errorWidget: (_, _, _) => const SizedBox(
                        width: 104,
                        height: 104,
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 判断是否为选择题 / 判断题的选项（A/B/C/D、对/错、√/× 等）。
bool isChoiceAnswer(String value) {
  final v = value.trim();
  if (v.isEmpty) return false;
  const words = {'正确', '错误', '对', '错', '是', '否', '√', '×', '✓', '✗', 'T', 'F'};
  if (words.contains(v)) return true;
  return v.length == 1 && RegExp(r'^[A-Za-z0-9]$').hasMatch(v);
}

/// 判断答案值是否为图片地址。
bool isImageUrl(String value) {
  final lower = value.trim().toLowerCase();
  if (!lower.startsWith('http')) return false;
  final path = lower.split('?').first;
  return path.endsWith('.png') ||
      path.endsWith('.jpg') ||
      path.endsWith('.jpeg') ||
      path.endsWith('.webp') ||
      path.endsWith('.gif') ||
      path.endsWith('.bmp');
}

/// 把错题加入错题集（详情页 AppBar 与桌面预览共用）。
/// 把错题加入错题集：多选，桌面端对话框、移动端底部抽屉。
///
/// 错题可以同时属于多个错题集，保存时按「新增 / 移除」分别调用接口。
Future<void> addMistakeItemToCollection(
  BuildContext context,
  String itemId, {
  bool custom = false,
}) async {
  final id = int.tryParse(itemId) ?? 0;
  if (id <= 0) return;
  try {
    final collections = await MistakeV2Api.getCollections();
    if (!context.mounted) return;
    if (collections.isEmpty) {
      showToast(context, '请先创建错题集');
      return;
    }

    // 读取当前归属，保证勾选状态准确（失败时按未加入处理）。
    var current = <int>{};
    try {
      final detail = await MistakeV2Api.getDetail(itemId, custom: custom);
      final raw = detail?['collectionIds'];
      if (raw is List) {
        current = raw.whereType<num>().map((e) => e.toInt()).toSet();
      }
    } catch (_) {
      // 归属读不到时不阻塞选择。
    }
    if (!context.mounted) return;

    final picked = await _showCollectionPicker(context, collections, current);
    if (picked == null || !context.mounted) return;

    final toAdd = picked.difference(current).toList();
    final toRemove = current.difference(picked).toList();
    if (toAdd.isNotEmpty) {
      await MistakeV2Api.addItemsToCollections(
        collectionIds: toAdd,
        itemIds: [id],
      );
    }
    for (final collectionId in toRemove) {
      await MistakeV2Api.removeItemsFromCollection(
        collectionId: collectionId,
        itemIds: [id],
      );
    }
    if (context.mounted) showToast(context, '已更新错题集');
  } catch (e) {
    if (context.mounted) showToast(context, e.toString());
  }
}

Future<Set<int>?> _showCollectionPicker(
  BuildContext context,
  List<Map<String, dynamic>> collections,
  Set<int> initial,
) {
  final picker = _CollectionPicker(
    collections: collections,
    initial: initial,
    desktop: context.isDesktopLayout,
  );
  if (context.isDesktopLayout) {
    return showDialog<Set<int>>(context: context, builder: (_) => picker);
  }
  return showModalBottomSheet<Set<int>>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => picker,
  );
}

class _CollectionPicker extends StatefulWidget {
  const _CollectionPicker({
    required this.collections,
    required this.initial,
    required this.desktop,
  });

  final List<Map<String, dynamic>> collections;
  final Set<int> initial;
  final bool desktop;

  @override
  State<_CollectionPicker> createState() => _CollectionPickerState();
}

class _CollectionPickerState extends State<_CollectionPicker> {
  late final Set<int> _selected = {...widget.initial};

  void _save() => Navigator.of(context).pop(Set<int>.from(_selected));

  Widget _buildList() {
    return ListView(
      shrinkWrap: true,
      children: [
        for (final collection in widget.collections)
          CheckboxListTile(
            value: _selected.contains((collection['id'] as num?)?.toInt()),
            onChanged: (checked) {
              final id = (collection['id'] as num?)?.toInt();
              if (id == null) return;
              setState(() {
                if (checked == true) {
                  _selected.add(id);
                } else {
                  _selected.remove(id);
                }
              });
            },
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: Text(
              (collection['name'] ?? '').toString().trim().isEmpty
                  ? '未命名错题集'
                  : collection['name'].toString().trim(),
            ),
            subtitle: Text(
              '${(collection['itemCount'] as num?)?.toInt() ?? 0} 道错题',
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    if (widget.desktop) {
      return AlertDialog(
        title: const Text('加入错题集'),
        content: SizedBox(
          width: 380,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: _buildList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(onPressed: _save, child: const Text('保存')),
        ],
      );
    }

    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '加入错题集',
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '可多选',
                      style: textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(child: _buildList()),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: FilledButton(
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('保存'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
