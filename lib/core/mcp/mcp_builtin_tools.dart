import 'mcp_registry.dart';
import 'tools/account_tools.dart';
import 'tools/column_tools.dart';
import 'tools/exam_tools.dart';
import 'tools/gallery_tools.dart';
import 'tools/lesson_tools.dart';
import 'tools/misc_tools.dart';
import 'tools/mistake_tools.dart';
import 'tools/note_tools.dart';
import 'tools/quora_tools.dart';
import 'tools/system_tools.dart';
import 'tools/webview_tools.dart';

/// 一次性注册所有内置工具。
void registerBuiltinMcpTools(McpToolRegistry registry) {
  if (registry.builtinsRegistered) return;
  registerSystemTools(registry);
  registerAccountTools(registry);
  registerNoteTools(registry);
  registerGalleryTools(registry);
  registerExamTools(registry);
  registerMistakeTools(registry);
  registerColumnTools(registry);
  registerLessonTools(registry);
  registerQuoraTools(registry);
  registerMiscTools(registry);
  registerWebViewTools(registry);
  registry.markBuiltinsRegistered();
}
