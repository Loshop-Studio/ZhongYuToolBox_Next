import 'dart:async';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:zy_board_renderer/board_renderer.dart';

import '../../core/network/api_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/storage/image_cache_manager.dart';
import '../../core/storage/session_manager.dart';
import '../../core/util/formatters.dart';
import '../../core/util/feature_access.dart';
import '../../core/util/urls.dart';
import '../../data/api/quora_api.dart';
import '../../data/models/quora.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/fab_menu.dart';
import '../../shared/widgets/image_preview.dart';
import '../../shared/widgets/plugin_actions.dart';
import '../../shared/widgets/user_avatar.dart';
import 'board/board_studio_flag.dart';
import 'board/music/music_compose_page.dart';
import 'board/video/video_compose_page.dart';
import 'board_editor_page.dart';
import 'quora_board_upload.dart';

/// 从图片搜索/收藏列表进入详情时携带的收藏状态与回调。
class QaDetailExtra {
  const QaDetailExtra({required this.isCollect, this.onCollectChanged});

  final bool isCollect;
  final ValueChanged<bool>? onCollectChanged;
}

/// 问答详情：左侧消息列表 + 右侧内容 + 右下角回复按钮
class QaDetailPage extends StatefulWidget {
  const QaDetailPage({
    super.key,
    required this.sessionId,
    this.askUserPhoto = '',
    this.initialCollected = false,
    this.showCollect = false,
    this.onCollectChanged,
  });

  final String sessionId;

  /// 会话里提问者的头像：GetMessages 不带头像时用作兜底
  final String askUserPhoto;
  final bool initialCollected;

  /// 只有收藏相关入口（收藏 tab / 图片搜索结果）才显示右上角收藏按钮。
  final bool showCollect;
  final ValueChanged<bool>? onCollectChanged;

  @override
  State<QaDetailPage> createState() => _QaDetailPageState();
}

class _QaDetailPageState extends State<QaDetailPage> {
  final ScrollController _replyListController = ScrollController();

  bool _loading = true;
  String? _error;
  List<QuoraMessage> _messages = <QuoraMessage>[];
  int _selectedIndex = 0;
  late bool _collected;
  QuoraSessionInfo? _sessionInfo;
  bool _markingUnderstood = false;

  @override
  void initState() {
    super.initState();
    _collected = widget.initialCollected;
    _load();
  }

  @override
  void dispose() {
    _replyListController.dispose();
    super.dispose();
  }

  /// 桌面端鼠标滚轮只能产生 dy，横向列表只吃 dx，这里映射并正式注册到 resolver
  void _onReplyListPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (!_replyListController.hasClients) return;
    final delta = event.scrollDelta.dy != 0
        ? event.scrollDelta.dy
        : event.scrollDelta.dx;
    if (delta == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final position = _replyListController.position;
      final target = (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      _replyListController.jumpTo(target);
    });
  }

  Future<void> _toggleCollect() async {
    final next = !_collected;
    setState(() => _collected = next);
    try {
      await QuoraApi.setCollect(sessionId: widget.sessionId, isCollect: next);
      widget.onCollectChanged?.call(next);
      if (mounted) showToast(context, next ? '已收藏' : '已取消收藏');
    } catch (e) {
      if (!mounted) return;
      setState(() => _collected = !next);
      showToast(context, errorText(e));
    }
  }

  /// 回复：画板 → 上传 ZIP/预览图 → AddMessage → 刷新会话。
  Future<void> _startReply() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    final result = await Navigator.of(context, rootNavigator: true)
        .push<String>(
          MaterialPageRoute<String>(
            builder: (_) => BoardEditorPage(
              sessionId: widget.sessionId,
              submit: BoardSubmitRequest(label: '发送', onSubmit: _submitReply),
            ),
          ),
        );
    if (result == null || !mounted) return;
    await _load();
    if (mounted) showToast(context, '回复已发送');
  }

  /// 音乐画板：音频 + 歌词 → 原生画板 → AddMessage。
  Future<void> _startMusicBoard() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => MusicComposePage(
          sessionId: widget.sessionId,
          submit: BoardSubmitRequest(label: '发送', onSubmit: _submitReply),
        ),
      ),
    );
    if (result == true && mounted) {
      await _load();
    }
  }

  /// 视频画板：本地视频 → 按 10 分钟分段 → 逐段上传并发送。
  Future<void> _startVideoBoard() async {
    if (!FeatureAccess.canSeeOwnerOnlyFeatures) return;
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => VideoComposePage(
          sessionId: widget.sessionId,
          send: (content, snapshot) async {
            await QuoraApi.addMessage(
              content: content,
              sessionId: widget.sessionId,
              snapshot: snapshot,
            );
          },
        ),
      ),
    );
    if (result == true && mounted) {
      await _load();
    }
  }

  Future<String> _submitReply(Uint8List zip, Uint8List png) async {
    final files = await QuoraBoardUpload.upload(zip, png);
    await QuoraApi.addMessage(
      content: files.zipUrl,
      sessionId: widget.sessionId,
      snapshot: files.pngUrl,
    );
    return 'sent';
  }

  bool get _isOwnSession {
    final info = _sessionInfo;
    final userId = SessionManager.instance.session.userId;
    return info != null && userId.isNotEmpty && info.askUserId == userId;
  }

  /// 只能删除自己发的回复（接口是 `RemoveSessionMessageAsync`，教师端也用它
  /// 清理学生回复，学生 token 只应有权限删自己的）。
  bool _canDelete(QuoraMessage message) {
    final userId = SessionManager.instance.session.userId;
    return userId.isNotEmpty &&
        message.userId.isNotEmpty &&
        message.userId == userId;
  }

  /// 删除一条回复：确认后本地立即移除，再按服务端结果提示。
  Future<void> _deleteMessage(QuoraMessage message) async {
    final ok = await confirmDialog(
      context,
      title: '删除回复',
      content: '删除后不可恢复，确定删除这条回复吗？',
      confirmText: '删除',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await QuoraApi.removeSessionMessage(message.id);
      if (!mounted) return;
      setState(() {
        _messages = [
          for (final item in _messages)
            if (item.id != message.id) item,
        ];
        if (_messages.isEmpty) {
          _selectedIndex = 0;
        } else {
          _selectedIndex = _selectedIndex.clamp(0, _messages.length - 1);
        }
      });
      showToast(context, '回复已删除');
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  bool get _canMarkUnderstood =>
      _isOwnSession && _sessionInfo?.understood != true;

  Future<void> _loadSessionInfo() async {
    try {
      final info = await QuoraApi.getSessionById(widget.sessionId);
      if (mounted) setState(() => _sessionInfo = info);
    } catch (_) {
      // 会话详情只用于「懂了」按钮，失败不影响消息展示。
    }
  }

  Future<void> _markUnderstood() async {
    if (_markingUnderstood) return;
    setState(() => _markingUnderstood = true);
    try {
      await QuoraApi.setSessionState(sessionId: widget.sessionId, state: 2);
      if (!mounted) return;
      setState(() {
        _sessionInfo = _sessionInfo?.copyWith(state: 2);
        _markingUnderstood = false;
      });
      showToast(context, '已标记为了懂');
    } catch (e) {
      if (!mounted) return;
      setState(() => _markingUnderstood = false);
      showToast(context, errorText(e));
    }
  }

  /// 删除整个提问（本次会话 + 全部回复），接口 `Quora/MultiRemoveSessionAsync`。
  Future<void> _removeSession() async {
    final ok = await confirmDialog(
      context,
      title: '删除提问',
      content: '删除后不可恢复，确定删除这个提问及全部回复吗？',
      confirmText: '删除',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await QuoraApi.multiRemoveSessions(<String>[widget.sessionId]);
      if (!mounted) return;
      showToast(context, '提问已删除');
      // 返回列表页后会自动重载，被删的会话不会再出现。
      Navigator.of(context).maybePop(true);
    } catch (e) {
      if (mounted) showToast(context, errorText(e));
    }
  }

  Future<void> _load() async {
    unawaited(_loadSessionInfo());
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final messages = await QuoraApi.getMessages(widget.sessionId);
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _selectedIndex = messages.isEmpty ? 0 : messages.length - 1;
        _loading = false;
      });
      QuoraApi.resetReadState(widget.sessionId).catchError((_) {});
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
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('问题详情'),
        actions: [
          if (widget.showCollect)
            IconButton(
              tooltip: _collected ? '取消收藏' : '收藏',
              icon: Icon(_collected ? Icons.star : Icons.star_border),
              onPressed: _toggleCollect,
            ),
          if (_canMarkUnderstood)
            TextButton(
              onPressed: _markingUnderstood ? null : _markUnderstood,
              child: _markingUnderstood
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('懂了'),
            )
          else if (_isOwnSession && _sessionInfo?.understood == true)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  const Text('已懂了'),
                ],
              ),
            ),
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
          if (_isOwnSession)
            PopupMenuButton<String>(
              tooltip: '更多',
              onSelected: (value) {
                if (value == 'remove-session') _removeSession();
              },
              itemBuilder: (_) => const [
                PopupMenuItem<String>(
                  value: 'remove-session',
                  child: Text('删除提问'),
                ),
              ],
            ),
          PluginActionButton(
            posId: PluginPositions.askDetail,
            pageContext: {
              'posId': PluginPositions.askDetail,
              'sessionId': widget.sessionId,
              'askUserPhoto': widget.askUserPhoto,
              'selectedIndex': _selectedIndex,
              'messageCount': _messages.length,
              'messages': [
                for (final message in _messages)
                  {
                    'id': message.id,
                    'userId': message.userId,
                    'userName': message.userName,
                    'userPhoto': message.userPhoto,
                    'sendTime': message.sendTime,
                    'snapshot': message.snapshot,
                    'content': message.content,
                    'isPrimary': message.isPrimary,
                    'canDelete': _canDelete(message),
                  },
              ],
              if (_messages.isNotEmpty) ...{
                'messageId': _messages[_selectedIndex].id,
                'messageUserName': _messages[_selectedIndex].userName,
                'messageContent': _messages[_selectedIndex].content,
                'messageSendTime': _messages[_selectedIndex].sendTime,
              },
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildBody(),
          if (FeatureAccess.canSeeOwnerOnlyFeatures)
            Positioned.fill(
              child: FabMenu(
                tooltip: '回复',
                heroTag: 'qa-detail-reply-${widget.sessionId}',
                items: [
                  FabMenuItem(
                    label: '回复',
                    icon: Icons.reply,
                    onSelected: _startReply,
                  ),
                  if (boardStudioEntryEnabled) ...[
                    FabMenuItem(
                      label: '导入音乐',
                      icon: Icons.music_note,
                      onSelected: _startMusicBoard,
                    ),
                    FabMenuItem(
                      label: '导入视频',
                      icon: Icons.movie_outlined,
                      onSelected: _startVideoBoard,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(text: '正在加载对话…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    if (_messages.isEmpty) {
      return const EmptyView(icon: Icons.chat_bubble_outline, text: '还没有消息');
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 700;
        if (!wide) {
          return Column(
            children: [
              SizedBox(height: 56, child: _buildHorizontalList()),
              const Divider(height: 1),
              Expanded(child: _buildContent()),
            ],
          );
        }
        return Row(
          children: [
            SizedBox(width: 220, child: _buildVerticalList()),
            const VerticalDivider(width: 1),
            Expanded(child: _buildContent()),
          ],
        );
      },
    );
  }

  /// 桌面/平板：左侧竖排消息条
  Widget _buildVerticalList() {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _messages.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final message = _messages[index];
        return ListTile(
          dense: true,
          selected: index == _selectedIndex,
          selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
          leading: CircleAvatar(
            radius: 12,
            child: Text(
              '${index + 1}',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
          title: Text(
            message.userName.isEmpty ? '未知用户' : message.userName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          subtitle: Text(
            formatDateTime(message.sendTime, pattern: 'MM-dd HH:mm'),
            style: Theme.of(context).textTheme.labelSmall,
          ),
          onTap: () => setState(() => _selectedIndex = index),
          onLongPress: _canDelete(message)
              ? () => _deleteMessage(message)
              : null,
        );
      },
    );
  }

  /// 窄屏：顶部横排消息条（紧凑、竖线分隔、可横向滚动）
  ///
  /// 桌面端要额外处理两件事：允许鼠标拖拽，以及把滚轮 dy 映射到横向 dx。
  Widget _buildHorizontalList() {
    final theme = Theme.of(context);
    return ScrollConfiguration(
      behavior: const _ReplyListScrollBehavior(),
      child: Listener(
        onPointerSignal: _onReplyListPointerSignal,
        child: Scrollbar(
          controller: _replyListController,
          thumbVisibility: true,
          thickness: 4,
          radius: const Radius.circular(2),
          scrollbarOrientation: ScrollbarOrientation.bottom,
          child: ListView.separated(
            controller: _replyListController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: _messages.length,
            separatorBuilder: (_, __) =>
                const VerticalDivider(width: 1, indent: 10, endIndent: 10),
            itemBuilder: (context, index) {
              final message = _messages[index];
              final selected = index == _selectedIndex;
              return InkWell(
                onTap: () => setState(() => _selectedIndex = index),
                onLongPress: _canDelete(message)
                    ? () => _deleteMessage(message)
                    : null,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 72,
                    maxWidth: 108,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message.userName.isEmpty ? '未知' : message.userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: selected ? theme.colorScheme.primary : null,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          formatDateTime(
                            message.sendTime,
                            pattern: 'MM-dd HH:mm',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall,
                        ),
                        const SizedBox(height: 4),
                        Container(
                          height: 2,
                          width: 20,
                          color: selected
                              ? theme.colorScheme.primary
                              : Colors.transparent,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    final message = _messages[_selectedIndex.clamp(0, _messages.length - 1)];
    final theme = Theme.of(context);
    final isBoard = _isBoardContent(message);
    if (isBoard) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: _buildMessageHeader(message, theme),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: BoardZipViewer(
                  key: ValueKey('board-${message.id}'),
                  url: imageDisplayUrl(absoluteOssUrl(message.content)),
                  loadBytes: (url) =>
                      ApiClient.instance.getBytes(url, skipAuth: true),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        _buildMessageHeader(message, theme),
        const SizedBox(height: 16),
        if (message.snapshot.isNotEmpty) ...[
          GestureDetector(
            onTap: () => _previewImage(context, message.snapshot),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: CachedNetworkImage(
                imageUrl: imageDisplayUrl(absoluteOssUrl(message.snapshot)),
                cacheManager: ZyImageCacheManager.instance,
                width: double.infinity,
                fit: BoxFit.fitWidth,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (message.content.isNotEmpty)
          SelectableText(
            message.content,
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.7),
          )
        else
          Text('', style: theme.textTheme.bodyMedium),
      ],
    );
  }

  Widget _buildMessageHeader(QuoraMessage message, ThemeData theme) => Row(
    children: [
      UserAvatar(
        name: message.userName,
        photo: message.userPhoto.isNotEmpty
            ? message.userPhoto
            : widget.askUserPhoto,
        radius: 16,
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message.userName.isEmpty ? '未知用户' : message.userName,
              style: theme.textTheme.titleSmall,
            ),
            Text(
              formatDateTime(message.sendTime),
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
      ),
      if (message.isPrimary) const Chip(label: Text('公开')),
      if (_canDelete(message))
        IconButton(
          tooltip: '删除这条回复',
          iconSize: 20,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _deleteMessage(message),
        ),
    ],
  );

  bool _isBoardContent(QuoraMessage message) {
    final uri = Uri.tryParse(message.content.trim());
    return uri != null &&
        uri.hasScheme &&
        uri.path.toLowerCase().endsWith('.zip');
  }

  void _previewImage(BuildContext context, String snapshot) {
    showImagePreview(context, url: snapshot);
  }
}

/// 桌面端允许鼠标拖拽滚动（Flutter 默认只允许触摸）
class _ReplyListScrollBehavior extends MaterialScrollBehavior {
  const _ReplyListScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
  };
}
