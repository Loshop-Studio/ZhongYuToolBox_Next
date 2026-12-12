import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';
import 'core/lifecycle/app_exit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 托盘「退出」由原生侧先问这里一次，收尾完再硬退出（见 AppExitCoordinator）。
  AppExitCoordinator.instance.bind();
  if (const bool.fromEnvironment('WIN7_BUILD')) {
    try {
      MediaKit.ensureInitialized();
    } catch (error) {
      debugPrint('多媒体组件初始化失败: $error');
    }
  } else {
    MediaKit.ensureInitialized();
  }
  // Show the branded splash immediately; heavier initialization (WebView2,
  // note fonts, session, plugins) continues inside ZhongYuApp while it is
  // visible.
  runApp(const ProviderScope(child: ZhongYuApp()));
}
