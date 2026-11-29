import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/mcp/mcp_service.dart';
import '../../core/mcp/mcp_settings.dart';
import '../../core/network/api_exception.dart';
import '../../core/responsive/breakpoints.dart';
import '../../core/plugins/plugin_manager.dart';
import '../../core/plugins/plugin_models.dart';
import '../../core/storage/session_manager.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../shared/widgets/plugin_actions.dart';
import '../../shared/widgets/common.dart';
import '../assessment/exam_pending_store.dart';
import '../qa/qa_unread_store.dart';
import 'message_badge_button.dart';
import 'message_unread_store.dart';

/// 主页：账号、未完成测评、功能入口
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final SessionManager _session = SessionManager.instance;
  bool _loadingStats = true;
  bool _mcpBusy = false;
  String _accountKey = '';

  @override
  void initState() {
    super.initState();
    _accountKey = _session.accountKey;
    _session.addListener(_onSessionChanged);
    _loadStats();
    // 主页加载时拉一次 GetCatalogs，汇总随身答未读角标。
    unawaited(QaUnreadStore.instance.refresh());
    unawaited(MessageUnreadStore.instance.refresh());
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    final accountKey = _session.accountKey;
    if (accountKey != _accountKey) {
      _accountKey = accountKey;
      // 切换账号后旧角标属于上一个用户，先清空再按新账号拉取。
      ExamPendingStore.instance.clear();
      MessageUnreadStore.instance.clear();
      QaUnreadStore.instance.clear();
      if (_session.isLoggedIn) {
        unawaited(_loadStats());
        unawaited(QaUnreadStore.instance.refresh());
        unawaited(MessageUnreadStore.instance.refresh());
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      _loadStats(),
      QaUnreadStore.instance.refresh(),
      MessageUnreadStore.instance.refresh(),
    ]);
  }

  Future<void> _loadStats() async {
    setState(() => _loadingStats = true);
    // 「未完成」= 待处理作业（taskListType=1）的总数，不能靠 examState 推断；
    // 与底部「测评」tab 角标共用同一个 store。
    await ExamPendingStore.instance.refresh();
    if (!mounted) return;
    setState(() => _loadingStats = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('主页'),
        actions: [
          const MessageBadgeButton(),
          IconButton(
            tooltip: '设置',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: context.isDesktopLayout ? 980 : 760,
          ),
          child: RefreshIndicator(
            onRefresh: _refreshAll,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
              children: [
                Card(
                  child: ListTile(
                    leading: UserAvatar(
                      name: _session.displayName,
                      photo: _session.session.photo,
                      apiBaseUrl: _session.session.apiBaseUrl,
                    ),
                    title: Text(_session.displayName),
                    subtitle: Text(
                      [
                        if (_session.schoolLabel.isNotEmpty)
                          _session.schoolLabel,
                        if (_session.session.userName.isNotEmpty)
                          _session.session.userName,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: '切换用户',
                      icon: const Icon(Icons.swap_horiz),
                      onPressed: () => context.push('/login'),
                    ),
                    onTap: () => showNativeAndPluginActions(
                      context,
                      posId: PluginPositions.homepageUserCard,
                      pageContext: {
                        'route': '/home',
                        'username': _session.session.userName,
                        'displayName': _session.displayName,
                        'userId': _session.session.userId,
                      },
                      nativeLabel: '安装个人信息插件',
                      nativeIcon: Icons.person_outline,
                      onNative: () async {
                        final install = await confirmDialog(
                          context,
                          title: '个人信息插件未安装',
                          content:
                              '请先安装个人信息插件后再查看或编辑个人信息。'
                              '可在插件管理中从索引源安装，或导入 .zytbplugin 文件。',
                          confirmText: '前往插件管理',
                        );
                        if (install && context.mounted) {
                          context.push('/plugins');
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _buildExamCard(),
                const SizedBox(height: 8),
                _buildMcpCard(),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '功能',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 8),
                ListenableBuilder(
                  listenable: PluginManager.instance,
                  builder: (context, _) => _EntryGrid(
                    entries: [
                      _Entry(
                        '云笔记',
                        Icons.description_outlined,
                        () => context.go('/resources'),
                      ),
                      _Entry(
                        '图库',
                        Icons.photo_library_outlined,
                        () => context.go('/resources?tab=gallery'),
                      ),
                      _Entry(
                        '随身答',
                        Icons.forum_outlined,
                        () => context.go('/qa'),
                      ),
                      _Entry(
                        '优客畅学',
                        Icons.menu_book_outlined,
                        () => context.go('/study'),
                      ),
                      _Entry(
                        '错题本',
                        Icons.fact_check_outlined,
                        () => context.push('/mistake'),
                      ),
                      _Entry(
                        '选课',
                        Icons.school_outlined,
                        () => context.push('/course'),
                      ),
                      _Entry(
                        '网阅联考',
                        Icons.edit_note,
                        () => context.push('/net-read'),
                      ),
                      _Entry(
                        '问卷调查',
                        Icons.ballot_outlined,
                        () => context.push('/questionnaire'),
                      ),
                      _Entry(
                        '中育应用下载',
                        Icons.download_outlined,
                        () => context.push('/downloads'),
                      ),
                      _Entry(
                        '领创',
                        Icons.cast_for_education_outlined,
                        () => context.push('/linspirer'),
                      ),
                      if (Platform.isWindows)
                        _Entry(
                          '笔记截图助手',
                          Icons.screenshot_monitor_outlined,
                          () => context.push('/screenshot-assistant'),
                        ),
                      _Entry(
                        '开发工具',
                        Icons.build_outlined,
                        () => context.push('/dev'),
                      ),
                      _Entry(
                        '关于与支持',
                        Icons.info_outline,
                        () => context.push('/about'),
                      ),
                      _Entry(
                        '设置',
                        Icons.settings_outlined,
                        () => context.push('/settings'),
                      ),
                      _Entry(
                        'MCP 服务',
                        Icons.hub_outlined,
                        () => context.push('/mcp'),
                      ),
                      for (final action in PluginManager.instance.actionsFor(
                        PluginPositions.homepageMenu,
                      ))
                        _Entry(
                          action.action.label,
                          pluginIcon(action.action.icon),
                          () => openPluginAction(context, action, {
                            'route': '/home',
                            'posId': PluginPositions.homepageMenu,
                          }),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleMcp(bool value) async {
    if (_mcpBusy) return;
    setState(() => _mcpBusy = true);
    try {
      await McpService.instance.setEnabled(value);
    } catch (error) {
      if (mounted) {
        showToast(context, 'MCP 服务操作失败：${errorText(error)}');
      }
    } finally {
      if (mounted) setState(() => _mcpBusy = false);
    }
  }

  Widget _buildMcpCard() {
    final service = McpService.instance;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final running = service.running;
        final enabled = McpSettings.instance.enabled;
        final scheme = Theme.of(context).colorScheme;
        final endpoint = running
            ? service.endpoint
            : 'http://127.0.0.1:${McpSettings.instance.port}/mcp';
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push('/mcp'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: running
                          ? scheme.primaryContainer
                          : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      running ? Icons.hub : Icons.hub_outlined,
                      color: running ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'MCP 服务',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: running
                                    ? scheme.primaryContainer
                                    : scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                running ? '运行中' : '已停止',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: running
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          running
                              ? '$endpoint · ${service.registry.length} 个工具'
                              : '未开启 · 让 AI 直接使用工具箱与网页内容',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (service.lastError != null)
                          Text(
                            service.lastError!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.error),
                          ),
                      ],
                    ),
                  ),
                  if (_mcpBusy)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14),
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    Switch(value: enabled, onChanged: _toggleMcp),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildExamCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '未完成测评',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (_loadingStats)
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ListenableBuilder(
                  listenable: ExamPendingStore.instance,
                  builder: (context, _) => Text(
                    _loadingStats ? '—' : '${ExamPendingStore.instance.count}',
                    style: Theme.of(context).textTheme.displaySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Entry {
  _Entry(this.label, this.icon, this.onTap);

  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

class _EntryGrid extends StatelessWidget {
  const _EntryGrid({required this.entries});

  final List<_Entry> entries;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760
            ? 5
            : (constraints.maxWidth >= 480 ? 4 : 3);
        const spacing = 8.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final entry in entries)
              SizedBox(
                width: width,
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: entry.onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 8,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            entry.icon,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            entry.label,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
