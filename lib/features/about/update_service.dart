import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../../data/api/tb_api.dart';

/// 下载并应用更新。
///
/// - Windows：下载增量包/全量包 → 释放 update.ps1 → 等主进程退出后覆盖安装目录再重启；
/// - Android：下载 APK → 交给原生侧拉起安装器；
/// - 其它平台：返回 false，由调用方跳官网。
class UpdateService {
  UpdateService._();

  static const MethodChannel _appChannel = MethodChannel('zhongyu_toolbox/app');

  /// 下载资源到临时目录，返回本地路径
  static Future<String> download(
    TbUpdateAsset asset, {
    void Function(int received, int total)? onProgress,
  }) async {
    final name = Uri.tryParse(asset.url)?.pathSegments.lastOrNull ?? 'update.bin';
    final dir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}tb-update',
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final target = File('${dir.path}${Platform.pathSeparator}$name');
    if (target.existsSync()) target.deleteSync();

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(minutes: 30),
        validateStatus: (status) => status != null && status < 400,
      ),
    );
    await dio.download(asset.url, target.path, onReceiveProgress: onProgress);
    if (asset.size > 0 && target.lengthSync() != asset.size) {
      throw TbApiException('download_incomplete', '下载不完整，请重试');
    }
    return target.path;
  }

  /// Windows：启动更新器（当前进程随后需要退出）
  static Future<void> applyWindowsUpdate(String zipPath) async {
    if (!Platform.isWindows) return;
    final exePath = Platform.resolvedExecutable;
    final installDir = File(exePath).parent.path;
    final scriptPath = '${Directory.systemTemp.path}\\tb-update\\update.ps1';
    final script = await rootBundle.loadString('assets/updater/update.ps1');
    await File(scriptPath).writeAsString(script, flush: true);

    await Process.start(
      'powershell.exe',
      <String>[
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        scriptPath,
        '-ProcessId',
        '$pid',
        '-Zip',
        zipPath,
        '-Dir',
        installDir,
        '-Exe',
        'zhongyu_toolbox.exe',
      ],
      mode: ProcessStartMode.detached,
    );
  }

  /// Android：把 APK 交给系统安装器
  static Future<bool> installAndroidApk(String apkPath) async {
    final ok = await _appChannel.invokeMethod<bool>('installApk', {
      'path': apkPath,
    });
    return ok ?? false;
  }
}

extension _LastOrNull<T> on List<T> {
  T? get lastOrNull => isEmpty ? null : last;
}
