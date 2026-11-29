import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../network/api_exception.dart';
import '../storage/app_file_store.dart';
import 'mcp_tool.dart';

/// 定义一个 MCP 工具：自动生成 inputSchema、统一异常文案。
McpTool mcpTool({
  required String name,
  required String title,
  required String description,
  required String category,
  Map<String, Object?> properties = const <String, Object?>{},
  List<String> required = const <String>[],
  bool readOnly = false,
  bool destructive = false,
  required FutureOr<Object?> Function(McpToolCall call) run,
}) {
  return McpTool(
    name: name,
    title: title,
    description: description,
    category: category,
    readOnly: readOnly,
    destructive: destructive,
    inputSchema: {
      'type': 'object',
      'properties': properties,
      if (required.isNotEmpty) 'required': required,
      'additionalProperties': false,
    },
    handler: (call) async {
      try {
        final result = await run(call);
        if (result is McpToolResult) return result;
        return McpToolResult(data: result);
      } on McpToolException {
        rethrow;
      } catch (error) {
        throw McpToolException(errorText(error));
      }
    },
  );
}

Map<String, Object?> strProp(
  String description, {
  List<String>? enumValues,
  String? defaultValue,
}) {
  return {
    'type': 'string',
    'description': description,
    if (enumValues != null) 'enum': enumValues,
    if (defaultValue != null) 'default': defaultValue,
  };
}

Map<String, Object?> intProp(
  String description, {
  int? minimum,
  int? maximum,
  int? defaultValue,
}) {
  return {
    'type': 'integer',
    'description': description,
    if (minimum != null) 'minimum': minimum,
    if (maximum != null) 'maximum': maximum,
    if (defaultValue != null) 'default': defaultValue,
  };
}

Map<String, Object?> boolProp(String description, {bool? defaultValue}) {
  return {
    'type': 'boolean',
    'description': description,
    if (defaultValue != null) 'default': defaultValue,
  };
}

Map<String, Object?> arrayProp(
  String description, {
  String itemType = 'string',
  String? itemDescription,
}) {
  return {
    'type': 'array',
    'description': description,
    'items': {
      'type': itemType,
      if (itemDescription != null) 'description': itemDescription,
    },
  };
}

Map<String, Object?> objectProp(String description) {
  return {
    'type': 'object',
    'description': description,
    'additionalProperties': true,
  };
}

/// 递归转成可 JSON 编码的值。
Object? toJsonSafe(Object? value) {
  if (value == null || value is String || value is num || value is bool) {
    return value;
  }
  if (value is DateTime) return value.toIso8601String();
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), toJsonSafe(item)));
  }
  if (value is Iterable) return value.map(toJsonSafe).toList();
  return value.toString();
}

Map<String, Object?> jsonMap(Object? value) {
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  return <String, Object?>{};
}

/// 分页封装：统一返回 items / total / skip / max。
Map<String, Object?> pageData({
  required Iterable<Object?> items,
  required int total,
  required int skip,
  required int max,
}) {
  return {
    'items': items.toList(),
    'total': total,
    'skip': skip,
    'max': max,
    'hasMore': skip + items.length < total,
  };
}

/// 从文件名/路径推断 MIME（上传图片、插件包时用）。
String mimeTypeOf(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.pdf')) return 'application/pdf';
  if (lower.endsWith('.zip')) return 'application/zip';
  if (lower.endsWith('.json')) return 'application/json';
  if (lower.endsWith('.txt') || lower.endsWith('.md')) return 'text/plain';
  return 'application/octet-stream';
}

/// 读取 `path` 或 `base64` 参数对应的字节。
Future<({Uint8List bytes, String name})> readBinaryArg(
  McpToolCall call, {
  String pathKey = 'path',
  String base64Key = 'base64',
  String nameKey = 'name',
  String fallbackName = 'upload.bin',
}) async {
  final name = call.optString(nameKey) ?? fallbackName;
  final path = call.optString(pathKey);
  if (path != null) {
    final file = File(path);
    if (!await file.exists()) {
      throw McpToolException('文件不存在：$path');
    }
    return (bytes: await file.readAsBytes(), name: name);
  }
  final encoded = call.optString(base64Key);
  if (encoded != null) {
    try {
      final cleaned = encoded.replaceFirst(RegExp(r'^data:[^;]+;base64,'), '');
      return (bytes: base64Decode(cleaned), name: name);
    } on FormatException {
      throw McpToolException('base64 参数不是有效的 Base64 数据');
    }
  }
  throw McpToolException('缺少文件内容：请传 `$pathKey`（本机路径）或 `$base64Key`');
}

/// 把导出的二进制保存到应用数据目录的 `exports/` 下。
Future<String> saveExportFile({
  required String fileName,
  required Uint8List bytes,
}) async {
  final root = await AppFileStore.instance.directory();
  final dir = Directory('${root.path}${Platform.pathSeparator}exports');
  await dir.create(recursive: true);
  final safe = fileName.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_');
  final file = File('${dir.path}${Platform.pathSeparator}$safe');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

String prettyJson(Object? value) =>
    const JsonEncoder.withIndent('  ').convert(toJsonSafe(value));
