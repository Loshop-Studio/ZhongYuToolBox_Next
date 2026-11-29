import 'dart:collection';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/mcp/mcp_webview_registry.dart';
import '../../core/network/api_client.dart';
import '../../core/storage/session_manager.dart';
import '../../core/util/urls.dart';
import '../../core/web/app_webview_environment.dart';
import '../../core/web/image_preview_bridge.dart';
import '../../data/api/mistake_api.dart';
import '../../data/api/mistake_v2_api.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/image_preview.dart';
import '../study/teacher_share_micro_class_page.dart';

/// 错题详情正文。
///
/// 移动端由 [MistakeV2DetailPage] 套 Scaffold；桌面端错题集双栏把它嵌在右栏。
class MistakeV2DetailView extends StatefulWidget {
  const MistakeV2DetailView({
    super.key,
    required this.itemId,
    required this.custom,
    this.fallbackStem = '',
    this.detailLoader,
    this.noteScreenshotLoader,
  });

  final String itemId;
  final bool custom;
  final String fallbackStem;

  /// 可选：替换详情 / 笔记截图加载（测试或复用）。
  final Future<Map<String, dynamic>?> Function(String itemId, bool custom)?
  detailLoader;
  final Future<String?> Function(String noteUrl)? noteScreenshotLoader;

  @override
  State<MistakeV2DetailView> createState() => _MistakeV2DetailViewState();
}

class _MistakeV2DetailViewState extends State<MistakeV2DetailView> {
  bool _loading = true;
  String? _error;
  String? _questionError;
  Map<String, dynamic>? _detail;
  int _reloadKey = 0;

  @override
  void initState() {
    super.initState();
    _load();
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

    final stems =
        (detail?['extraStems'] is List
                ? detail!['extraStems'] as List
                : const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList();
    final pictures =
        (detail?['pictureNote'] is List
                ? detail!['pictureNote'] as List
                : const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList();
    final noteUrl = (detail?['note'] ?? '').toString();
    final qstPath = (detail?['qstPath'] ?? '').toString();
    final questionId = (detail?['questionId'] as num?)?.toInt() ?? 0;
    final hasQuestionPage =
        qstPath.isNotEmpty && (!widget.custom || questionId > 0);
    final micros = _microClasses(detail);

    final tabs = <Tab>[
      const Tab(text: '图片'),
      const Tab(text: '笔记'),
      if (micros.isNotEmpty) const Tab(text: '微课'),
    ];
    final views = <Widget>[
      _buildImageTab(
        stems: stems,
        qstPath: qstPath,
        hasQuestionPage: hasQuestionPage,
      ),
      _MistakeNoteTab(
        noteUrl: noteUrl,
        pictures: pictures,
        screenshotLoader: widget.noteScreenshotLoader,
      ),
      if (micros.isNotEmpty) _MistakeMicroTab(lessons: micros),
    ];

    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return DefaultTabController(
      length: views.length,
      child: Column(
        children: [
          TabBar(
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.label,
            labelColor: scheme.primary,
            unselectedLabelColor: scheme.onSurfaceVariant,
            labelStyle: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            unselectedLabelStyle: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w500,
            ),
            tabs: tabs,
          ),
          Expanded(child: TabBarView(children: views)),
        ],
      ),
    );
  }

  /// 微课：题目关联的 + 学生自己的，按 address 去重；没有就隐藏 tab。
  List<Map<String, dynamic>> _microClasses(Map<String, dynamic>? detail) {
    if (detail == null) return const <Map<String, dynamic>>[];
    final out = <Map<String, dynamic>>[];
    for (final key in ['microClassToQuestionList', 'microClassToStudentList']) {
      final list = detail[key];
      if (list is! List) continue;
      for (final entry in list.whereType<Map>()) {
        final map = Map<String, dynamic>.from(entry);
        if ((map['address'] ?? '').toString().isEmpty) continue;
        out.add(map);
      }
    }
    final seen = <String>{};
    return out
        .where((e) => seen.add((e['address'] ?? e['id'] ?? '').toString()))
        .toList();
  }

  Widget _buildImageTab({
    required List<String> stems,
    required String qstPath,
    required bool hasQuestionPage,
  }) {
    if (hasQuestionPage) {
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
      return _questionWebView(qstPath);
    }
    final images = <String>{
      if (widget.fallbackStem.isNotEmpty) widget.fallbackStem,
      ...stems,
    }.toList();
    if (images.isEmpty) {
      return const EmptyView(
        icon: Icons.image_not_supported_outlined,
        text: '暂无题目图片',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final url in images)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showImagePreview(context, url: url),
              child: CachedNetworkImage(
                imageUrl: imageDisplayUrl(absoluteOssUrl(url)),
                fit: BoxFit.contain,
              ),
            ),
          ),
      ],
    );
  }

  Widget _questionWebView(String qstPath) {
    final uri = Uri.parse(ApiClient.instance.resolveUrl(qstPath, null));
    final url = uri.replace(
      queryParameters: {...uri.queryParameters, 'showAnalysis': 'true'},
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
      padding: const EdgeInsets.all(16),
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

/// 「微课」tab：封面 + 名称，点击进入板式录制包播放页。
class _MistakeMicroTab extends StatelessWidget {
  const _MistakeMicroTab({required this.lessons});

  final List<Map<String, dynamic>> lessons;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: lessons.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final lesson = lessons[index];
        final name = (lesson['name'] ?? '').toString().trim();
        final address = (lesson['address'] ?? '').toString().trim();
        final snapshot = (lesson['snapshot'] ?? '').toString().trim();
        return Material(
          color: scheme.surfaceContainerLow,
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
                      width: 120,
                      height: 80,
                      child: snapshot.isEmpty
                          ? ColoredBox(
                              color: scheme.surfaceContainerHighest,
                              child: Icon(
                                Icons.play_circle_outline,
                                size: 28,
                                color: scheme.onSurfaceVariant,
                              ),
                            )
                          : CachedNetworkImage(
                              imageUrl: imageDisplayUrl(
                                absoluteOssUrl(snapshot),
                              ),
                              fit: BoxFit.cover,
                              placeholder: (_, _) => ColoredBox(
                                color: scheme.surfaceContainerHighest,
                              ),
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
                  Icon(Icons.play_circle_fill, size: 28, color: scheme.primary),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 把错题加入错题集（详情页 AppBar 与桌面预览共用）。
Future<void> addMistakeItemToCollection(
  BuildContext context,
  String itemId,
) async {
  final collections = await MistakeV2Api.getCollections();
  if (!context.mounted) return;
  if (collections.isEmpty) {
    showToast(context, '请先创建错题集');
    return;
  }
  final selected = await showDialog<int>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('加入错题集'),
      children: [
        for (final collection in collections)
          SimpleDialogOption(
            onPressed: () =>
                Navigator.pop(context, (collection['id'] as num?)?.toInt()),
            child: Text((collection['name'] ?? '未命名错题集').toString()),
          ),
      ],
    ),
  );
  if (selected == null || !context.mounted) return;
  try {
    await MistakeV2Api.addItemsToCollections(
      collectionIds: [selected],
      itemIds: [int.tryParse(itemId) ?? 0],
    );
    if (context.mounted) showToast(context, '已加入错题集');
  } catch (e) {
    if (context.mounted) showToast(context, e.toString());
  }
}
