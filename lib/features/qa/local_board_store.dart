import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/storage/app_file_store.dart';

/// One answer board ZIP saved on this device.
class SavedBoard {
  const SavedBoard({
    required this.path,
    required this.sessionId,
    required this.savedAt,
    required this.bytes,
  });

  final String path;
  final String sessionId;
  final DateTime savedAt;
  final int bytes;

  String get name => path.split(RegExp(r'[\\/]')).last;

  String get displayName {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${savedAt.year}-${two(savedAt.month)}-${two(savedAt.day)} '
        '${two(savedAt.hour)}:${two(savedAt.minute)}:${two(savedAt.second)}';
  }
}

/// 随身答画板草稿的本地仓库：应用数据目录下的 `boards/qa/`。
///
/// 目前只保存成原生 `quora_v2` ZIP，不涉及上传；后续接 OSS 时可以直接复用
/// 这些字节和文件名。
class LocalBoardStore {
  LocalBoardStore._();

  static final LocalBoardStore instance = LocalBoardStore._();

  static const String _folder = 'boards/qa';

  /// Tests point this at a temporary directory instead of the plugin-backed
  /// application support directory.
  @visibleForTesting
  static Directory? debugRoot;

  Future<Directory> _root() async {
    final base = debugRoot ?? await AppFileStore.instance.directory();
    final dir = Directory(
      '${base.path}${Platform.pathSeparator}'
      '${_folder.replaceAll('/', Platform.pathSeparator)}',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<SavedBoard> save(Uint8List bytes, {required String sessionId}) async {
    final dir = await _root();
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}'
        '${now.millisecond.toString().padLeft(3, '0')}';
    final safeSession = sessionId.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');
    final file = File(
      '${dir.path}${Platform.pathSeparator}qa_${safeSession}_$stamp.zip',
    );
    await file.writeAsBytes(bytes, flush: true);
    return SavedBoard(
      path: file.path,
      sessionId: sessionId,
      savedAt: now,
      bytes: bytes.length,
    );
  }

  Future<List<SavedBoard>> list({String? sessionId}) async {
    final dir = await _root();
    final result = <SavedBoard>[];
    await for (final entry in dir.list()) {
      if (entry is! File || !entry.path.toLowerCase().endsWith('.zip')) {
        continue;
      }
      final name = entry.uri.pathSegments.last;
      final parts = name.split('_');
      final owner = parts.length > 2
          ? parts.sublist(1, parts.length - 1).join('_')
          : '';
      if (sessionId != null && owner != _safe(sessionId)) continue;
      final stat = await entry.stat();
      result.add(
        SavedBoard(
          path: entry.path,
          sessionId: owner,
          savedAt: stat.modified,
          bytes: stat.size,
        ),
      );
    }
    result.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return result;
  }

  Future<Uint8List> read(SavedBoard board) => File(board.path).readAsBytes();

  Future<void> delete(SavedBoard board) async {
    final file = File(board.path);
    if (await file.exists()) await file.delete();
  }

  static String _safe(String value) =>
      value.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');
}
