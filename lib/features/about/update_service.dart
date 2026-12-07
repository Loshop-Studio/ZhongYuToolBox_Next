import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/config/app_config.dart';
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
    // 兜底：相对路径补成 tbtapi 的绝对地址（服务端 dev 通道曾经只返回 /v2/…）
    final url = asset.url.startsWith('http')
        ? asset.url
        : '${TbApi.base}${asset.url}';
    // 移动端用 path_provider 的缓存目录（一定在应用沙箱内，FileProvider 的
    // <cache-path> 也覆盖它）；桌面端继续用系统临时目录。
    final basePath = (Platform.isAndroid || Platform.isIOS)
        ? (await getTemporaryDirectory()).path
        : Directory.systemTemp.path;
    final dir = Directory('$basePath${Platform.pathSeparator}tb-update');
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
    await dio.download(url, target.path, onReceiveProgress: onProgress);
    if (asset.size > 0 && target.lengthSync() != asset.size) {
      throw TbApiException('download_incomplete', '下载不完整，请重试');
    }
    return target.path;
  }

  /// 上一次自更新是否失败（由启动时的 pending 标记判定）。
  /// 失败过就说明「增量替换 + 提权」这条路在这台机器上走不通，改用安装包。
  static bool lastAutoUpdateFailed = false;

  /// 安装目录是否可直接写（仅用于诊断展示，不再决定更新方式）
  static bool canWriteInstallDir() {
    if (!Platform.isWindows) return true;
    try {
      final dir = File(Platform.resolvedExecutable).parent;
      final probe = File('${dir.path}${Platform.pathSeparator}.tb_write_probe');
      probe.writeAsStringSync('x');
      probe.deleteSync();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Windows：运行自解压更新器（更新包嵌在 exe 末尾，不需要 -zip）
  static Future<void> applyEmbeddedUpdater(
    String exePath,
    String version,
  ) async {
    if (!File(exePath).existsSync()) {
      throw TbApiException('update_missing', '更新程序找不到：$exePath');
    }
    final installDir = File(Platform.resolvedExecutable).parent.path;
    await Process.start(
      exePath,
      <String>[
        '-pid',
        '$pid',
        '-dir',
        installDir,
        '-exe',
        'zhongyu_toolbox.exe',
        if (version.isNotEmpty) ...<String>['-version', version],
      ],
      mode: ProcessStartMode.detached,
    );
    debugPrint('[update] 使用自解压更新器 $exePath');
  }
  /// Windows：记录「正在从 from 升到 to」，下次启动用来判断更新到底有没有生效。
  static Future<void> markPendingUpdate({
    required String from,
    required String to,
  }) async {
    try {
      final file = _pendingFile();
      final dir = file.parent;
      if (!dir.existsSync()) dir.createSync(recursive: true);
      await file.writeAsString(
        jsonEncode({'from': from, 'to': to, 'at': DateTime.now().toIso8601String()}),
        flush: true,
      );
    } catch (_) {
      /* 标记失败不影响更新 */
    }
  }

  /// 读取并清除上次更新的标记；返回 true 表示「上次更新没生效」
  /// （当前版本仍是 from，而不是 to）。
  static Future<bool> consumeFailedUpdateMarker() async {
    try {
      final file = _pendingFile();
      if (!file.existsSync()) return false;
      final raw = await file.readAsString();
      file.deleteSync();
      final data = jsonDecode(raw);
      if (data is! Map) return false;
      final from = (data['from'] ?? '').toString();
      final to = (data['to'] ?? '').toString();
      final current = AppConfig.effectiveVersion;
      if (from.isEmpty || to.isEmpty || current == to) return false;
      return current == from;
    } catch (_) {
      return false;
    }
  }

  /// 读更新器日志最后几行（更新失败时展示给用户 / 方便排查）
  static List<String> readUpdaterLogTail({int maxLines = 6}) {
    try {
      final file = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}tb-update'
        '${Platform.pathSeparator}update.log',
      );
      if (!file.existsSync()) return const <String>[];
      final lines = file.readAsLinesSync();
      if (lines.isEmpty) return const <String>[];
      return lines.length <= maxLines
          ? lines
          : lines.sublist(lines.length - maxLines);
    } catch (_) {
      return const <String>[];
    }
  }

  static File _pendingFile() => File(
    '${Directory.systemTemp.path}${Platform.pathSeparator}tb-update'
    '${Platform.pathSeparator}pending.json',
  );

  /// Windows：启动更新器（当前进程随后需要退出）
  /// [version] 用于更新「应用和功能」里的卸载条目版本号（增量更新不会跑安装器）。
  static Future<void> applyWindowsUpdate(
    String zipPath, {
    String version = '',
  }) async {
    if (!Platform.isWindows) return;

    if (!File(zipPath).existsSync()) {
      throw TbApiException('update_missing', '更新包找不到：$zipPath');
    }

    final exePath = Platform.resolvedExecutable;
    final installDir = File(exePath).parent.path;

    // 首选自带的 Go 更新器：它自己画「正在更新中」窗口、自己提权、自己同步注册表
    final updater = File(
      '$installDir${Platform.pathSeparator}zhongyu_updater.exe',
    );
    if (updater.existsSync()) {
      await Process.start(
        updater.path,
        <String>[
          '-pid',
          '$pid',
          '-zip',
          zipPath,
          '-dir',
          installDir,
          '-exe',
          'zhongyu_toolbox.exe',
          if (version.isNotEmpty) ...<String>['-version', version],
        ],
        mode: ProcessStartMode.detached,
      );
      debugPrint('[update] 使用 zhongyu_updater.exe 更新');
      return;
    }

    // 老安装包里没有 Go 更新器时，回落到 PowerShell 脚本（仅为兼容）
    await _applyWithPowerShell(zipPath, installDir, version);
  }

  static Future<void> _applyWithPowerShell(
    String zipPath,
    String installDir,
    String version,
  ) async {
    final scriptDir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}tb-update',
    );
    if (!scriptDir.existsSync()) scriptDir.createSync(recursive: true);
    final scriptPath =
        '${scriptDir.path}${Platform.pathSeparator}update.ps1';

    String script;
    try {
      script = await rootBundle.loadString('assets/updater/update.ps1');
    } catch (error) {
      throw TbApiException(
        'no_updater',
        '当前安装包里没有更新器（assets/updater/update.ps1），请到官网下载完整版后手动更新',
      );
    }
    // 关键：Windows PowerShell 5.1 默认按 ANSI 解码 .ps1，脚本里的中文注释会被解坏，
    // 直接导致「Missing closing '}'」解析失败、更新器根本不执行。落盘时补 UTF-8 BOM。
    final text = script.replaceFirst('\uFEFF', '');
    final bytes = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(text)];
    await File(scriptPath).writeAsBytes(bytes, flush: true);

    final arguments = <String>[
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
      if (version.isNotEmpty) ...<String>['-Version', version],
    ];
    final process = await Process.start(
      'powershell.exe',
      arguments,
      mode: ProcessStartMode.detached,
    );
    debugPrint('[update] updater pid=${process.pid} zip=$zipPath dir=$installDir');
  }

  /// Windows：走原生 `exit` 通道硬退出（与托盘「退出」同一条路径，
  /// 避免这里用 dart 的 exit() 触发 ANGLE/D3D11 析构死循环）。
  /// 原生通道不可用时兜底直接退出。
  static Future<void> requestWindowsExit() async {
    try {
      await _appChannel
          .invokeMethod<void>('exit')
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      exit(0);
    }
  }

  /// Android：把 APK 交给系统安装器。
  /// 失败时抛 [TbApiException]，message 就是原生侧的具体原因（例如没开「安装未知应用」）。
  static Future<void> installAndroidApk(String apkPath) async {
    try {
      await _appChannel.invokeMethod<void>('installApk', {'path': apkPath});
    } on PlatformException catch (error) {
      throw TbApiException(error.code, error.message ?? '调起安装器失败');
    } on MissingPluginException {
      throw const TbApiException(
        'no_channel',
        '当前安装包不支持应用内安装，请前往官网下载最新版',
      );
    }
  }
}

extension _LastOrNull<T> on List<T> {
  T? get lastOrNull => isEmpty ? null : last;
}