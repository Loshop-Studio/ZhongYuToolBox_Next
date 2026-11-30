import 'dart:async';

import 'package:flutter/services.dart';

/// 退出前的收尾登记处。
///
/// 托盘菜单里的「退出中育Toolbox」（以及系统关机）不会走窗口销毁那套优雅析构：
/// 原生侧先发一条 `exitRequested` 给 Dart，给各页面/服务一次把在写内容落盘的
/// 机会；收尾结束或超时后由原生侧硬退出进程。原因见
/// `windows/runner/flutter_window.cpp` 里的 RequestExit。
class AppExitCoordinator {
  AppExitCoordinator._();

  static final AppExitCoordinator instance = AppExitCoordinator._();

  /// 必须与 windows/runner/flutter_window.cpp 里的通道名保持一致。
  static const String channelName = 'zhongyu_toolbox/app';

  /// 单个收尾动作的最长等待时间；原生侧 2 秒后无论如何都会硬退出。
  static const Duration perFlusherTimeout = Duration(milliseconds: 900);

  static const MethodChannel _channel = MethodChannel(channelName);

  final List<Future<void> Function()> _flushers = <Future<void> Function()>[];

  bool _bound = false;

  /// 注册退出前的收尾动作（等正在进行的保存/上传写完之类）。
  void register(Future<void> Function() flusher) {
    if (!_flushers.contains(flusher)) {
      _flushers.add(flusher);
    }
  }

  void unregister(Future<void> Function() flusher) {
    _flushers.remove(flusher);
  }

  /// 在 runApp 之前调用一次，接住原生侧的退出请求。非 Windows 平台无副作用。
  void bind() {
    if (_bound) {
      return;
    }
    _bound = true;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'exitRequested') {
        await flushAll();
      }
      return null;
    });
  }

  /// 并发执行所有收尾动作，整体耗时不超过 [perFlusherTimeout]。
  Future<void> flushAll() async {
    if (_flushers.isEmpty) {
      return;
    }
    final pending = <Future<void>>[
      for (final flush in List<Future<void> Function()>.of(_flushers))
        _runSafely(flush),
    ];
    await Future.wait(pending);
  }

  Future<void> _runSafely(Future<void> Function() flush) async {
    try {
      await flush().timeout(perFlusherTimeout);
    } catch (_) {
      // 退出路径上不弹错、不重试，失败就交给原生侧直接结束进程。
    }
  }
}
