import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/mcp/mcp_webview_registry.dart';
import '../../core/network/api_client.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/storage/session_manager.dart';
import '../../core/util/feature_access.dart';
import '../../core/web/app_webview_environment.dart';
import '../../core/web/image_preview_bridge.dart';
import '../../data/api/exam_api.dart';
import '../../data/api/exam_mistake_api.dart';
import '../../data/api/oss_api.dart';
import '../../data/models/exam.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/markup_text.dart';
import 'exam_answer_store.dart';
import 'mistake_v2_detail_view.dart' show AnswerEntry, SupplementTab;

/// 大题 + 小题气泡结构，复刻官方「一、单选题（共13题，共65.0分）」那一段。
///
/// 桌面端放进左栏，移动端铺满整页；点气泡由外部决定是挂右栏还是弹抽屉。
class ExamGroupedQuestionList extends StatelessWidget {
  const ExamGroupedQuestionList({
    super.key,
    required this.groups,
    required this.onSelect,
    this.selectedId = 0,
    this.wrongIds = const <int>{},
    this.helpIds = const <int>{},
    this.answeredIds = const <int>{},
    this.reviseIds = const <int>{},
    this.revisedIds = const <int>{},
    this.answers = const <int, String>{},
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 28),
  });

  final List<ExamGroup> groups;
  final int selectedId;
  final ValueChanged<int> onSelect;

  /// 已加入错题本的题目 id，用来在气泡上打小红点。
  final Set<int> wrongIds;

  /// 求过讲解的题目 id，在气泡左下角打标记。
  final Set<int> helpIds;

  /// 待订正的题目 id（`needRevise`），气泡左上角打标记。
  final Set<int> reviseIds;

  /// 已订正的题目 id（`revisingResult > 0`），左上角打勾。
  final Set<int> revisedIds;

  /// 已作答的题目 id，气泡换底色。
  final Set<int> answeredIds;

  /// 题目 id → 选择题答案（如 `B`、`A、C`），非空时用灰字标在题号下。
  final Map<int, String> answers;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return const EmptyView(icon: Icons.help_outline, text: '暂无题目');
    }
    return ListView(
      padding: padding,
      children: [
        for (final group in groups) ...[
          _GroupHeader(group: group),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final question in group.questions)
                _QuestionBubble(
                  question: question,
                  selected: question.id == selectedId,
                  wrong: wrongIds.contains(question.id),
                  help: helpIds.contains(question.id),
                  answered: answeredIds.contains(question.id),
                  revise: reviseIds.contains(question.id),
                  revised: revisedIds.contains(question.id),
                  answer: answers[question.id],
                  onTap: () => onSelect(question.id),
                ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ],
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.group});

  final ExamGroup group;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final name = group.name.isEmpty ? '题目' : group.name;
    final prefix = group.number > 0 ? '${_chineseNumber(group.number)}、' : '';
    final score = group.score.toStringAsFixed(1);
    return Text(
      '$prefix$name（共${group.count}题，共$score分）',
      style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    );
  }
}

class _QuestionBubble extends StatelessWidget {
  const _QuestionBubble({
    required this.question,
    required this.selected,
    required this.wrong,
    required this.onTap,
    this.help = false,
    this.answered = false,
    this.revise = false,
    this.revised = false,
    this.answer,
  });

  final ExamQuestion question;
  final bool selected;
  final bool wrong;

  /// 求过讲解：左下角打一个标记。
  final bool help;

  /// 待订正：左上角打一个标记。
  final bool revise;

  /// 已订正：左上角打勾。
  final bool revised;

  /// 已作答：气泡换底色。
  final bool answered;

  /// 选择题答案，展示为题号下的灰字。
  final String? answer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final foreground = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: selected
              ? scheme.primaryContainer
              : (answered
                    ? scheme.secondaryContainer
                    : scheme.surfaceContainerHighest),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: selected
                  ? scheme.primary
                  : (answered
                        ? scheme.secondary.withValues(alpha: 0.5)
                        : scheme.outlineVariant.withValues(alpha: 0.7)),
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: SizedBox(
              width: 46,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 38),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${question.number}',
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: foreground,
                          height: 1.2,
                        ),
                      ),
                      if (answer != null && answer!.isNotEmpty)
                        Text(
                          answer!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.2,
                            color: selected
                                ? foreground.withValues(alpha: 0.7)
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (wrong)
          Positioned(
            right: 4,
            top: 4,
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: scheme.error,
                shape: BoxShape.circle,
              ),
            ),
          ),
        if (revised)
          Positioned(
            left: 3,
            top: 3,
            child: Container(
              width: 14,
              height: 14,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check, size: 9, color: scheme.onPrimary),
            ),
          )
        else if (revise)
          Positioned(
            left: 3,
            top: 3,
            child: Container(
              width: 14,
              height: 14,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Text(
                '订',
                style: TextStyle(
                  fontSize: 9,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
          ),
        if (help)
          Positioned(
            left: 3,
            bottom: 3,
            child: Container(
              width: 14,
              height: 14,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.tertiary,
                shape: BoxShape.circle,
              ),
              child: Text(
                '?',
                style: TextStyle(
                  fontSize: 10,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: scheme.onTertiary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 单题 WebView：直接加载官方 `/Question/View/{id}?showAnalysis=true`，保真且含解析。
class ExamQuestionWeb extends StatefulWidget {
  const ExamQuestionWeb({
    super.key,
    required this.questionId,
    this.showAnalysis = true,
  });

  final int questionId;

  /// false 时加载 `?showAnalysis=false`，官方页会把答案 / 解析 / 微课收起。
  final bool showAnalysis;

  @override
  State<ExamQuestionWeb> createState() => _ExamQuestionWebState();
}

class _ExamQuestionWebState extends State<ExamQuestionWeb> {
  final SessionManager _session = SessionManager.instance;

  bool _loading = true;
  String? _error;
  int _reload = 0;

  @override
  Widget build(BuildContext context) {
    final id = widget.questionId;
    if (id <= 0) {
      return const EmptyView(icon: Icons.help_outline, text: '请选择题目');
    }
    final webViewError = AppWebViewEnvironment.initializationError;
    if (webViewError != null) {
      return ErrorView(message: webViewError);
    }
    final token = _session.session.token;
    final url = ApiClient.instance.resolveUrl(
      '/Question/View/$id?showAnalysis=${widget.showAnalysis}',
      null,
    );
    return Stack(
      children: [
        Positioned.fill(
          child: InAppWebView(
            key: ValueKey<String>(
              'exam-question-$id-$_reload-${widget.showAnalysis}',
            ),
            webViewEnvironment: AppWebViewEnvironment.instance,
            initialUrlRequest: URLRequest(
              url: WebUri(url),
              headers: token.isEmpty
                  ? null
                  : {'Authorization': 'Bearer $token'},
            ),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              transparentBackground: true,
              supportZoom: true,
              allowsInlineMediaPlayback: true,
              mediaPlaybackRequiresUserGesture: true,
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
                tag: 'ExamQuestion',
              );
              McpWebViewRegistry.instance.attach(
                controller,
                kind: 'exam-question',
                title: '测评题目',
                url: url,
              );
            },
            onLoadStop: (controller, uri) {
              McpWebViewRegistry.instance.markLoaded(controller, url: uri);
              if (!mounted) return;
              setState(() {
                _loading = false;
                _error = null;
              });
            },
            onReceivedError: (controller, request, error) {
              if (request.isForMainFrame != true) return;
              if (!mounted) return;
              setState(() {
                _loading = false;
                _error = '题目加载失败：${error.description}';
              });
            },
          ),
        ),
        if (_loading)
          const Positioned.fill(
            child: ColoredBox(
              color: Colors.white,
              child: LoadingView(text: '正在加载题目…'),
            ),
          ),
        if (_error != null)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.white,
              child: ErrorView(
                message: _error!,
                onRetry: () => setState(() {
                  _error = null;
                  _loading = true;
                  _reload++;
                }),
              ),
            ),
          ),
      ],
    );
  }
}

/// 移动端整页题目详情：和桌面右栏同一套「WebView / 我的答案」。
class ExamQuestionPage extends StatelessWidget {
  const ExamQuestionPage({
    super.key,
    required this.taskId,
    required this.examId,
    required this.questionId,
    required this.title,
    this.taskState,
  });

  final int taskId;
  final int examId;
  final int questionId;
  final String title;
  final int? taskState;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ExamQuestionPane(
          taskId: taskId,
          examId: examId,
          questionId: questionId,
          title: title,
          taskState: taskState,
          onClose: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }
}

/// 题目详情栏：标题 + 「WebView / 我的答案」分栏。
class ExamQuestionPane extends StatefulWidget {
  const ExamQuestionPane({
    super.key,
    required this.taskId,
    required this.examId,
    required this.questionId,
    required this.title,
    this.onClose,
    this.taskState,
    this.onAnswered,
    this.onHelpChanged,
  });

  final int taskId;
  final int examId;
  final int questionId;
  final String title;
  final VoidCallback? onClose;

  /// 任务状态，见 [TaskState]；`<= 0` 视为未交卷。
  final int? taskState;

  /// 作答成功回调（带题目 id）。
  final ValueChanged<int>? onAnswered;

  /// 求讲解切换回调（题目 id + 新状态）。
  final void Function(int questionId, bool value)? onHelpChanged;

  @override
  State<ExamQuestionPane> createState() => _ExamQuestionPaneState();
}

class _ExamQuestionPaneState extends State<ExamQuestionPane> {
  /// 未交卷默认把答案 / 解析 / 微课收起。
  late bool _showAnalysis = !_notSubmitted;

  bool get _notSubmitted {
    final state = widget.taskState;
    return state != null && state <= TaskState.toDo;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final canShowUnfinishedAnswers = FeatureAccess.canSeeOwnerOnlyFeatures;
    final showAnalysis =
        _showAnalysis && (!_notSubmitted || canShowUnfinishedAnswers);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_notSubmitted && canShowUnfinishedAnswers)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: _showAnalysis ? '隐藏答案和解析' : '显示答案和解析',
                  onPressed: () =>
                      setState(() => _showAnalysis = !_showAnalysis),
                  icon: Icon(
                    _showAnalysis
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                  ),
                ),
              if (widget.onClose != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: '关闭',
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close, size: 20),
                ),
            ],
          ),
        ),
        Divider(
          height: 1,
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
        Expanded(
          child: ExamQuestionBody(
            taskId: widget.taskId,
            examId: widget.examId,
            questionId: widget.questionId,
            taskState: widget.taskState,
            showAnalysis: showAnalysis,
            onAnswered: widget.onAnswered,
            onHelpChanged: widget.onHelpChanged,
          ),
        ),
      ],
    );
  }
}

/// 上半 WebView（题干 + 解析）、下半「我的答案」，中间手柄可拖动改高度。
class ExamQuestionBody extends StatefulWidget {
  const ExamQuestionBody({
    super.key,
    required this.taskId,
    required this.examId,
    required this.questionId,
    this.taskState,
    this.showAnalysis = true,
    this.onAnswered,
    this.onHelpChanged,
  });

  final int taskId;
  final int examId;
  final int questionId;
  final int? taskState;

  /// 控制 WebView 的 `showAnalysis`。
  final bool showAnalysis;

  /// 作答成功回调（带题目 id）。
  final ValueChanged<int>? onAnswered;

  /// 求讲解切换回调（题目 id + 新状态）。
  final void Function(int questionId, bool value)? onHelpChanged;

  @override
  State<ExamQuestionBody> createState() => _ExamQuestionBodyState();
}

class _ExamQuestionBodyState extends State<ExamQuestionBody> {
  Map<String, dynamic>? _detail;
  bool _loading = true;
  String? _error;

  /// WebView 占的高度比例。
  double _split = 0.62;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ExamQuestionBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.questionId != widget.questionId ||
        oldWidget.examId != widget.examId) {
      _load();
    }
  }

  /// 作答成功后把答案并进本地详情，避免整页重载导致作答区被清空。
  void _applyLocalAnswer(Map<String, List<String>> submitted) {
    final detail = _detail;
    if (detail == null || submitted.isEmpty) return;
    final state = widget.taskState;
    // 订正模式写 revisingAnswers，别把订正答案当成原答案
    final revising =
        state != null &&
        state >= TaskState.toCorrect &&
        state <= TaskState.revising;
    final list = <Map<String, dynamic>>[
      for (final item in ((detail['answerList'] as List?) ?? const []))
        if (item is Map && !submitted.containsKey(item['uuid']?.toString()))
          Map<String, dynamic>.from(item),
      for (final entry in submitted.entries)
        {
          'uuid': entry.key,
          'number': 1,
          if (revising) 'revisingAnswers': entry.value,
          if (!revising) 'examAnswers': entry.value,
          'score': 0,
        },
    ];
    setState(() {
      _detail = <String, dynamic>{
        ...detail,
        'examAnswered': true,
        'answerList': list,
        // 订正提交后标记为已订正，列表里的「订」会变成勾
        if (revising) 'revisingResult': 1,
        if (revising) 'needRevise': false,
      };
    });
    widget.onAnswered?.call(widget.questionId);
  }

  /// 求讲解切换：本地详情同步一份，并通知列表页。
  void _applyLocalHelp(bool value) {
    final detail = _detail;
    if (detail != null) {
      setState(() {
        _detail = <String, dynamic>{...detail, 'askForHelp': value};
      });
    }
    widget.onHelpChanged?.call(widget.questionId, value);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _detail = null;
    });
    if (widget.examId <= 0) {
      setState(() => _loading = false);
      return;
    }
    try {
      final views = await ExamMistakeApi.officialView(
        widget.examId,
        widget.questionId,
      );
      if (!mounted) return;
      setState(() {
        _detail = views.isEmpty ? null : views.first;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final total = constraints.maxHeight;
        if (total <= 0) return const SizedBox.shrink();
        final minWeb = math.min(200.0, total * 0.5);
        final maxWeb = math.max(minWeb, total - 160);
        final ratio = _split.clamp(0.3, 0.85).toDouble();
        final webHeight = (total * ratio).clamp(minWeb, maxWeb);
        return Column(
          children: [
            SizedBox(
              height: webHeight,
              child: ExamQuestionWeb(
                questionId: widget.questionId,
                showAnalysis: widget.showAnalysis,
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (details) {
                final next = (webHeight + details.delta.dy) / total;
                final clamped = next.clamp(0.3, 0.85);
                if ((clamped - _split).abs() < 0.0005) return;
                setState(() => _split = clamped.toDouble());
              },
              child: SizedBox(
                height: 12,
                child: Center(
                  child: Container(
                    width: 44,
                    height: 3,
                    decoration: BoxDecoration(
                      color: scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _QuestionDetailTabs(
                taskId: widget.taskId,
                questionId: widget.questionId,
                detail: _detail,
                loading: _loading,
                error: _error,
                onRetry: _load,
                taskState: widget.taskState,
                onAnswered: _applyLocalAnswer,
                onAskForHelpChanged: _applyLocalHelp,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 题目详情下半区：我的答案 / 补充讲解 / 草稿 三个 Tab。
class _QuestionDetailTabs extends StatelessWidget {
  const _QuestionDetailTabs({
    required this.taskId,
    required this.questionId,
    required this.detail,
    required this.loading,
    required this.error,
    required this.onRetry,
    this.taskState,
    this.onAnswered,
    this.onAskForHelpChanged,
  });

  final void Function(Map<String, List<String>> answers)? onAnswered;

  /// 求讲解切换成功后回传（列表页即时打标记）。
  final ValueChanged<bool>? onAskForHelpChanged;

  final int taskId;
  final int questionId;

  final Map<String, dynamic>? detail;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final int? taskState;

  static List<Map<String, dynamic>> _maps(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final data = detail ?? const <String, dynamic>{};
    // 微课：学生维度 + 题目维度合并去重
    final micros = <int, Map<String, dynamic>>{};
    for (final lesson in [
      ..._maps(data['microClassToStudentList']),
      ..._maps(data['microClassToQuestionList']),
    ]) {
      final id = (lesson['id'] as num?)?.toInt() ?? 0;
      micros.putIfAbsent(id, () => lesson);
    }
    final typicalRight = _maps(data['typicalRightAnswers']);
    final typicalWrong = _maps(data['typicalErrorAnswers']);
    final examDraft = (data['examDraft'] ?? '').toString();
    final revisingDraft = (data['revisingDraft'] ?? '').toString();
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.label,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            labelColor: scheme.primary,
            unselectedLabelColor: scheme.onSurfaceVariant,
            labelStyle: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
            tabs: const [
              Tab(text: '我的答案'),
              Tab(text: '补充讲解'),
              Tab(text: '草稿'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                ExamAnswerView(
                  taskId: taskId,
                  questionId: questionId,
                  detail: detail,
                  loading: loading,
                  error: error,
                  onRetry: onRetry,
                  taskState: taskState,
                  showTitle: false,
                  onAnswered: onAnswered,
                  onAskForHelpChanged: onAskForHelpChanged,
                ),
                SupplementTab(
                  micros: micros.values.toList(),
                  typicalRight: typicalRight,
                  typicalWrong: typicalWrong,
                ),
                ExamDraftView(
                  examDraft: examDraft,
                  revisingDraft: revisingDraft,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 作答草稿 / 订正草稿：接口给的是 HTML 或纯文本，按内容自适应渲染。
class ExamDraftView extends StatelessWidget {
  const ExamDraftView({
    super.key,
    required this.examDraft,
    required this.revisingDraft,
  });

  final String examDraft;
  final String revisingDraft;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final drafts = [
      if (examDraft.trim().isNotEmpty) ('作答草稿', examDraft.trim()),
      if (revisingDraft.trim().isNotEmpty) ('订正草稿', revisingDraft.trim()),
    ];
    if (drafts.isEmpty) {
      return const EmptyView(icon: Icons.edit_note_rounded, text: '暂无草稿');
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        for (final (label, content) in drafts) ...[
          Text(
            label,
            style: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: _draftContent(context, content),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  /// 草稿字段其实是图片 URL（官方存的是 webp），按内容类型分别渲染。
  Widget _draftContent(BuildContext context, String content) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    if (_isImageUrl(content)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          content,
          width: double.infinity,
          fit: BoxFit.fitWidth,
          errorBuilder: (_, _, _) => Container(
            height: 120,
            alignment: Alignment.center,
            color: scheme.surfaceContainerHighest,
            child: const Icon(Icons.broken_image_outlined),
          ),
        ),
      );
    }
    if (content.contains('<')) {
      return MarkupText(content, style: textTheme.bodyMedium);
    }
    return SelectableText(
      content,
      style: textTheme.bodyMedium?.copyWith(height: 1.5),
    );
  }

  static bool _isImageUrl(String value) {
    final lower = value.toLowerCase();
    if (!lower.startsWith('http')) return false;
    final path = lower.split('?').first;
    return path.endsWith('.webp') ||
        path.endsWith('.png') ||
        path.endsWith('.jpg') ||
        path.endsWith('.jpeg') ||
        path.endsWith('.gif');
  }
}

/// 「我的答案」：按空/小题列作答与得分。
///
/// 数据来自 `GetQuestionViewAsync`：`qstFlows[]` 是每空的题型与满分，学生作答在
/// `answerList[]` 里（按 `uuid` 对应）：选择题是字母数组，解答题是图片 URL。
class ExamAnswerView extends StatelessWidget {
  const ExamAnswerView({
    super.key,
    required this.detail,
    required this.loading,
    required this.error,
    required this.onRetry,
    this.taskId = 0,
    this.questionId = 0,
    this.taskState,
    this.showTitle = true,
    this.onAnswered,
    this.onAskForHelpChanged,
  });

  /// 本地作答成功后回传答案，用于就地刷新（不整页重载）。
  final void Function(Map<String, List<String>> answers)? onAnswered;

  /// 求讲解切换成功后回传（列表页即时打标记）。
  final ValueChanged<bool>? onAskForHelpChanged;

  final Map<String, dynamic>? detail;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  /// 测评任务 id（`examTaskId`），作答与求讲解要用。
  final int taskId;

  /// 当前题目 id。
  final int questionId;

  /// 外面已经有「我的答案」Tab 时置 false，只留得分/未作答提示。
  final bool showTitle;

  /// 这条任务的 `taskState`（见 [TaskState]）。
  /// `handling(-1)` / `toDo(0)` 说明还没交卷，一律按未作答处理。
  final int? taskState;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    if (loading) return const LoadingView(text: '正在读取作答…');
    if (error != null) return ErrorView(message: error!, onRetry: onRetry);
    final data = detail;
    if (data == null) {
      return const EmptyView(icon: Icons.inbox_outlined, text: '暂无作答记录');
    }
    final answers = _answersByUuid(data);
    final qstAnswers = _qstAnswersByUuid(data);
    // 状态机优先：任务还停在 handling(-1) / toDo(0) 就是没交卷，
    // 题目级 examAnswered 与作答数据都不作数。
    final notSubmitted = taskState != null && taskState! <= TaskState.toDo;
    // 订正模式：待订正 / 订正待批 / 订正批改中，都允许提交订正答案
    final revisingMode =
        taskState == TaskState.toCorrect ||
        taskState == TaskState.waitRevise ||
        taskState == TaskState.revising;
    final answered =
        !notSubmitted &&
        (data['examAnswered'] == true ||
            answers.isNotEmpty ||
            qstAnswers.isNotEmpty);
    final flows = (data['qstFlows'] as List?) ?? const [];
    final totalScore = (data['totalScore'] as num?)?.toDouble() ?? 0;
    final answerScore = (data['totalAnswerScore'] as num?)?.toDouble() ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTitle || totalScore > 0 || !answered)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                if (showTitle)
                  Text(
                    '我的答案',
                    style: textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const Spacer(),
                if (totalScore > 0)
                  Text(
                    '${_scoreText(answerScore)} / ${_scoreText(totalScore)} 分',
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                if (!answered) ...[
                  if (totalScore > 0) const SizedBox(width: 8),
                  Text(
                    '未作答',
                    style: textTheme.labelSmall?.copyWith(color: scheme.error),
                  ),
                ],
                if (taskId > 0 && questionId > 0)
                  AskForHelpButton(
                    taskId: taskId,
                    questionId: questionId,
                    initially: data['askForHelp'] == true,
                    onChanged: onAskForHelpChanged,
                  ),
              ],
            ),
          ),
        if ((notSubmitted || revisingMode) &&
            (revisingMode || !answered) &&
            // 订正模式下，满分（答对）的题不再显示订正区
            !(revisingMode && totalScore > 0 && answerScore >= totalScore) &&
            taskId > 0 &&
            flows.isNotEmpty &&
            flows.first is Map)
          Flexible(
            child: SingleChildScrollView(
              child: _AnswerEditor(
                taskId: taskId,
                questionId: questionId,
                flows: [
                  for (final flow in flows)
                    if (flow is Map) Map<String, dynamic>.from(flow),
                ],
                itemType: (data['itemType'] as num?)?.toInt() ?? 0,
                revising:
                    taskState == TaskState.toCorrect ||
                    taskState == TaskState.waitRevise ||
                    taskState == TaskState.revising,
                initial: _initialAnswers(
                  answers,
                  qstAnswers,
                  revising: revisingMode,
                ),
                onDone: (submitted) {
                  final handler = onAnswered;
                  if (handler != null) {
                    handler(submitted);
                  } else {
                    onRetry();
                  }
                },
              ),
            ),
          ),
        if (answered)
          Expanded(
            child: flows.isEmpty
                ? const EmptyView(icon: Icons.inbox_outlined, text: '暂无作答记录')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: flows.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final flow = flows[index];
                      if (flow is! Map) return const SizedBox.shrink();
                      final map = Map<String, dynamic>.from(flow);
                      // 未交卷一律不展示作答；answerList 带分值，优先于 qstAnswers。
                      final entry = notSubmitted
                          ? null
                          : _answerFor(map, answers, qstAnswers);
                      final total = (map['score'] as num?)?.toDouble() ?? 0;
                      final got =
                          (entry?['score'] as num?)?.toDouble() ??
                          (map['getScore'] as num?)?.toDouble() ??
                          0;
                      return AnswerEntry(
                        info: entry ?? const <String, dynamic>{},
                        index: index,
                        total: flows.length,
                        flows: flows.cast<Map<String, dynamic>>(),
                        trailing: Text(
                          '${_scoreText(got)} / ${_scoreText(total)}',
                          style: textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        emptyText: '—',
                        // 未作答的题不渲染「答案 / 订正答案」空块
                        hideWhenEmpty: true,
                      );
                    },
                  ),
          ),
      ],
    );
  }

  /// 作答要提交的 uuid。
  ///
  /// 解答题（itemType 5）服务端按**子题** uuid 存，用 `qstFlows[].uuid` 提交会落空；
  /// 所以有 `subQuestions` 时取第一个子题的 uuid，否则用 flow 自己的。
  static String answerUuid(Object? flow) {
    if (flow is! Map) return '';
    final subs = flow['subQuestions'];
    if (subs is List) {
      for (final sub in subs) {
        if (sub is! Map) continue;
        final uuid = sub['uuid']?.toString() ?? '';
        if (uuid.isNotEmpty) return uuid;
      }
    }
    return flow['uuid']?.toString() ?? '';
  }

  /// 取某一空已有的作答（answerList 优先，其次 qstAnswers）。
  ///
  /// 解答题（itemType 5）的作答 `uuid` 挂在 `subQuestions[].uuid` 上，
  /// 所以 flow 自身 uuid 查不到时要继续往子题找。
  static Map<String, dynamic>? _answerFor(
    Object? flow,
    Map<String, Map<String, dynamic>> answers,
    Map<String, Map<String, dynamic>> qstAnswers,
  ) {
    if (flow is! Map) return null;
    final uuid = flow['uuid']?.toString() ?? '';
    if (uuid.isNotEmpty) {
      final hit = answers[uuid] ?? qstAnswers[uuid];
      if (hit != null) return hit;
    }
    final subs = flow['subQuestions'];
    if (subs is List) {
      for (final sub in subs) {
        if (sub is! Map) continue;
        final subUuid = sub['uuid']?.toString() ?? '';
        if (subUuid.isEmpty) continue;
        final hit = answers[subUuid] ?? qstAnswers[subUuid];
        if (hit != null) return hit;
      }
    }
    return null;
  }

  /// 取某一空已有的作答（answerList 优先，其次 qstAnswers）。
  /// 已有作答：uuid → 每空答案（answerList 优先，其次 qstAnswers）。
  static Map<String, List<String>> _initialAnswers(
    Map<String, Map<String, dynamic>> answers,
    Map<String, Map<String, dynamic>> qstAnswers, {
    bool revising = false,
  }) {
    final result = <String, List<String>>{};
    void collect(Map<String, Map<String, dynamic>> source) {
      source.forEach((uuid, entry) {
        if (result.containsKey(uuid)) return;
        final raw = revising
            ? (entry['revisingAnswers'] ?? entry['examAnswers'])
            : entry['examAnswers'];
        if (raw is! List) return;
        final values = raw
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList();
        if (values.isNotEmpty) result[uuid] = values;
      });
    }

    collect(answers);
    collect(qstAnswers);
    return result;
  }

  /// 取某一空的选项列表（判断题 / 选择题）。
  static List<String> _optionsOf(Object? flow) {
    if (flow is! Map) return const [];
    final raw = flow['options'];
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
  }

  /// 把 `answerList[]` 按 uuid 建索引。
  static Map<String, Map<String, dynamic>> _answersByUuid(
    Map<String, dynamic> data,
  ) {
    final result = <String, Map<String, dynamic>>{};
    final list = data['answerList'];
    if (list is! List) return result;
    for (final entry in list) {
      if (entry is! Map) continue;
      final uuid = entry['uuid']?.toString() ?? '';
      if (uuid.isEmpty) continue;
      result[uuid] = Map<String, dynamic>.from(entry);
    }
    return result;
  }

  /// `qstAnswers[]` 是另一份作答来源（不带分值），`answerList` 缺失时兜底。
  static Map<String, Map<String, dynamic>> _qstAnswersByUuid(
    Map<String, dynamic> data,
  ) {
    final result = <String, Map<String, dynamic>>{};
    final list = data['qstAnswers'];
    if (list is! List) return result;
    for (final entry in list) {
      if (entry is! Map) continue;
      final uuid = entry['uuid']?.toString() ?? '';
      final answers = entry['answers'];
      if (uuid.isEmpty || answers is! List) continue;
      result[uuid] = <String, dynamic>{'examAnswers': answers};
    }
    return result;
  }
}

/// 「求讲解」开关：交卷前后都能反复改。
class AskForHelpButton extends StatefulWidget {
  const AskForHelpButton({
    super.key,
    required this.taskId,
    required this.questionId,
    this.initially = false,
    this.onChanged,
  });

  final int taskId;
  final int questionId;
  final bool initially;

  /// 切换成功后回调（列表页用来即时打标记）。
  final ValueChanged<bool>? onChanged;

  @override
  State<AskForHelpButton> createState() => _AskForHelpButtonState();
}

class _AskForHelpButtonState extends State<AskForHelpButton> {
  late bool _value = widget.initially;
  bool _busy = false;

  Future<void> _toggle() async {
    if (_busy) return;
    final next = !_value;
    setState(() {
      _value = next;
      _busy = true;
    });
    try {
      await ExamApi.askForHelp(
        examTaskId: widget.taskId,
        questionId: widget.questionId,
        value: next,
      );
      widget.onChanged?.call(next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _value = !next);
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      visualDensity: VisualDensity.compact,
      tooltip: _value ? '已求讲解，点击取消' : '求讲解',
      onPressed: _busy ? null : _toggle,
      icon: Icon(
        _value ? Icons.live_help : Icons.live_help_outlined,
        size: 24,
        color: _value ? scheme.tertiary : null,
      ),
    );
  }
}

/// 未交卷时的作答区：选择题选选项，解答题传图片，最后统一 ExamAnswerAsync。
/// 未交卷时的作答区：
/// - 单选 / 多选 / 判断：点选项
/// - 填空（itemType 4）：每空一个输入框（一题多空）
/// - 解答 / 作文等：传作答图片
/// 未交卷时的作答区：
/// - 单选 / 多选 / 判断：点选项
/// - 填空（itemType 4）：每个小问一张作答图
/// - 解答 / 作文等：一张作答图
class _AnswerEditor extends StatefulWidget {
  const _AnswerEditor({
    required this.taskId,
    required this.questionId,
    required this.flows,
    required this.itemType,
    required this.onDone,
    this.revising = false,
    this.initial = const <String, List<String>>{},
  });

  final int taskId;
  final int questionId;

  /// 这道题的所有空（`qstFlows`）。
  final List<Map<String, dynamic>> flows;

  /// 题型（`itemType`），见 [ExamQuestionType]。
  final int itemType;

  /// 订正模式：提交走 RevisingAnswerAsync。
  final bool revising;

  /// 已有作答：uuid → 每空答案。
  final Map<String, List<String>> initial;

  final void Function(Map<String, List<String>> answers) onDone;

  @override
  State<_AnswerEditor> createState() => _AnswerEditorState();
}

class _AnswerEditorState extends State<_AnswerEditor> {
  final Set<String> _picked = <String>{};

  /// uuid → 作答图 URL（填空每题一份，解答只有一条）。
  final Map<String, String> _images = <String, String>{};

  bool _saving = false;

  /// 正在上传的 uuid（用来只禁用对应那一行）。
  String? _uploadingUuid;

  @override
  void initState() {
    super.initState();
    _picked.addAll(widget.initial[_firstUuid] ?? const <String>[]);
    for (final flow in widget.flows) {
      final uuid = ExamAnswerView.answerUuid(flow);
      final existing = widget.initial[uuid];
      if (existing != null && existing.isNotEmpty) {
        _images[uuid] = existing.first;
      }
    }
    _restoreDraft();
  }

  String get _firstUuid =>
      widget.flows.isEmpty ? '' : ExamAnswerView.answerUuid(widget.flows.first);

  /// 单选/多选/判断是选项题；填空 / 解答都传作答图。
  /// 老数据没有 `itemType` 时退回「有 options 就当选项题」。
  bool get _isChoice {
    if (widget.itemType > 0) return ExamQuestionType.isChoice(widget.itemType);
    return ExamAnswerView._optionsOf(widget.flows.firstOrNull).isNotEmpty;
  }

  /// 填空题一题多空：每个小问各自一张图。
  bool get _isFill => widget.itemType == ExamQuestionType.fillInBlank;

  bool get _ready => _isChoice ? _picked.isNotEmpty : _images.isNotEmpty;

  /// 交卷前接口不一定回带作答，先用本地草稿填回。
  Future<void> _restoreDraft() async {
    Map<String, List<String>>? saved;
    try {
      saved = await ExamAnswerDraftStore.instance.read(
        widget.taskId,
        widget.questionId,
      );
    } catch (_) {
      return;
    }
    if (!mounted || saved == null || saved.isEmpty) return;
    setState(() {
      if (_isChoice) {
        _picked
          ..clear()
          ..addAll(saved![_firstUuid] ?? const <String>[]);
        return;
      }
      saved!.forEach((uuid, answers) {
        if (answers.isNotEmpty && !_images.containsKey(uuid)) {
          _images[uuid] = answers.first;
        }
      });
    });
  }

  /// 拍照 / 相册二选一；桌面端直接弹系统文件框。
  Future<void> _chooseSource(String uuid) async {
    if (_uploadingUuid != null) return;
    if (context.isDesktopLayout) {
      await _pickFile(uuid);
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍照'),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选择'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _pickAndUpload(uuid, source);
  }

  Future<void> _pickAndUpload(String uuid, ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 88,
      maxWidth: 2000,
    );
    if (picked == null || !mounted) return;
    await _upload(uuid, await picked.readAsBytes(), picked.name);
  }

  /// 桌面端直接弹系统文件框，不弹拍照 / 相册。
  Future<void> _pickFile(String uuid) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final files = result?.files ?? const <PlatformFile>[];
    if (files.isEmpty) return;
    final file = files.first;
    var bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null) return;
    await _upload(uuid, bytes, file.name);
  }

  Future<void> _upload(String uuid, Uint8List bytes, String fileName) async {
    if (!mounted) return;
    setState(() => _uploadingUuid = uuid);
    try {
      final url = await OssApi.uploadBytes(
        bytes: bytes,
        fileName: fileName,
        userId: SessionManager.instance.session.userId,
        fc: 'eval_v2',
        mime: mimeOfImage(fileName),
      );
      if (!mounted) return;
      final webpUrl = await asWebpUrl(
        url,
        fileName: fileName,
        userId: SessionManager.instance.session.userId,
      );
      if (!mounted) return;
      setState(() => _images[uuid] = webpUrl);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _uploadingUuid = null);
    }
  }

  Map<String, List<String>> _collect() {
    final answers = <String, List<String>>{};
    if (_isChoice) {
      if (_picked.isNotEmpty) answers[_firstUuid] = _picked.toList();
      return answers;
    }
    _images.forEach((uuid, url) {
      if (uuid.isNotEmpty && url.isNotEmpty) {
        answers[uuid] = <String>[url];
      }
    });
    return answers;
  }

  Future<void> _submit() async {
    if (_saving || !_ready) return;
    final answers = _collect();
    if (answers.isEmpty) return;
    setState(() => _saving = true);
    try {
      await ExamApi.answerQuestion(
        taskId: widget.taskId,
        questionId: widget.questionId,
        revising: widget.revising,
        answers: [
          for (final entry in answers.entries)
            (uuid: entry.key, answers: entry.value),
        ],
      );
      try {
        await ExamAnswerDraftStore.instance.save(
          widget.taskId,
          widget.questionId,
          answers,
        );
      } catch (_) {
        // 本地草稿失败不影响提交
      }
      widget.onDone(answers);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                widget.revising ? '订正' : '作答',
                style: textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (_isFill && widget.flows.length > 1) ...[
                const SizedBox(width: 8),
                Text(
                  '共 ${widget.flows.length} 空，逐空上传',
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const Spacer(),
              if (_saving)
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isChoice)
            _buildChoice()
          else if (_isFill)
            _buildFillImages(scheme, textTheme)
          else
            _buildSingleImage(scheme),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: !_ready || _saving ? null : _submit,
              child: Text(widget.revising ? '完成订正' : '完成本题'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChoice() {
    final options = ExamAnswerView._optionsOf(widget.flows.firstOrNull);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options)
          FilterChip(
            label: Text(option),
            selected: _picked.contains(option),
            onSelected: (selected) => setState(() {
              if (selected) {
                _picked.add(option);
              } else {
                _picked.remove(option);
              }
            }),
          ),
      ],
    );
  }

  /// 填空：每个小问一张作答图。
  Widget _buildFillImages(ColorScheme scheme, TextTheme textTheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final flow in widget.flows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 52,
                  child: Text(
                    '第 ${(flow['number'] as num?)?.toInt() ?? 1} 空',
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: _imageCell(
                    scheme,
                    ExamAnswerView.answerUuid(flow),
                    compact: true,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// 解答题：一张作答图。
  Widget _buildSingleImage(ColorScheme scheme) {
    return Align(
      alignment: Alignment.centerLeft,
      child: _imageCell(scheme, _firstUuid, compact: false),
    );
  }

  Widget _imageCell(ColorScheme scheme, String uuid, {required bool compact}) {
    final url = _images[uuid];
    final uploading = _uploadingUuid == uuid;
    if (url == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: uploading ? null : () => _chooseSource(uuid),
          icon: uploading
              ? const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add_photo_alternate_outlined, size: 18),
          label: Text(uploading ? '上传中…' : (compact ? '上传作答图' : '选择作答图片')),
        ),
      );
    }
    final height = compact ? 48.0 : 72.0;
    final width = compact ? 64.0 : 96.0;
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            url,
            width: width,
            height: height,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              width: width,
              height: height,
              color: scheme.surfaceContainerHighest,
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image_outlined, size: 16),
            ),
          ),
        ),
        const SizedBox(width: 10),
        TextButton(
          onPressed: uploading ? null : () => _chooseSource(uuid),
          child: Text(uploading ? '上传中…' : '重新选择'),
        ),
      ],
    );
  }
}

/// 任何一步失败都退回原图 URL。
Future<String> asWebpUrl(
  String url, {
  required String fileName,
  required String userId,
}) async {
  final path = url.toLowerCase().split('?').first;
  if (path.endsWith('.webp')) return url;
  try {
    final res = await Dio().get<List<int>>(
      '$url?x-oss-process=image/format,webp',
      options: Options(
        responseType: ResponseType.bytes,
        validateStatus: (_) => true,
      ),
    );
    final type = res.headers.value('content-type') ?? '';
    final data = res.data;
    if ((res.statusCode ?? 0) >= 300 ||
        !type.contains('webp') ||
        data == null ||
        data.isEmpty) {
      return url;
    }
    final base = fileName.replaceAll(RegExp(r'\.[^.]+$'), '');
    return OssApi.uploadBytes(
      bytes: Uint8List.fromList(data),
      fileName: '$base.webp',
      userId: userId,
      fc: 'eval_v2',
      mime: 'image/webp',
    );
  } catch (_) {
    return url;
  }
}

String mimeOfImage(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  return 'image/jpeg';
}

String _scoreText(double value) {
  return value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
}

/// 一到九十九的中文序号，给「一、单选题」这种标题用。
String _chineseNumber(int value) {
  const digits = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九'];
  if (value <= 0) return '$value';
  if (value < 10) return digits[value];
  if (value == 10) return '十';
  if (value < 20) return '十${digits[value % 10]}';
  final tens = value ~/ 10;
  final ones = value % 10;
  if (tens > 9) return '$value';
  return '${digits[tens]}十${ones == 0 ? '' : digits[ones]}';
}
