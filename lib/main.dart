import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  // Show the branded splash immediately; heavier initialization (WebView2,
  // note fonts, session, plugins) continues inside ZhongYuApp while it is
  // visible.
  runApp(const ProviderScope(child: ZhongYuApp()));
}
