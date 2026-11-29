import 'package:flutter_test/flutter_test.dart';

import 'package:zhongyu_toolbox/core/mcp/mcp_builtin_tools.dart';
import 'package:zhongyu_toolbox/core/mcp/mcp_registry.dart';

void main() {
  test('内置 MCP 工具注册完整且 schema 合法', () {
    final registry = McpToolRegistry();
    registerBuiltinMcpTools(registry);

    final tools = registry.tools;
    expect(tools.length, greaterThanOrEqualTo(70));
    expect(registry.builtinsRegistered, isTrue);

    final names = <String>{};
    for (final tool in tools) {
      expect(
        RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(tool.name),
        isTrue,
        reason: '非法工具名 ${tool.name}',
      );
      expect(names.add(tool.name), isTrue, reason: '重复工具名 ${tool.name}');
      expect(tool.title, isNotEmpty, reason: '${tool.name} 缺少标题');
      expect(tool.description, isNotEmpty, reason: '${tool.name} 缺少说明');
      expect(tool.inputSchema['type'], 'object');
      final properties =
          (tool.inputSchema['properties'] as Map?)?.keys.toSet() ??
          const <String>{};
      final required = (tool.inputSchema['required'] as List?) ?? const [];
      for (final key in required) {
        expect(
          properties.contains(key),
          isTrue,
          reason: '${tool.name} 的 required 参数 $key 未在 properties 中声明',
        );
      }
    }
  });

  test('覆盖主要功能域的关键工具都存在', () {
    final registry = McpToolRegistry();
    registerBuiltinMcpTools(registry);

    for (final name in [
      'tb_app_status',
      'tb_accounts_list',
      'tb_notes_list',
      'tb_notes_tree',
      'tb_notes_export_pdf',
      'tb_gallery_list',
      'tb_exam_tasks',
      'tb_exam_detail',
      'tb_mistake_books',
      'tb_mistake_v2_search',
      'tb_column_tree',
      'tb_column_page_detail',
      'tb_lesson_courses',
      'tb_lesson_quiz_start',
      'tb_quora_sessions',
      'tb_quora_send_text',
      'tb_app_download_check',
      'tb_net_read_url',
      'tb_questionnaire_url',
      'tb_plugins_list',
      'tb_api_request',
      'tb_webview_list',
      'tb_webview_read',
      'tb_webview_eval',
      'tb_webview_open',
    ]) {
      expect(registry.find(name), isNotNull, reason: '缺少工具 $name');
    }
  });

  test('分类覆盖账号到网页的完整链路', () {
    final registry = McpToolRegistry();
    registerBuiltinMcpTools(registry);
    final categories = registry.grouped.keys.toSet();
    for (final category in [
      '系统',
      '账号',
      '云笔记',
      '图库',
      '测评',
      '错题本',
      '专栏',
      '优客畅学',
      '随身答',
      '应用',
      '插件',
      '网页',
      '消息',
      '开发者',
    ]) {
      expect(categories, contains(category), reason: '缺少分类 $category');
    }
  });
}
