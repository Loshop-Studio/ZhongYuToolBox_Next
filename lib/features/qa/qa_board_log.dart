import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/storage/local_store.dart';

/// 随身答画板资源的临时排查日志。
///
/// 同时写入 `debugPrint`（`flutter run` / DevTools 可见）和应用数据目录下的
/// `qa-board.log`（设置页「数据目录」可找到），方便在成品窗口里核对每次
/// 加载 / 发送的画板 ZIP 与快照地址。
class QaBoardLog {
  QaBoardLog._();

  static const String fileName = 'qa-board.log';
  static const int _maxBytes = 512 * 1024;

  static File? _cached;

  static Future<File?> _file() async {
    if (_cached != null) return _cached;
    try {
      final directory = await LocalStore.instance.dataDirectoryPath();
      final file = File(
        '$directory${Platform.pathSeparator}$fileName',
      );
      final parent = Directory(directory);
      if (!await parent.exists()) await parent.create(recursive: true);
      _cached = file;
      return file;
    } catch (error) {
      debugPrint('[QaBoardLog] 无法定位日志文件：$error');
      return null;
    }
  }

  static Future<void> line(String tag, String message) async {
    final stamp = DateTime.now().toIso8601String();
    final text = '$stamp [$tag] $message';
    debugPrint('[QaBoard] $text');
    try {
      final file = await _file();
      if (file == null) return;
      if (await file.exists() && await file.length() > _maxBytes) {
        await file.rename('${file.path}.1');
        _cached = null;
      }
      await file.writeAsString('$text\n', mode: FileMode.append, flush: true);
    } catch (error) {
      debugPrint('[QaBoardLog] 写入失败：$error');
    }
  }

  /// 判断内容是否是画板 ZIP 资源地址。
  static bool isBoardZip(String value) {
    final path = Uri.tryParse(value)?.path ?? value;
    return path.toLowerCase().endsWith('.zip');
  }

  /// 记录一次会话加载里所有消息的资源地址。
  static Future<void> loadedMessages(
    String sessionId,
    Iterable<({Object? id, String userName, String content, String? snapshot})> messages,
  ) async {
    var index = 0;
    for (final message in messages) {
      index++;
      final content = message.content.trim();
      if (content.isEmpty) continue;
      final zip = isBoardZip(content);
      await line(
        zip ? 'zip' : 'message',
        'session=$sessionId #$index id=${message.id} user=${message.userName} '
            '${zip ? 'zip=$content' : 'content=${_short(content)}'}'
            '${message.snapshot == null || message.snapshot!.isEmpty ? '' : ' snapshot=${message.snapshot}'}',
      );
    }
    await line('load', 'session=$sessionId messages=$index');
  }

  static String _short(String value) =>
      value.length <= 120 ? value : '${value.substring(0, 120)}…';
}
