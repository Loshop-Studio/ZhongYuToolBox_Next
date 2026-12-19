import 'dart:async';
import 'dart:io';
import 'dart:developer';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/api_exception.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/storage/session_manager.dart';
import '../../core/util/feature_access.dart';
import '../../core/util/file_saver.dart';
import '../../data/api/exam_api.dart';
import '../../data/api/exam_mistake_api.dart';
import '../../data/api/oss_api.dart';
import '../../data/models/exam.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/html_capture.dart';
import '../../shared/widgets/plugin_actions.dart';
import '../../data/models/exam_paper_answers.dart';
import 'exam_paper_answer_page.dart';
import 'exam_question_view.dart';
import 'exam_review_store.dart';
import 'exam_sync_service.dart';

/// 测评详情：题目 / 概览 / 题目分析（复刻 ExamQuestionsView + Overview + Analysis）
class ExamDetailPage extends StatefulWidget {
  const ExamDetailPage({
    super.key,
    required this.taskId,
    required this.name,
    this.embedded = false,
    this.selectedQuestionId = 0,
    this.onSelectQuestion,
    this.onBack,
    this.onSubmitted,
    this.extraHelpIds = const <int>{},
    this.extraAnsweredIds = const <int>{},
    this.extraRevisedIds = const <int>{},
  });

  final int taskId;
  final String name;

  /// 嵌在测评页右栏时去掉 Scaffold / AppBar，保留题号栏、视图切换和操作。
  final bool embedded;

  /// 三栏模式：当前小题由外层托管，本页只渲染左栏的题目列表。
  final int selectedQuestionId;

  /// 三栏模式：点小题时回调外层（外层负责滑出测评列表、挂题目详情）。
  /// 为空表示单页模式，移动端弹底部抽屉。
  final void Function(int questionId, String title)? onSelectQuestion;

  /// 三栏模式：题目详情打开时，左栏头部显示的返回按钮。
  final VoidCallback? onBack;

  /// 交卷成功后的回调（外层刷新列表，状态会变成待批改）。
  final VoidCallback? onSubmitted;

  /// 外层追加的「求过讲解 / 已作答」题目 id（本地刚操作过、还没重拉列表时用）。
  final Set<int> extraHelpIds;
  final Set<int> extraAnsweredIds;

  /// 外层追加的「已订正」题目 id（订正提交后立即打勾）。
  final Set<int> extraRevisedIds;

  @override
  State<ExamDetailPage> createState() => _ExamDetailPageState();
}

class _ExamDetailPageState extends State<ExamDetailPage>
    with SingleTickerProviderStateMixin {
  final SessionManager _session = SessionManager.instance;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final TabController _tabController;

  bool _loading = true;
  String? _error;
  Map<String, dynamic> _task = <String, dynamic>{};
  int _examId = 0;
  List<ExamQuestion> _questions = <ExamQuestion>[];
  List<ExamGroup> _groups = <ExamGroup>[];

  /// 当前视图：0 题目 / 1 概览 / 2 分析
  int _view = 0;

  /// 当前小题：桌面端挂右栏，移动端弹底部抽屉
  int _selectedQuestion = 0;

  /// 题目列表里用灰字标出标准答案（右上角「⋯」里切换）
  bool _showStandardAnswers = false;
  bool _loadingStandardAnswers = false;
  final Map<int, String> _standardAnswers = <int, String>{};

  Map<String, dynamic>? _overview;
  Map<String, dynamic>? _analysis;

  /// 答题卡视图：题目视图缓存 + 已选答案 + 本地已作答标记
  final Map<int, Map<String, dynamic>> _sheetViews =
      <int, Map<String, dynamic>>{};
  final Map<int, Set<String>> _sheetPicked = <int, Set<String>>{};
  final Set<int> _answeredOverridesLocal = <int>{};
  bool _sheetLoading = false;

  /// 答题卡里非选择题的作答图：questionId → uuid → URL
  final Map<int, Map<String, String>> _sheetImages =
      <int, Map<String, String>>{};
  String? _sheetUploadingUuid;
  bool _sheetRequested = false;

  /// 只有未交卷时才显示答题卡
  bool _sheetAvailable = true;
  ExamReview? _review;

  bool _recognizing = false;
  bool _syncing = false;
  bool _exporting = false;
  bool _submitting = false;
  bool _autoBusy = false;
  String? _autoError;

  /// 是否处于订正模式（提交走 RevisingAnswerAsync / CompleteAsync?isRevising=true）
  bool _revising = false;

  String? _captureHtml;
  Completer<Uint8List?>? _captureCompleter;

  String get _accountKey =>
      '${Uri.tryParse(_session.session.apiBaseUrl)?.origin ?? ''}|${_session.session.userId}';

  String get _studentId => _session.session.userId;

  bool get _active => mounted && _session.session.userId == _studentId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabCount, vsync: this)
      ..addListener(_onTabIndexChanged);
    _load();
  }

  void _onTabIndexChanged() {
    // 抽屉里切换视图时是代码改 index，这里同步回来
    if (_tabController.indexIsChanging) return;
    final next = _tabController.index;
    if (next != _view) setState(() => _view = next);
  }

  /// 答题卡只在「未交卷」时出现；已交卷 / 订正流程不显示。
  int get _tabCount => _sheetAvailable ? 4 : 3;

  /// 任务状态变化后重建 TabController（长度跟着「答题卡」在不在走）。
  void _syncTabCount() {
    final next = _tabCount;
    if (next == _tabController.length) return;
    final index = _view.clamp(0, next - 1);
    _tabController.removeListener(_onTabIndexChanged);
    _tabController.dispose();
    _tabController = TabController(
      length: next,
      vsync: this,
      initialIndex: index,
    )..addListener(_onTabIndexChanged);
    if (next == 3 && _view == 3) _view = 0;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      var task = await ExamApi.getTask(widget.taskId);
      // 待订正 / 订正待批 / 订正批改中：换成订正任务（题目带 needRevise）
      final state = (task['state'] as num?)?.toInt() ?? 0;
      final revising =
          state == TaskState.toCorrect ||
          state == TaskState.waitRevise ||
          state == TaskState.revising;
      if (revising) {
        try {
          task = await ExamApi.getRevisingTask(widget.taskId);
        } catch (_) {
          // 订正接口失败就用原任务，至少能看题目
        }
      }
      _revising = revising;
      // 刷新时接口偶尔回空（比如刚批量作答完被限流），沿用已知的 examId 别把页面打崩
      final examId = (task['examId'] as num?)?.toInt() ?? _examId;
      if (examId <= 0) throw ApiException('测评缺少有效 examId');

      final overviewFuture = ExamApi.getOverview(
        examId,
      ).then<Map<String, dynamic>?>((v) => v).catchError((_) => null);
      final analysisFuture = ExamApi.getQuestionAnalysis(
        examId,
      ).then<Map<String, dynamic>?>((v) => v).catchError((_) => null);

      final questions = ExamApi.questionsOf(task);
      final groups = ExamApi.groupsOf(task);

      final overview = await overviewFuture;
      final analysis = await analysisFuture;

      ExamReview? review = await ExamReviewStore.instance.getReview(
        _accountKey,
        widget.taskId,
      );
      if (ExamReviewStore.canAnalyzeWrongQuestions(analysis)) {
        try {
          review = await _saveReview(task, analysis!, examId);
        } catch (e, stackTrace) {
          // 错题识别是附加能力，失败不能阻止用户进入测评。
          log(
            '[测评详情] 自动识别错题失败 taskId=${widget.taskId}: $e',
            name: 'Assessment',
            stackTrace: stackTrace,
          );
        }
      }

      if (!mounted) return;
      setState(() {
        _task = task;
        _examId = examId;
        _questions = questions;
        _groups = groups;
        // 保留当前小题（返回时重新拉一遍数据，别把选中项冲回第一题）
        _selectedQuestion = questions.any((q) => q.id == _selectedQuestion)
            ? _selectedQuestion
            : (questions.isEmpty ? 0 : questions.first.id);
        _overview = overview;
        _analysis = analysis;
        _review = review;
        _loading = false;
      });
      _syncTabCount();
    } catch (e) {
      if (!mounted) return;
      // 已经有数据时刷新失败只提示，不把整页换成错误页
      if (_task.isNotEmpty) {
        showToast(context, '刷新失败：${errorText(e)}');
        return;
      }
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<ExamReview> _saveReview(
    Map<String, dynamic> task,
    Map<String, dynamic> analysis,
    int examId,
  ) async {
    final detected = ExamReviewStore.analysisWrongQuestions(
      task,
      analysis,
      _studentId,
    );
    final review = ExamReview(
      taskId: widget.taskId,
      examId: examId,
      name: (task['examName'] ?? '测评').toString(),
      questionIds: detected.questions
          .map((q) => (q['id'] as num?)?.toInt() ?? 0)
          .where((e) => e > 0)
          .toList(),
      numbers: detected.questions
          .map((q) => (q['number'] ?? q['name'] ?? '').toString())
          .toList(),
      unmatched: detected.unmatched,
      checkedAt: DateTime.now().toIso8601String(),
    );
    await ExamReviewStore.instance.saveReview(_accountKey, review);
    return review;
  }

  Future<void> _recognize() async {
    setState(() => _recognizing = true);
    try {
      final task = await ExamApi.getTask(widget.taskId);
      final analysis = await ExamApi.getQuestionAnalysis(_examId);
      final review = await _saveReview(task, analysis, _examId);
      if (!mounted) return;
      setState(() => _review = review);
      showToast(context, '已重新识别本人错题');
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _recognizing = false);
    }
  }

  Future<void> _syncMistakes() async {
    final review = _review;
    if (review == null || review.questionIds.isEmpty) {
      showToast(context, '请先完成自动识别');
      return;
    }
    setState(() => _syncing = true);
    try {
      final result = await ExamSyncService.syncExamMistakes(
        widget.taskId,
        _accountKey,
        _studentId,
        capture: _capture,
        isActive: () => _active,
      );
      if (!mounted) return;
      final buffer = StringBuffer();
      if (result.saved > 0) buffer.write('已加入官方错题本 ${result.saved} 题');
      if (result.pending > 0) buffer.write('，${result.pending} 题待同步');
      if (buffer.isEmpty) buffer.write('没有需要同步的错题');
      showToast(context, buffer.toString());
      await ExamReviewStore.instance.setReviewMessage(
        _accountKey,
        widget.taskId,
        buffer.toString(),
      );
      if (!mounted) return;
      final refreshed = await ExamReviewStore.instance.getReview(
        _accountKey,
        widget.taskId,
      );
      setState(() => _review = refreshed);
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<Uint8List?> _capture(String html) async {
    final completer = Completer<Uint8List?>();
    setState(() {
      _captureHtml = html;
      _captureCompleter = completer;
    });
    return completer.future;
  }

  void _onCaptured(Uint8List? bytes) {
    final completer = _captureCompleter;
    _captureCompleter = null;
    _captureHtml = null;
    if (mounted) setState(() {});
    completer?.complete(bytes);
  }

  Future<void> _exportAnswers() async {
    setState(() => _exporting = true);
    try {
      final bytes = await ExamMistakeApi.exportObjectiveAnswers(_examId);
      final name = (_task['examName'] ?? '测评').toString();
      final path = await FileSaver.save('$name-客观题答案.xlsx', bytes);
      if (!mounted) return;
      showToast(context, path == null ? '已取消保存' : '已保存：$path');
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// 客观题（单选 / 多选 / 判断）自动作答或自动订正。
  ///
  /// 已批改：标准答案取 `GetQuestionViewAsync` 的 `examComments`；
  /// 未批改：从 `ExportWordAsync?showAnswer=true` 导出的 docx 里解析 `【答案】`。
  Future<void> _autoAnswerObjective() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    if (_examId <= 0 || _questions.isEmpty) return;
    // 订正模式只处理需要订正的题；作答模式全试一遍（非客观题会被跳过）
    final targets = <ExamQuestion>[
      for (final question in _questions)
        if (!_revising || question.needRevise || question.revisingResult == 0)
          question,
    ];
    if (targets.isEmpty) {
      showToast(context, _revising ? '没有需要订正的题目' : '没有可作答的题目');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_revising ? '自动订正客观题' : '自动作答客观题'),
        content: Text(
          _revising
              ? '将按标准答案自动订正 ${targets.length} 道客观题，确定继续吗？'
              : '将按标准答案自动作答 ${targets.length} 道客观题，确定继续吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('开始'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _autoBusy = true;
      _autoError = null;
    });
    var done = 0;
    try {
      // 未批改：先试学生答卷接口的标准答案，再退到导出试卷里的【答案】
      var paperAnswers =
          const <int, List<({String uuid, List<String> answers})>>{};
      var docAnswers = const <int, String>{};
      if (!_revising) {
        try {
          final paper = await ExamApi.getStudentPaperDetail(
            examId: _examId,
            studentId: int.tryParse(_studentId) ?? 0,
          );
          paperAnswers = ExamApi.paperAnswers(paper);
        } catch (_) {
          // 学生账号一般拿不到，继续走 docx
        }
        try {
          final testPaperId = (_task['testPagerId'] as num?)?.toInt() ?? 0;
          if (testPaperId > 0) {
            final bytes = await ExamApi.exportWord(
              testPaperId: testPaperId,
              showAnswer: true,
            );
            docAnswers = ExamPaperAnswers.parseDocx(bytes);
          }
        } catch (_) {
          // 导出失败就只用题目视图里的答案
        }
      }
      for (var start = 0; start < targets.length; start += 2) {
        if (!mounted) return;
        final chunk = targets.skip(start).take(2).toList();
        final results = await Future.wait(
          chunk.map(
            (question) => _autoAnswerOne(
              question,
              docAnswers[question.number],
              paperAnswers[question.id],
            ),
          ),
        );
        done += results.where((ok) => ok).length;
        if (!mounted) return;
        setState(() {});
        // 题多时别把服务端打满（会被限流，界面就刷不出来）
        if (start + 2 < targets.length) {
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
      }
      if (!mounted) return;
      showToast(
        context,
        done > 0
            ? '已自动${_revising ? '订正' : '作答'} $done 题'
                  '${done < targets.length ? '，其余 ${targets.length - done} 题未处理（非客观题或没取到答案）' : ''}'
            : (_autoError != null
                  ? '自动处理失败：$_autoError'
                  : '没有可自动处理的客观题（没取到标准答案）'),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _autoBusy = false);
    }
  }

  /// 单题自动作答/订正；返回是否真的提交了。
  ///
  /// 答案优先级：批改里的 `examComments` → 学生答卷接口的 `standardAnswers`
  /// → 导出 docx 里的 `【答案】`。
  Future<bool> _autoAnswerOne(
    ExamQuestion question,
    String? docAnswer,
    List<({String uuid, List<String> answers})>? paperAnswer,
  ) async {
    try {
      final views = await ExamMistakeApi.officialView(_examId, question.id);
      if (views.isEmpty) {
        _autoError ??= '题目视图为空';
        return false;
      }
      var answers = ExamApi.objectiveAnswers(views.first);
      if (answers.isEmpty && paperAnswer != null && paperAnswer.isNotEmpty) {
        answers = paperAnswer;
      }
      if (answers.isEmpty && docAnswer != null && docAnswer.isNotEmpty) {
        answers = ExamApi.answersFromDoc(views.first, docAnswer);
      }
      if (answers.isEmpty) return false;
      await ExamApi.answerQuestion(
        taskId: widget.taskId,
        questionId: question.id,
        answers: answers,
        revising: _revising,
      );
      return true;
    } catch (e) {
      _autoError ??= errorText(e);
      return false;
    }
  }

  /// 点成绩行 → 该学生的整份答卷（二级页面）。
  void _openStudentPaper(Map<String, dynamic> student) {
    final studentId = (student['studentId'] as num?)?.toInt() ?? 0;
    if (studentId <= 0 || _examId <= 0) return;
    final name = (student['studentName'] ?? '').toString();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExamStudentPaperPage(
          examId: _examId,
          studentId: studentId,
          title: name.isEmpty ? '学生答卷' : '$name 的答卷',
        ),
      ),
    );
  }

  /// 收藏 / 取消收藏（SetExamTaskCollectAsync）。
  Future<void> _toggleCollect() async {
    final current = _task['isCollect'] == true;
    final next = !current;
    setState(() => _task = {..._task, 'isCollect': next});
    try {
      await ExamApi.setCollect(examTaskId: widget.taskId, isCollect: next);
      if (!mounted) return;
      showToast(context, next ? '已收藏' : '已取消收藏');
    } catch (e) {
      if (!mounted) return;
      setState(() => _task = {..._task, 'isCollect': current});
      showToast(context, errorText(e));
    }
  }

  /// 下载试卷（docx）：由用户勾选是否带答案。
  Future<void> _downloadPaper() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    final testPaperId = (_task['testPagerId'] as num?)?.toInt() ?? 0;
    if (testPaperId <= 0) {
      showToast(context, '这份测评没有试卷编号');
      return;
    }
    var withAnswer = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('下载试卷'),
          content: Row(
            children: [
              const Expanded(child: Text('包含答案与解析')),
              Switch(
                value: withAnswer,
                onChanged: (value) => setLocal(() => withAnswer = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('下载'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _exporting = true);
    try {
      final bytes = await ExamApi.exportWord(
        testPaperId: testPaperId,
        showAnswer: withAnswer,
      );
      final name = (_task['examName'] ?? '测评').toString();
      final path = await FileSaver.save(
        '$name-试卷${withAnswer ? '-含答案' : ''}.docx',
        bytes,
      );
      if (!mounted) return;
      showToast(context, path == null ? '已取消保存' : '已保存：$path');
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Stack(
      children: [
        // 分栏布局要铺满整页：Align + maxWidth 会让左右两侧留白
        Positioned.fill(child: _buildBody()),
        if (_captureHtml != null)
          Positioned(
            left: -4000,
            top: 0,
            child: SizedBox(
              width: 720,
              child: HtmlCapture(html: _captureHtml!, onCaptured: _onCaptured),
            ),
          ),
      ],
    );

    if (widget.embedded) {
      return Column(
        children: [
          _buildEmbeddedHeader(),
          Expanded(child: content),
        ],
      );
    }

    return Scaffold(
      key: _scaffoldKey,
      endDrawer: context.isPhoneLayout ? _buildSettingsDrawer() : null,
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: Text(
          widget.name.isEmpty ? '测评详情' : widget.name,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (context.isPhoneLayout)
            _buildMoreButton()
          else ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(
                child: SizedBox(
                  width: 232,
                  height: 44,
                  child: _buildViewSelector(),
                ),
              ),
            ),
            IconButton(
              tooltip: _wrongCount > 0 ? '加入错题本（$_wrongCount 题）' : '加入错题本',
              onPressed: _syncing ? null : _syncMistakes,
              icon: _syncing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.playlist_add_check),
            ),
            IconButton(
              tooltip: '重新识别',
              onPressed: _recognizing ? null : _recognize,
              icon: _recognizing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: '导出客观题答案',
              onPressed: _exporting ? null : _exportAnswers,
              icon: const Icon(Icons.download_outlined),
            ),
          ],
          _buildPluginAction(),
          const SizedBox(width: 4),
        ],
      ),
      body: content,
    );
  }

  Widget _buildViewSelector() {
    final scheme = Theme.of(context).colorScheme;
    return TabBar(
      controller: _tabController,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      labelPadding: const EdgeInsets.symmetric(horizontal: 14),
      labelColor: scheme.onPrimaryContainer,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicator: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      labelStyle: Theme.of(
        context,
      ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      unselectedLabelStyle: Theme.of(context).textTheme.labelLarge,
      onTap: (index) {
        if (index != _view) setState(() => _view = index);
      },
      tabs: const [
        Tab(text: '题目'),
        Tab(text: '概览'),
        Tab(text: '分析'),
        Tab(text: '答题卡'),
      ],
    );
  }

  Widget _buildPluginAction() {
    return PluginActionButton(
      posId: PluginPositions.exerciseDetail,
      pageContext: {
        'posId': PluginPositions.exerciseDetail,
        'taskId': widget.taskId,
        'name': widget.name,
        'view': _view,
        'wrongCount': _wrongCount,
        'task': _task,
        'questionCount': _questions.length,
        'questions': [for (final question in _questions) question.raw],
      },
    );
  }

  /// 桌面端右栏预览头部：标题 + 视图切换 + 操作菜单。
  Widget _buildEmbeddedHeader() {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final busy = _syncing || _recognizing || _exporting;
    final canUseOwnerOnlyFeatures = FeatureAccess.canSeeOwnerOnlyFeatures;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(widget.onBack == null ? 16 : 4, 6, 6, 0),
          child: Row(
            children: [
              if (widget.onBack != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: '返回题目列表',
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back, size: 20),
                ),
              Expanded(
                child: Text(
                  widget.name.isEmpty ? '测评详情' : widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (busy) ...[
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ],
              _buildPluginAction(),
              PopupMenuButton<String>(
                tooltip: '更多操作',
                onSelected: _onEmbeddedAction,
                itemBuilder: (_) => [
                  if (canUseOwnerOnlyFeatures)
                    PopupMenuItem<String>(
                      value: 'answers',
                      child: Row(
                        children: [
                          Icon(
                            _showStandardAnswers
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          const Text('标出标准答案'),
                        ],
                      ),
                    ),
                  PopupMenuItem<String>(
                    value: 'sync',
                    enabled: !_syncing,
                    child: _buildMenuItem(
                      Icons.playlist_add_check,
                      _wrongCount > 0 ? '加入错题本（$_wrongCount 题）' : '加入错题本',
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'recognize',
                    enabled: !_recognizing,
                    child: _buildMenuItem(Icons.refresh, '重新识别本人错题'),
                  ),
                  PopupMenuItem<String>(
                    value: 'export',
                    enabled: !_exporting,
                    child: _buildMenuItem(Icons.download_outlined, '导出客观题答案'),
                  ),
                  PopupMenuItem<String>(
                    value: 'collect',
                    child: _buildMenuItem(
                      _task['isCollect'] == true
                          ? Icons.star
                          : Icons.star_border,
                      _task['isCollect'] == true ? '取消收藏' : '收藏',
                    ),
                  ),
                  if (canUseOwnerOnlyFeatures) ...[
                    PopupMenuItem<String>(
                      value: 'auto',
                      enabled: !_autoBusy,
                      child: _buildMenuItem(
                        Icons.auto_fix_high,
                        _revising ? '自动订正客观题' : '自动作答客观题',
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'paper',
                      enabled: !_exporting,
                      child: _buildMenuItem(
                        Icons.file_download_outlined,
                        '下载试卷（docx）',
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(height: 44, child: _buildViewSelector()),
          ),
        ),
        Divider(
          height: 1,
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ],
    );
  }

  Widget _buildMenuItem(IconData icon, String label) {
    return Row(
      children: [Icon(icon, size: 18), const SizedBox(width: 12), Text(label)],
    );
  }

  void _onEmbeddedAction(String value) {
    switch (value) {
      case 'answers':
        unawaited(_toggleStandardAnswers());
      case 'sync':
        unawaited(_syncMistakes());
      case 'recognize':
        unawaited(_recognize());
      case 'export':
        unawaited(_exportAnswers());
      case 'auto':
        unawaited(_autoAnswerObjective());
      case 'collect':
        unawaited(_toggleCollect());
      case 'paper':
        unawaited(_downloadPaper());
    }
  }

  int get _wrongCount => _review?.questionIds.length ?? 0;

  /// 任务状态（见 [TaskState]），用来判断有没有交卷。
  int? get _taskState {
    final value = _task['taskState'] ?? _task['state'];
    return value is num ? value.toInt() : null;
  }

  /// 移动端标题栏放不下，收进「⋯」，点开是右侧抽屉
  Widget _buildMoreButton() {
    return IconButton(
      tooltip: '更多',
      icon: const Icon(Icons.more_vert),
      onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
    );
  }

  Widget _buildSettingsDrawer() {
    final scheme = Theme.of(context).colorScheme;
    final count = _wrongCount;
    final canUseOwnerOnlyFeatures = FeatureAccess.canSeeOwnerOnlyFeatures;

    Widget viewTile(String label, IconData icon, int value) {
      final selected = _view == value;
      return ListTile(
        leading: Icon(icon, color: selected ? scheme.primary : null),
        title: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? scheme.primary : null,
          ),
        ),
        trailing: selected
            ? Icon(Icons.check, size: 18, color: scheme.primary)
            : null,
        selected: selected,
        onTap: () {
          Navigator.of(context).pop();
          if (_view != value) {
            setState(() => _view = value);
            _tabController.index = value;
          }
        },
      );
    }

    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Text(
                widget.name.isEmpty ? '测评详情' : widget.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const Divider(height: 1),
            viewTile('题目', Icons.list_alt_outlined, 0),
            viewTile('概览', Icons.dashboard_outlined, 1),
            viewTile('分析', Icons.insights_outlined, 2),
            viewTile('答题卡', Icons.grid_view_outlined, 3),
            const Divider(height: 1),
            if (canUseOwnerOnlyFeatures) ...[
              ListTile(
                leading: const Icon(Icons.label_outline),
                title: const Text('标出标准答案'),
                subtitle: Text(
                  _loadingStandardAnswers ? '正在读取作答…' : '在题目列表里用灰字显示',
                ),
                trailing: _showStandardAnswers
                    ? Icon(Icons.check, size: 18, color: scheme.primary)
                    : null,
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(_toggleStandardAnswers());
                },
              ),
              const Divider(height: 1),
            ],
            ListTile(
              leading: const Icon(Icons.playlist_add_check),
              title: const Text('加入错题本'),
              subtitle: Text(count > 0 ? '已识别 $count 题' : '尚未识别错题'),
              enabled: !_syncing,
              onTap: _syncing
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      unawaited(_syncMistakes());
                    },
            ),
            ListTile(
              leading: const Icon(Icons.refresh),
              title: const Text('重新识别本人错题'),
              enabled: !_recognizing,
              onTap: _recognizing
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      unawaited(_recognize());
                    },
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: const Text('导出客观题答案'),
              enabled: !_exporting,
              onTap: _exporting
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      unawaited(_exportAnswers());
                    },
            ),
            ListTile(
              leading: Icon(
                _task['isCollect'] == true ? Icons.star : Icons.star_border,
              ),
              title: Text(_task['isCollect'] == true ? '取消收藏' : '收藏'),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(_toggleCollect());
              },
            ),
            if (canUseOwnerOnlyFeatures) ...[
              ListTile(
                leading: const Icon(Icons.auto_fix_high),
                title: Text(_revising ? '自动订正客观题' : '自动作答客观题'),
                subtitle: const Text('按标准答案批量提交判断题 / 选择题'),
                enabled: !_autoBusy,
                onTap: _autoBusy
                    ? null
                    : () {
                        Navigator.of(context).pop();
                        unawaited(_autoAnswerObjective());
                      },
              ),
              ListTile(
                leading: const Icon(Icons.file_download_outlined),
                title: const Text('下载试卷（docx）'),
                subtitle: const Text('可选择是否包含答案'),
                enabled: !_exporting,
                onTap: _exporting
                    ? null
                    : () {
                        Navigator.of(context).pop();
                        unawaited(_downloadPaper());
                      },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(text: '正在加载测评…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);

    // 概览 / 分析 与题目结构无关，直接铺满
    if (_view != 0) return _buildContent();

    final wrong = _review?.questionIds.toSet() ?? const <int>{};
    // 三栏模式：外层测评页托管当前小题，这里只出题目列表。
    final staged = widget.onSelectQuestion != null;
    final list = ExamGroupedQuestionList(
      groups: _groups,
      selectedId: staged ? widget.selectedQuestionId : _selectedQuestion,
      wrongIds: wrong,
      helpIds: {
        for (final question in _questions)
          if (question.askForHelp) question.id,
        ...widget.extraHelpIds,
      },
      answeredIds: {
        for (final question in _questions)
          if (question.completed) question.id,
        ...widget.extraAnsweredIds,
      },
      reviseIds: {
        for (final question in _questions)
          if (question.needRevise) question.id,
      },
      revisedIds: {
        for (final question in _questions)
          if (question.revisingResult > 0) question.id,
      },
      answers: FeatureAccess.canSeeOwnerOnlyFeatures && _showStandardAnswers
          ? _standardAnswers
          : const <int, String>{},
      onSelect: (id) {
        if (staged) {
          final index = _questions.indexWhere((q) => q.id == id);
          final number = index >= 0 ? _questions[index].number : 0;
          widget.onSelectQuestion!(id, number > 0 ? '第 $number 题' : '题目');
          return;
        }
        final index = _questions.indexWhere((q) => q.id == id);
        final number = index >= 0 ? _questions[index].number : 0;
        _openQuestionPage(id, number > 0 ? '第 $number 题' : '题目');
      },
    );
    // 未交卷时，列表最下面挂「提交」
    final state = _taskState;
    final notSubmitted = state == null || state <= TaskState.toDo;
    // 未交卷、或处于订正流程时，底部挂提交按钮
    if (!notSubmitted && !_revising) return list;
    return Column(
      children: [
        Expanded(child: list),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submitting ? null : _submitTask,
                icon: _submitting
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
                label: Text(_submitting ? '提交中…' : (_revising ? '提交订正' : '提交')),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 交卷：`CompleteAsync`，提交后刷新详情并通知外层列表。
  Future<void> _submitTask() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_revising ? '提交订正' : '提交测评'),
        content: Text(_revising ? '提交后本次订正视为完成，确定提交吗？' : '提交后本次作答应视为完成，确定提交吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('提交'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _submitting = true);
    try {
      await ExamApi.completeTask(taskId: widget.taskId, isRevising: _revising);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('已提交')));
      await _load();
      widget.onSubmitted?.call();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ---------- 答题卡 ----------
  /// 答题卡视图：只放各题的作答区，不显示题干。
  Widget _buildAnswerSheet() {
    _ensureSheet();
    if (_sheetLoading && _sheetViews.isEmpty) {
      return const LoadingView(text: '正在读取答题卡…');
    }
    if (_questions.isEmpty) {
      return const EmptyView(icon: Icons.grid_view_outlined, text: '暂无题目');
    }
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        for (final group in _groups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
            child: Text(
              '${group.number > 0 ? '${_chineseNo(group.number)}、' : ''}'
                      '${group.name}'
                  .trim(),
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final question in group.questions) _buildSheetRow(question),
        ],
        const SizedBox(height: 8),
        Text(
          '点选项即保存；填空题 / 解答题请到「题目」里作答',
          style: textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildSheetRow(ExamQuestion question) {
    final theme = Theme.of(context);
    final view = _sheetViews[question.id];
    final flows = (view?['qstFlows'] as List?) ?? const [];
    Map<String, dynamic>? choiceFlow;
    for (final flow in flows.whereType<Map>()) {
      final options = flow['options'];
      if (options is List && options.isNotEmpty) {
        choiceFlow = Map<String, dynamic>.from(flow);
        break;
      }
    }
    final options =
        (choiceFlow?['options'] as List?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    final picked = _sheetPicked[question.id] ?? const <String>{};
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '${question.number}',
              style: theme.textTheme.labelLarge,
            ),
          ),
          if (options.isEmpty)
            Expanded(child: _buildSheetImageCells(question, flows))
          else
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in options)
                    ChoiceChip(
                      label: Text(option),
                      selected: picked.contains(option),
                      onSelected: (_) =>
                          _sheetPick(question, choiceFlow!, option),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _ensureSheet() {
    if (_sheetRequested || _loading) return;
    _sheetRequested = true;
    unawaited(_loadSheetViews());
  }

  Future<void> _loadSheetViews() async {
    if (_examId <= 0 || _questions.isEmpty) return;
    setState(() => _sheetLoading = true);
    try {
      for (var start = 0; start < _questions.length; start += 3) {
        if (!mounted) return;
        final chunk = _questions.skip(start).take(3).toList();
        await Future.wait(
          chunk.map((question) async {
            try {
              final views = await ExamMistakeApi.officialView(
                _examId,
                question.id,
              );
              if (views.isEmpty) return;
              _sheetViews[question.id] = views.first;
              _sheetPicked[question.id] = _pickFromView(views.first);
              final images = _imagesFromView(views.first);
              if (images.isNotEmpty) _sheetImages[question.id] = images;
            } catch (_) {
              // 单题失败不影响其它题
            }
          }),
        );
        if (!mounted) return;
        setState(() {});
      }
    } finally {
      if (mounted) setState(() => _sheetLoading = false);
    }
  }

  /// 已有作答回填（answerList 优先，其次 qstAnswers）。
  static Set<String> _pickFromView(Map<String, dynamic> view) {
    final result = <String>{};
    for (final item
        in ((view['answerList'] as List?) ?? const []).whereType<Map>()) {
      final raw = item['examAnswers'];
      if (raw is List) {
        result.addAll(raw.map((e) => e.toString()).where((e) => e.isNotEmpty));
      }
    }
    if (result.isEmpty) {
      for (final item
          in ((view['qstAnswers'] as List?) ?? const []).whereType<Map>()) {
        final raw = item['answers'];
        if (raw is List) {
          result.addAll(
            raw.map((e) => e.toString()).where((e) => e.isNotEmpty),
          );
        }
      }
    }
    return result;
  }

  /// 从题目视图里取每空的作答图（answerList[].examAnswers）。
  static Map<String, String> _imagesFromView(Map<String, dynamic> view) {
    final result = <String, String>{};
    for (final item
        in ((view['answerList'] as List?) ?? const []).whereType<Map>()) {
      final uuid = item['uuid']?.toString() ?? '';
      final raw = item['examAnswers'];
      if (uuid.isEmpty || raw is! List || raw.isEmpty) continue;
      final first = raw.first.toString();
      if (first.startsWith('http')) result[uuid] = first;
    }
    return result;
  }

  /// 答题卡点选项：单选直接替换，多选切换，然后立即提交该题。
  Future<void> _sheetPick(
    ExamQuestion question,
    Map<String, dynamic> flow,
    String option,
  ) async {
    final multi = question.itemType == ExamQuestionType.multiple;
    final picked = {...?_sheetPicked[question.id]};
    if (multi) {
      if (!picked.add(option)) picked.remove(option);
    } else {
      picked
        ..clear()
        ..add(option);
    }
    setState(() => _sheetPicked[question.id] = picked);
    if (picked.isEmpty) return;
    final uuid = ExamAnswerView.answerUuid(flow);
    if (uuid.isEmpty) return;
    try {
      await ExamApi.answerQuestion(
        taskId: widget.taskId,
        questionId: question.id,
        answers: [(uuid: uuid, answers: picked.toList())],
        revising: _revising,
      );
      if (!mounted) return;
      setState(() => _answeredOverridesLocal.add(question.id));
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    }
  }

  /// 非选择题：每个空一行「第 N 空 + 上传作答图 / 缩略图」。
  Widget _buildSheetImageCells(ExamQuestion question, List flows) {
    final theme = Theme.of(context);
    final rows = <Widget>[];
    for (final flow in flows.whereType<Map>()) {
      final map = Map<String, dynamic>.from(flow);
      if (ExamAnswerView.answerUuid(map).isEmpty) continue;
      rows.add(_buildSheetImageRow(question, map));
    }
    if (rows.isEmpty) {
      return Text(
        '加载中…',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }

  Widget _buildSheetImageRow(ExamQuestion question, Map<String, dynamic> flow) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final uuid = ExamAnswerView.answerUuid(flow);
    final url = _sheetImages[question.id]?[uuid];
    final uploading = _sheetUploadingUuid == uuid;
    final number = (flow['number'] as num?)?.toInt() ?? 1;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              '第 $number 空',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (url != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.network(
                url,
                width: 56,
                height: 40,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 56,
                  height: 40,
                  color: scheme.surfaceContainerHighest,
                  alignment: Alignment.center,
                  child: const Icon(Icons.broken_image_outlined, size: 16),
                ),
              ),
            ),
            const SizedBox(width: 6),
            TextButton(
              onPressed: uploading
                  ? null
                  : () => _uploadSheetImage(question, flow),
              child: Text(uploading ? '上传中…' : '重新选择'),
            ),
          ] else
            OutlinedButton.icon(
              onPressed: uploading
                  ? null
                  : () => _uploadSheetImage(question, flow),
              icon: uploading
                  ? const SizedBox.square(
                      dimension: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_photo_alternate_outlined, size: 16),
              label: Text(uploading ? '上传中…' : '上传作答图'),
            ),
        ],
      ),
    );
  }

  /// 桌面弹文件框，手机拍照 / 相册。
  Future<({Uint8List bytes, String name})?> _pickSheetImage() async {
    if (context.isDesktopLayout) {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final files = result?.files ?? const <PlatformFile>[];
      if (files.isEmpty) return null;
      final file = files.first;
      var bytes = file.bytes;
      if (bytes == null && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (bytes == null) return null;
      return (bytes: bytes, name: file.name);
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
    if (source == null) return null;
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 88,
      maxWidth: 2000,
    );
    if (picked == null) return null;
    return (bytes: await picked.readAsBytes(), name: picked.name);
  }

  /// 上传该空的作答图并立即提交（订正模式走 RevisingAnswerAsync）。
  Future<void> _uploadSheetImage(
    ExamQuestion question,
    Map<String, dynamic> flow,
  ) async {
    if (_sheetUploadingUuid != null) return;
    final uuid = ExamAnswerView.answerUuid(flow);
    if (uuid.isEmpty) return;
    final picked = await _pickSheetImage();
    if (picked == null || !mounted) return;
    setState(() => _sheetUploadingUuid = uuid);
    try {
      final userId = SessionManager.instance.session.userId;
      final rawUrl = await OssApi.uploadBytes(
        bytes: picked.bytes,
        fileName: picked.name,
        userId: userId,
        fc: 'eval_v2',
        mime: mimeOfImage(picked.name),
      );
      final url = await asWebpUrl(
        rawUrl,
        fileName: picked.name,
        userId: userId,
      );
      if (!mounted) return;
      setState(() {
        (_sheetImages[question.id] ??= <String, String>{})[uuid] = url;
      });
      await ExamApi.answerQuestion(
        taskId: widget.taskId,
        questionId: question.id,
        answers: [
          (uuid: uuid, answers: [url]),
        ],
        revising: _revising,
      );
      if (!mounted) return;
      setState(() => _answeredOverridesLocal.add(question.id));
    } catch (e) {
      if (!mounted) return;
      showToast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _sheetUploadingUuid = null);
    }
  }

  Widget _buildContent() {
    switch (_view) {
      case 3:
        return _buildAnswerSheet();
      case 1:
        return _buildOverview();
      case 2:
        return _buildAnalysis();
      default:
        return const SizedBox.shrink();
    }
  }

  /// 「⋯」里切换：题目列表用灰字标出标准答案。
  Future<void> _toggleStandardAnswers() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    if (_showStandardAnswers) {
      setState(() => _showStandardAnswers = false);
      return;
    }
    setState(() => _showStandardAnswers = true);
    if (_loadingStandardAnswers || _standardAnswers.length >= _questions.length)
      return;
    await _loadStandardAnswers();
  }

  /// 逐题拉一次作答（只保留选择题/判断题，图片作答跳过），4 路并发。
  Future<void> _loadStandardAnswers() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    if (_examId <= 0 || _loadingStandardAnswers) return;
    setState(() => _loadingStandardAnswers = true);
    try {
      for (var start = 0; start < _questions.length; start += 4) {
        if (!mounted) return;
        final chunk = _questions.skip(start).take(4).toList();
        await Future.wait(
          chunk.map((question) async {
            try {
              final views = await ExamMistakeApi.officialView(
                _examId,
                question.id,
              );
              if (views.isEmpty) return;
              final label = ExamApi.standardAnswerLabel(views.first);
              if (label != null) _standardAnswers[question.id] = label;
            } catch (_) {
              // 单题失败不影响其它题
            }
          }),
        );
        if (!mounted) return;
        setState(() {});
      }
    } finally {
      if (mounted) setState(() => _loadingStandardAnswers = false);
    }
  }

  /// 移动端：点小题进整页详情（和桌面右栏一致，不再用底部抽屉）。
  /// 移动端：点小题进整页详情（和桌面右栏一致，不再用底部抽屉）。
  /// 返回后重新拉一次详情，让「求讲解 / 已完成」标记即时反映到题目列表。
  Future<void> _openQuestionPage(int id, String title) async {
    setState(() => _selectedQuestion = id);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ExamQuestionPage(
          taskId: widget.taskId,
          examId: _examId,
          questionId: id,
          title: title,
          taskState: _taskState,
        ),
      ),
    );
    if (!mounted) return;
    await _load();
  }

  // ---------- 概览 ----------
  Widget _buildOverview() {
    final overview = _overview;
    if (overview == null) {
      return const EmptyView(
        icon: Icons.data_exploration_outlined,
        text: '暂无概览数据',
      );
    }
    final progressItems =
        <({String label, Map<String, dynamic>? data, Color color})>[
          (
            label: '未提交',
            data: _map(overview['unSubmitItem']),
            color: Theme.of(context).colorScheme.error,
          ),
          (
            label: '未批改',
            data: _map(overview['unCorrectItem']),
            color: Theme.of(context).colorScheme.tertiary,
          ),
          (
            label: '未修订',
            data: _map(overview['unRevisingItem']),
            color: Theme.of(context).colorScheme.primary,
          ),
          (
            label: '修订未批',
            data: _map(overview['unRevisingCorrectItem']),
            color: Theme.of(context).colorScheme.secondary,
          ),
          (
            label: '已完成',
            data: _map(overview['finishItem']),
            color: Theme.of(context).colorScheme.primary,
          ),
        ];

    final students = _list(overview['studentGrades']);
    final unSubmit = _list(overview['unSubmitStudents']);
    final unRevising = _list(overview['unRevisingStudents']);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _StatCard(label: '总分', value: _num(overview['examTotalScore'])),
            _StatCard(
              label: '均分',
              value: _num(overview['averageScoreOfCourse']),
            ),
            _StatCard(
              label: '最高分',
              value: _num(overview['highestScoreOfCourse']),
            ),
            _StatCard(
              label: '最低分',
              value: _num(overview['lowestScoreOfCourse']),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in progressItems)
              _ProgressCard(
                label: item.label,
                count: _int(item.data?['count']),
                rate: _rate(item.data?['rate']),
                color: item.color,
              ),
          ],
        ),
        if (unSubmit.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '未提交学生（${unSubmit.length}）',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _names(unSubmit),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
        if (unRevising.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '未修订学生（${unRevising.length}）',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _names(unRevising),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text('学生成绩', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('学号')),
                DataColumn(label: Text('姓名')),
                DataColumn(label: Text('班级')),
                DataColumn(label: Text('得分')),
                DataColumn(label: Text('得分率')),
                DataColumn(label: Text('课程排名')),
              ],
              rows: [
                for (final student in students)
                  DataRow(
                    // 点成绩行 → 该学生的整份答卷（二级页面，答案直接铺开）
                    onSelectChanged: (_) => _openStudentPaper(student),
                    cells: [
                      DataCell(
                        Text((student['studentNumber'] ?? '').toString()),
                      ),
                      DataCell(Text((student['studentName'] ?? '').toString())),
                      DataCell(Text((student['className'] ?? '').toString())),
                      DataCell(Text(_num(student['score']))),
                      DataCell(
                        Text(
                          '${_rate(student['scoreRate']).toStringAsFixed(2)}%',
                        ),
                      ),
                      DataCell(
                        Text((student['rankingOfCourse'] ?? '').toString()),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  // ---------- 分析 ----------
  Widget _buildAnalysis() {
    final analysis = _analysis;
    if (analysis == null) {
      return const EmptyView(icon: Icons.insights_outlined, text: '暂无分析数据');
    }
    final groups = _list(analysis['testGroupAnalysis']);
    final studentMap = _studentMap();
    final review = _review;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      children: [
        if (review != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: Text('已识别本人错题 ${review.questionIds.length} 题'),
              subtitle: Text(
                review.numbers.isEmpty ? '—' : '题号：${review.numbers.join('、')}',
              ),
            ),
          ),
        const SizedBox(height: 8),
        for (final group in groups)
          _AnalysisGroup(group: group, studentMap: studentMap),
      ],
    );
  }

  Map<String, String> _studentMap() {
    final map = <String, String>{};
    for (final student in _list(_overview?['studentGrades'])) {
      map[(student['studentId'] ?? '').toString()] =
          (student['studentName'] ?? student['studentId'] ?? '').toString();
    }
    return map;
  }
}

class _AnalysisGroup extends StatelessWidget {
  const _AnalysisGroup({required this.group, required this.studentMap});

  final Map<String, dynamic> group;
  final Map<String, String> studentMap;

  @override
  Widget build(BuildContext context) {
    final questions = _list(group['testQuestionAnalysis']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${(group['number'] ?? '').toString()}、${(group['title'] ?? '').toString()}'
              '（共 ${(group['score'] ?? '').toString()} 分）',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final question in questions)
              _AnalysisQuestion(
                question: question,
                studentMap: studentMap,
                depth: 0,
              ),
          ],
        ),
      ),
    );
  }
}

class _AnalysisQuestion extends StatelessWidget {
  const _AnalysisQuestion({
    required this.question,
    required this.studentMap,
    required this.depth,
  });

  final Map<String, dynamic> question;
  final Map<String, String> studentMap;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errorStudents = _list(question['errorStudents']);
    final names = errorStudents
        .map((s) => studentMap[_studentKey(s)] ?? _studentKey(s))
        .join('、');
    return Padding(
      padding: EdgeInsets.only(left: depth * 14.0, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 13,
                child: Text(
                  (question['number'] ?? '').toString(),
                  style: theme.textTheme.labelSmall,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${(question['name'] ?? '').toString()}（${(question['score'] ?? '').toString()} 分）',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              Text(
                '错误 ${(question['errorCount'] as num?)?.toInt() ?? 0} 人',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ),
          if (names.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('错误学生：$names', style: theme.textTheme.bodySmall),
          ],
          for (final child in _list(question['childrenAnalysis']))
            _AnalysisQuestion(
              question: child,
              studentMap: studentMap,
              depth: depth + 1,
            ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 110,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              Text(value, style: Theme.of(context).textTheme.titleLarge),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.label,
    required this.count,
    required this.rate,
    required this.color,
  });

  final String label;
  final int count;
  final double rate;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 110,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              Text('$count', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(
                '${rate.toStringAsFixed(0)}%',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _studentKey(dynamic student) {
  if (student is Map) {
    return (student['studentUserId'] ??
            student['studentId'] ??
            student['id'] ??
            '')
        .toString();
  }
  return student.toString();
}

Map<String, dynamic>? _map(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;
List<Map<String, dynamic>> _list(dynamic value) {
  if (value is! List) return const <Map<String, dynamic>>[];
  return value
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
}

int _int(dynamic value) => (value as num?)?.toInt() ?? 0;

double _rate(dynamic value) {
  final rate = (value as num?)?.toDouble() ?? 0;
  return rate <= 1 ? rate * 100 : rate;
}

String _num(dynamic value) {
  if (value == null) return '-';
  if (value is num) {
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString();
  }
  return value.toString();
}

/// 一到九十九的中文序号（大题标题用）。
String _chineseNo(int value) {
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

String _names(List<Map<String, dynamic>> students) {
  final values = students
      .map((e) => (e['studentName'] ?? e['name'] ?? '').toString())
      .where((e) => e.isNotEmpty)
      .toList();
  return values.isEmpty ? '—' : values.join('、');
}
