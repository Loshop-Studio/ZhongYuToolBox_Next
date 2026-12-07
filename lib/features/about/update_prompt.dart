import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../data/api/tb_api.dart';
import '../../shared/widgets/tb_progress.dart';
import 'update_service.dart';

/// 更新弹窗与下载流程的公共入口（普通更新 + 强制更新都走这里）。
class UpdatePrompt {
  UpdatePrompt._();

  /// 本平台能否就地更新（否则跳官网）
  static bool get canSelfUpdate => Platform.isWindows || Platform.isAndroid;

  /// 普通更新弹窗：下载更新 / 暂不
  static Future<void> show(BuildContext context, TbUpdateResult result) async {
    if (!result.latest.hasUpdate) return;
    final theme = Theme.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('发现新版本'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '当前 ${AppConfig.appVersion} → 最新 ${result.latest.version}',
                style: theme.textTheme.bodyMedium,
              ),
              if (result.latest.changelog.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(result.latest.changelog, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('later'),
            child: const Text('暂不'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('update'),
            child: const Text('下载更新'),
          ),
        ],
      ),
    );
    if (choice == 'update' && context.mounted) {
      await apply(context, result);
    }
  }

  /// 下载并应用更新；不能自更新的平台跳官网
  static Future<void> apply(BuildContext context, TbUpdateResult result) async {
    if (!canSelfUpdate) {
      await openDownloadPage();
      return;
    }
    // Windows 更新优先级：
    //   update_exe  Inno 增量安装包（几 MB，静默安装，最稳）
    //   update      旧的增量 zip（走 update.ps1 解压，留给老服务端）
    //   installer   全量安装包（兜底）
    TbUpdateAsset? asset;
    var runInstaller = false;
    if (Platform.isWindows) {
      final updateExe = result.assets['update_exe'];
      final updateZip = result.assets['update'];
      final installer = result.assets['installer'];
      if (updateExe != null && updateExe.url.isNotEmpty) {
        asset = updateExe;
        runInstaller = true;
      } else if (updateZip != null && updateZip.url.isNotEmpty) {
        asset = updateZip;
      } else {
        // 没有增量包时：安装版走 setup.exe（自带提权/注册表/重启），
        // 便携版继续用全量 zip 原地覆盖——避免把便携版另装一份到系统目录。
        // 判断依据是安装目录里有没有 Inno 的 unins000.exe，
        // 这样用户自定义安装路径（D:\Apps\…）也能正确识别，不依赖 Program Files 字面量。
        final installDir = Directory(
          File(Platform.resolvedExecutable).parent.path,
        );
        final isInnoInstall = File(
          '${installDir.path}${Platform.pathSeparator}unins000.exe',
        ).existsSync();
        if (isInnoInstall && installer != null && installer.url.isNotEmpty) {
          asset = installer;
          runInstaller = true;
        } else {
          asset = result.assets['portable'] ?? installer;
          runInstaller = asset != null && asset.url.endsWith('.exe');
        }
      }
    } else {
      asset = result.preferredAsset;
    }
    if (asset == null || asset.url.isEmpty) {
      await openDownloadPage();
      return;
    }

    final progress = ValueNotifier<double>(0);
    BuildContext? dialogContext;
    var dialogClosed = false;

    // 关键：用对话框自己的 context 关闭它。
    // 用外面的 context 调 Navigator.pop 在嵌套 Navigator / 启动弹窗场景下会 pop 错路由，
    // 对话框永远不消失 → 表现就是「100% 之后卡死」。
    void closeDialog() {
      if (dialogClosed) return;
      dialogClosed = true;
      final ctx = dialogContext;
      if (ctx != null && ctx.mounted) Navigator.of(ctx).pop();
    }

    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          dialogContext = ctx;
          return PopScope(
            canPop: false,
            child: AlertDialog(
              content: ValueListenableBuilder<double>(
                valueListenable: progress,
                builder: (_, value, _) => TbProgressView(
                  label: '正在下载更新',
                  value: value > 0 ? value : null,
                  size: 76,
                ),
              ),
            ),
          );
        },
      ),
    );

    String? downloadedPath;
    try {
      downloadedPath = await UpdateService.download(
        asset,
        onProgress: (received, total) {
          if (total > 0) progress.value = received / total;
        },
      );
      closeDialog();

      if (Platform.isWindows) {
        // 先记一笔「正在从 x 升到 y」，下次启动就能判断到底成没成
        await UpdateService.markPendingUpdate(
          from: AppConfig.effectiveVersion,
          to: result.latest.version,
        );
        // 安装包本身是静默的（不弹任何向导/按钮），所以「正在更新中」这块由 App 画
        if (context.mounted) _showUpdatingOverlay(context);
        await Future<void>.delayed(const Duration(milliseconds: 700));
        if (runInstaller) {
          await UpdateService.applyWindowsInstaller(downloadedPath);
        } else {
          await UpdateService.applyWindowsUpdate(
            downloadedPath,
            version: result.latest.version,
          );
        }
        await Future<void>.delayed(const Duration(seconds: 2));
        // 用原生通道退出：它会先等 Dart 侧收尾，再由原生 TerminateProcess 硬退出，
        // 不会卡在窗口析构里（那样更新器会一直等不到进程结束 → 看起来就是卡死）。
        await UpdateService.requestWindowsExit();
      } else {
        await UpdateService.installAndroidApk(downloadedPath);
      }
    } catch (error) {
      closeDialog();
      if (!context.mounted) return;
      final message = '$error';
      // 已下好包、只是没拿到「安装未知应用」权限：给一个「重试安装」直接再拉一次安装器
      final path = downloadedPath;
      final canRetry =
          Platform.isAndroid && path != null && message.contains('安装未知应用');
      await _showError(
        context,
        message,
        onRetry: canRetry ? () => UpdateService.installAndroidApk(path) : null,
      );
    }
  }

  static Future<void> _showError(
    BuildContext context,
    String message, {
    Future<void> Function()? onRetry,
  }) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('更新失败'),
        content: SelectableText(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
          if (onRetry != null)
            FilledButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                try {
                  await onRetry();
                } catch (error) {
                  if (context.mounted) await _showError(context, '$error');
                }
              },
              child: const Text('重试安装'),
            ),
          TextButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await openDownloadPage();
            },
            child: const Text('前往官网下载'),
          ),
        ],
      ),
    );
  }

  static Future<void> openDownloadPage() async {
    final uri = Uri.tryParse(AppConfig.downloadPage);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  /// Windows 更新时铺一层「正在更新中」，代替安装包自己的向导界面
  static void _showUpdatingOverlay(BuildContext context) {
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        useRootNavigator: true,
        builder: (_) => const _UpdatingDialog(),
      ),
    );
  }
}

/// 更新过程中全屏展示的画面：大图标 + 「中育Toolbox / 正在更新中…」
class _UpdatingDialog extends StatelessWidget {
  const _UpdatingDialog();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: Dialog(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/icon/icon.png', width: 112, height: 112),
              const SizedBox(height: 22),
              Text(
                '中育Toolbox',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '正在更新中…',
                style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Text(
                '请稍候，更新完成后会自动启动',
                style: TextStyle(fontSize: 12, color: scheme.outline),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
