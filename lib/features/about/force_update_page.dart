import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../data/api/tb_api.dart';
import 'update_prompt.dart';

/// 强制更新信息载体：服务器版本号、更新说明，以及（可选）可下载的资源。
class ForceUpdateInfo {
  const ForceUpdateInfo(this.version, this.message, {this.result});

  final String version;
  final String message;
  final TbUpdateResult? result;
}

/// 强制更新页：管理端标记「强制更新」时全屏拦截，不可返回或关闭。
/// 下载失败时必须留「重试」和「前往官网」两个出口，避免把用户锁死。
class ForceUpdatePage extends StatelessWidget {
  const ForceUpdatePage({required this.info, super.key});

  final ForceUpdateInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.system_update_alt, size: 56),
                    const SizedBox(height: 16),
                    const Text(
                      '发现新版本',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '当前版本 ${AppConfig.appVersion}，请更新到 '
                      '${info.version} 后继续使用',
                      textAlign: TextAlign.center,
                    ),
                    if (info.message.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 12),
                      const Text(
                        '更新说明',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        info.message,
                        style: theme.textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 24),
                    if (info.result != null) ...[
                      FilledButton.icon(
                        onPressed: () =>
                            UpdatePrompt.apply(context, info.result!),
                        icon: const Icon(Icons.download),
                        label: const Text('下载更新'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () =>
                            UpdatePrompt.apply(context, info.result!),
                        child: const Text('重试'),
                      ),
                    ],
                    TextButton(
                      onPressed: UpdatePrompt.openDownloadPage,
                      child: const Text('前往官网下载'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
