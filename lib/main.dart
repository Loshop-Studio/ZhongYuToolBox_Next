import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';
import 'core/web/app_webview_environment.dart';
import 'features/resources/cloud_note_text_font.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await AppWebViewEnvironment.initialize();
  // Pick up an externally supplied device typeface (CLOUD_NOTE_TEXT_FONT_PATH)\r
  // before the first frame; otherwise the bundled HarmonyOS Sans SC is used.\r
  await CloudNoteTextFonts.ensureLoaded();
  runApp(const ProviderScope(child: ZhongYuApp()));
}
