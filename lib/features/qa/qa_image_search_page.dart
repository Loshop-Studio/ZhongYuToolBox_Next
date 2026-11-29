import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../data/api/quora_api.dart';
import '../../data/models/quora.dart';
import '../../shared/widgets/common.dart';
import 'qa_detail_page.dart';
import 'qa_session_card.dart';
import 'qa_unread_store.dart';

/// 图片搜索问题的独立结果页。
class QaImageSearchPage extends StatefulWidget {
  const QaImageSearchPage({super.key, required this.sessions});

  final List<QuoraSession> sessions;

  @override
  State<QaImageSearchPage> createState() => _QaImageSearchPageState();
}

class _QaImageSearchPageState extends State<QaImageSearchPage> {
  late final Map<String, bool> _collected;

  @override
  void initState() {
    super.initState();
    _collected = {
      for (final session in widget.sessions) session.id: session.isCollect,
    };
  }

  Future<void> _toggleCollect(QuoraSession session) async {
    final next = !(_collected[session.id] ?? session.isCollect);
    setState(() => _collected[session.id] = next);
    try {
      await QuoraApi.setCollect(sessionId: session.id, isCollect: next);
      if (!mounted) return;
      showToast(context, next ? '已收藏' : '已取消收藏');
    } catch (e) {
      if (!mounted) return;
      setState(() => _collected[session.id] = !next);
      showToast(context, errorText(e));
    }
  }

  Future<void> _open(QuoraSession session) async {
    final collected = _collected[session.id] ?? session.isCollect;
    await context.push(
      '/qa/${session.id}'
      '?askUserPhoto=${Uri.encodeQueryComponent(session.askUserPhoto)}'
      '&isCollect=${collected ? 1 : 0}'
      '&showCollect=1',
      extra: QaDetailExtra(
        isCollect: collected,
        onCollectChanged: (value) {
          if (mounted) setState(() => _collected[session.id] = value);
        },
      ),
    );
    // 详情页会 ResetReadState，返回后同步底部问答角标。
    unawaited(QaUnreadStore.instance.refresh());
  }

  Widget _buildCard(QuoraSession session) {
    return QaSessionCard(
      session: session,
      onTap: () => _open(session),
      collected: _collected[session.id] ?? session.isCollect,
      onToggleCollect: () => _toggleCollect(session),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('图片搜索'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: widget.sessions.isEmpty
              ? const EmptyView(icon: Icons.image_search, text: '没有找到相关问题')
              : LayoutBuilder(
                  builder: (context, constraints) {
                    // 和问答列表一致：桌面多列，移动端单列。
                    final columns = constraints.maxWidth >= 880
                        ? 3
                        : (constraints.maxWidth >= 520 ? 2 : 1);
                    final rows = (widget.sessions.length / columns).ceil();
                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                      itemCount: rows,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, rowIndex) {
                        final start = rowIndex * columns;
                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < columns; i++) ...[
                                if (i > 0) const SizedBox(width: 8),
                                Expanded(
                                  child: start + i < widget.sessions.length
                                      ? _buildCard(widget.sessions[start + i])
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }
}
