import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../data/api/tb_api.dart';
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
                Text(
                  result.latest.changelog,
                  style: theme.textTheme.bodySmall,
                ),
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
    final asset = result.preferredAsset;
    if (asset == null || asset.url.isEmpty) {
      await openDownloadPage();
      return;
    }

    final progress = ValueNotifier<double>(0);
    final dialogFuture = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('正在下载更新'),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, value, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: value > 0 ? value : null),
              const SizedBox(height: 12),
              Text('${(value * 100).toStringAsFixed(0)}%'),
            ],
          ),
        ),
      ),
    );

    try {
      final path = await UpdateService.download(
        asset,
        onProgress: (received, total) {
          if (total > 0) progress.value = received / total;
        },
      );
      if (context.mounted) Navigator.of(context).pop();
      await dialogFuture;

      if (Platform.isWindows) {
        await UpdateService.applyWindowsUpdate(path);
        exit(0);
      } else {
        await UpdateService.installAndroidApk(path);
      }
    } catch (error) {
      if (context.mounted) {
        Navigator.of(context).pop();
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('更新失败'),
            content: Text('$error'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('关闭'),
              ),
              FilledButton(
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
    }
  }

  static Future<void> openDownloadPage() async {
    final uri = Uri.tryParse(AppConfig.downloadPage);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
