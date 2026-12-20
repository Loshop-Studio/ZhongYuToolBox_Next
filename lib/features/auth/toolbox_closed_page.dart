import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';

/// 管理员在 TBT 后台关闭「启用 Toolbox」时展示的拦截页。
///
/// 不可进入主界面；只能看到提示或重试（重新拉取 /v2/Public/AppConfig）。
class ToolboxClosedPage extends StatelessWidget {
  const ToolboxClosedPage({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.block, size: 64, color: scheme.outline),
                const SizedBox(height: 20),
                Text(
                  '中育Toolbox目前无法使用',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '由管理员暂时关闭',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 28),
                TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重试'),
                ),
                const SizedBox(height: 4),
                Text(
                  AppConfig.brandName,
                  style: TextStyle(fontSize: 12, color: scheme.outline),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
