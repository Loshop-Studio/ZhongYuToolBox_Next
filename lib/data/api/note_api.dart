import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../core/crypto/zy_aes.dart';
import '../../core/storage/app_file_store.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/note.dart';
import '../models/note_resource_local_index.dart';

/// 云笔记接口（全 AES-ECB 加密，复刻 src/api/note.ts）
class NoteApi {
  NoteApi._();

  static String get _base => ApiClient.instance.defaultBaseUrl;

  static void _ensureOk(dynamic data) {
    if (data is Map) {
      final code = data['code'];
      final isOk =
          code == null ||
          (code is num ? code.toInt() == 0 : code.toString() == '0');
      if (!isOk) {
        throw ApiException((data['msg'] ?? '云笔记操作失败').toString());
      }
    }
  }

  static Map<String, dynamic> _decode(dynamic data) {
    _ensureOk(data);
    final cipher = data is Map ? data['data']?.toString() : null;
    return ZyAes.decryptJson(cipher);
  }

  static List<NoteItem> _toItems(dynamic list) {
    if (list is! List) return <NoteItem>[];
    return list
        .whereType<Map>()
        .map((e) => NoteItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// 某文件夹下的子节点
  static Future<List<NoteItem>> getByParentId(String parentId) async {
    final param = ZyAes.encrypt('parentid=$parentId&isNoteNode=true');
    final data = await ApiClient.instance.request(
      '$_base/CloudNotes/api/Notes/GetByParentId?$param',
    );
    final decoded = _decode(data);
    return _toItems(decoded['noteList']).where((e) => !e.isRecycleBin).toList();
  }

  /// 全量节点（含回收站）
  static Future<List<NoteItem>> getAllNodes({bool recycle = false}) async {
    final data = await ApiClient.instance.request(
      '$_base/CloudNotes/api/Notes/GetAll',
    );
    final decoded = _decode(data);
    return _toItems(
      decoded['noteList'],
    ).where((e) => e.isRecycleBin == recycle).toList();
  }

  /// 全部笔记（仅 type 1/12）
  static Future<List<NoteItem>> getAllNotes() async {
    final nodes = await getAllNodes();
    return nodes.where((e) => e.isNote).toList();
  }

  /// 回收站里的笔记
  static Future<List<NoteItem>> getRecycledNotes() async {
    final nodes = await getAllNodes(recycle: true);
    return nodes.where((e) => e.isNote).toList();
  }

  /// 关键词搜索
  static Future<List<NoteItem>> search(String fileName) async {
    final param = ZyAes.encrypt('fileName=$fileName');
    final data = await ApiClient.instance.request(
      '$_base/CloudNotes/api/Notes/Search?$param',
    );
    final decoded = _decode(data);
    return _toItems(
      decoded['noteList'],
    ).where((e) => !e.isRecycleBin && e.isNote).toList();
  }

  static Future<dynamic> _mutate(String endpoint, Object payload) async {
    final data = await ApiClient.instance.request(
      '$_base/CloudNotes/api/Notes/$endpoint',
      method: 'POST',
      data: ZyAes.encrypt(jsonEncode(payload)),
    );
    _ensureOk(data);
    if (data is Map && data['data'] != null) {
      final plain = ZyAes.decrypt(data['data'].toString());
      if (plain.isEmpty) return null;
      try {
        return jsonDecode(plain);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// 更新用的完整节点（复刻 buildRenamePayload）
  static Map<String, dynamic> buildUpdatePayload(
    NoteItem note, {
    String? fileName,
    String? parentId,
  }) {
    final payload = Map<String, dynamic>.from(note.raw);
    if (fileName != null) payload['fileName'] = fileName;
    if (parentId != null) payload['parentId'] = parentId;
    payload.remove('noteList');
    payload.remove('createTime');
    payload.remove('updateTime');
    for (final field in [
      'fileId',
      'fileUrl',
      'parentId',
      'type',
      'version',
      'shared',
      'isRecycleBin',
      'expirationTimeStamp',
    ]) {
      if (!payload.containsKey(field)) {
        throw ApiException('笔记数据不完整（缺少 $field），请刷新后重试');
      }
    }
    return payload;
  }

  static Future<void> rename(NoteItem note, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ApiException('笔记名称不能为空');
    final result = await _mutate(
      'Update',
      buildUpdatePayload(note, fileName: trimmed),
    );
    if (result is Map && result['version'] != null) {
      note.raw['version'] = result['version'];
    }
  }

  /// 移入回收站（官方回收站，可在官方客户端恢复）
  static Future<void> moveToRecycleBin(List<String> fileIds) async {
    final ids = fileIds.where((e) => e.isNotEmpty).toSet().toList();
    if (ids.isEmpty) throw ApiException('请先选择笔记');
    await _mutate('MoveToRecycleBin', ids);
  }

  /// 彻底删除（仅回收站内可用）
  static Future<void> deletePermanently(List<String> fileIds) async {
    final ids = fileIds.where((e) => e.isNotEmpty).toSet().toList();
    if (ids.isEmpty) throw ApiException('请先选择笔记');
    await _mutate('Delete', ids);
  }

  /// 批量移动到目标文件夹（逐个 Update 改 parentId）
  static Future<
    ({List<String> moved, List<String> skipped, List<String> failed})
  >
  moveToFolder(List<String> fileIds, String parentId) async {
    if (parentId.isEmpty) throw ApiException('请选择目标文件夹');
    final nodes = await getAllNodes(recycle: true);
    final all = await getAllNodes();
    final lookup = <String, NoteItem>{
      for (final node in [...all, ...nodes]) node.fileId: node,
    };

    final moved = <String>[];
    final skipped = <String>[];
    final failed = <String>[];

    for (final id in fileIds.toSet()) {
      final note = lookup[id];
      if (note == null || !note.isNote) {
        failed.add(id);
        continue;
      }
      if (note.parentId == parentId) {
        skipped.add(id);
        continue;
      }
      try {
        await _mutate('Update', buildUpdatePayload(note, parentId: parentId));
        moved.add(id);
      } catch (_) {
        failed.add(id);
      }
    }
    return (moved: moved, skipped: skipped, failed: failed);
  }

  /// 生成自定义 fileId（复刻 generateCustomFileId，须含 g-z 字符）
  static String generateFileId() {
    const chars = '0123456789abcdefghijklmnopqrstuvwxyz';
    final random = DateTime.now().microsecondsSinceEpoch;
    for (var attempt = 0; attempt < 50; attempt++) {
      final buffer = StringBuffer('h');
      var seed = random + attempt * 7919;
      for (var i = 0; i < 32; i++) {
        seed = seed * 1103515245 + 12345;
        buffer.write(chars[(seed.abs() >> 8) % chars.length]);
      }
      final value = buffer.toString();
      if (RegExp(r'[g-z]').hasMatch(value)) return value;
    }
    return 'h${random.toString().padLeft(32, '0').substring(0, 32)}';
  }

  static Future<void> _addOrUpdate(Map<String, dynamic> payload) async {
    final data = await ApiClient.instance.request(
      '$_base/CloudNotes/api/Notes/AddOrUpdate',
      method: 'POST',
      data: ZyAes.encrypt(jsonEncode(payload)),
    );
    _ensureOk(data);
  }

  /// 新建文件夹
  static Future<void> createFolder(String name, String parentId) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ApiException('文件夹名称不能为空');
    await _addOrUpdate({
      'fileId': generateFileId(),
      'fileName': trimmed,
      'parentId': parentId,
      'type': 0,
      'fileUrl': '',
    });
  }

  /// 新建笔记（空白笔记，fileUrl 留空由服务端初始化）
  static Future<void> createNote(String name, String parentId) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ApiException('笔记名称不能为空');
    await _addOrUpdate({
      'fileId': generateFileId(),
      'fileName': trimmed,
      'parentId': parentId,
      'type': 12,
      'fileUrl': '',
    });
  }

  /// 笔记页资源
  ///
  /// 本地缓存按“先能用、后精确”的两段式同步：
  /// 1. 先下载每页的 `screenshot.png` 与 `snapshot.bin`，下载完立即回调并返回，
  ///    预览页先用本地截图显示；
  /// 2. 其余资源（`page_mdb/data.mdb`、`lock.mdb`、`res/image/*`）在后台继续下载，
  ///    每完成一个文件回调一次，下载完后页面自动切换到矢量渲染。
  ///
  /// [onSynced] 可能被多次调用，调用方需要自行防抖。
  static Future<List<NoteResource>> getResources(
    String fileId, {
    void Function()? onSynced,
    bool syncLocal = true,
  }) async {
    final param = ZyAes.encrypt('fileId=$fileId');
    final data = await ApiClient.instance.request(
      '$_base/CloudNotes/api/Resources/GetByFileId?$param',
    );
    final decoded = _decode(data);
    debugPrint(
      '[NoteApi.getResources] fileId=$fileId 解密结果:\n'
      '${const JsonEncoder.withIndent('  ').convert(decoded)}',
    );
    final list = decoded['resourceList'];
    debugPrint(
      '[NoteApi.getResources] fileId=$fileId reslist:\n'
      '${const JsonEncoder.withIndent('  ').convert(list)}',
    );
    if (list is! List) return <NoteResource>[];
    final resources = list
        .whereType<Map>()
        .map((e) => NoteResource.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    if (syncLocal) {
      await _syncResources(resources, fileId: fileId, onSynced: onSynced);
    }
    return resources;
  }

  /// Serializes local cache writes so concurrent notes cannot interleave\r
  /// downloads or hash database writes.\r
  static Future<void> _syncTail = Future<void>.value();\r
\r
  static Future<T> _runLocked<T>(Future<T> Function() action) {\r
    final result = _syncTail.then((_) => action());\r
    _syncTail = result.then<void>((_) {}, onError: (Object _) {});\r
    return result;\r
  }\r
\r
  static Future<void> _syncResources(\r
    List<NoteResource> resources, {
    required String fileId,
    void Function()? onSynced,
  }) async {
    final root = await AppFileStore.instance.directory();
    final noteRoot = Directory('${root.path}${Platform.pathSeparator}note');
    final filesRoot = Directory(
      '${noteRoot.path}${Platform.pathSeparator}filesystem',
    );
    await filesRoot.create(recursive: true);

    final ordered = sortNoteResourcesForSync(resources);
    final preview = ordered.where((e) => noteResourceSyncPriority(e) <= 1);
    final rest = ordered.where((e) => noteResourceSyncPriority(e) > 1).toList();
    await _downloadBatch(preview, filesRoot, onSynced: onSynced);
    await _writeLocalResourceIndex(filesRoot, resources, fileId: fileId);
    onSynced?.call();
    if (rest.isEmpty) return;
    unawaited(() async {
      try {
        await _downloadBatch(rest, filesRoot, onSynced: onSynced);
        await _writeLocalResourceIndex(filesRoot, resources, fileId: fileId);
        onSynced?.call();
      } catch (error) {
        debugPrint('[NoteApi._syncResources] background sync failed: $error');
      }
    }());
  }

  /// 下载一批资源；[onSynced] 在每个文件下载完成后回调。
  static Future<void> _downloadBatch(
    Iterable<NoteResource> resources,
    Directory filesRoot, {
    void Function()? onSynced,
  }) async {
    final noteRoot = filesRoot.parent;
    final hashFile = File('${noteRoot.path}${Platform.pathSeparator}hashDb.db');
    final db = sqlite3.open(hashFile.path);
    db.execute('''
      CREATE TABLE IF NOT EXISTS resource_hashes (
        resource_id TEXT PRIMARY KEY,
        md5 TEXT NOT NULL
      )
    ''');
    try {
      for (final resource in resources) {
        if (resource.id.isEmpty || resource.ossImageUrl.isEmpty) continue;
        final relative = resource.id.replaceFirst(RegExp(r'^[/\\]+'), '');
        final target = File(
          '${filesRoot.path}${Platform.pathSeparator}${relative.replaceAll('/', Platform.pathSeparator)}',
        );
        final rows = db.select(
          'SELECT md5 FROM resource_hashes WHERE resource_id = ?',
          [resource.id],
        );
        if (rows.isNotEmpty &&
            rows.first['md5'] == resource.md5 &&
            await target.exists()) {
          continue;
        }
        try {
          await target.parent.create(recursive: true);
          await Dio().download(resource.ossImageUrl, target.path);
          db.execute(
            '''INSERT INTO resource_hashes(resource_id, md5) VALUES (?, ?)
               ON CONFLICT(resource_id) DO UPDATE SET md5 = excluded.md5''',
            [resource.id, resource.md5],
          );
          onSynced?.call();
        } catch (error) {
          debugPrint(
            '[NoteApi._downloadBatch] download failed: ${resource.ossImageUrl} $error',
          );
        }
      }
    } finally {
      db.close();
    }
  }

  static Future<void> _writeLocalResourceIndex(
    Directory filesRoot,
    List<NoteResource> resources, {
    required String fileId,
  }) async {
    final index = NoteResourceLocalIndex.fromResources(
      resources,
      fileId: fileId,
    );
    if (index == null) return;
    final noteDirectory = Directory(
      '${filesRoot.path}${Platform.pathSeparator}${index.noteRelativePath.replaceAll('/', Platform.pathSeparator)}',
    );

    await noteDirectory.create(recursive: true);
    final indexFile = File(
      '${noteDirectory.path}${Platform.pathSeparator}.cloud_note_resource_index.json',
    );
    await indexFile.writeAsString(jsonEncode(index.toJson()));
  }
}

/// Sync order of one cached resource file.
///
/// Pages become displayable as soon as `screenshot.png` and `snapshot.bin`
/// exist, so those download first. The page database follows, and image
/// resources (which the vector renderer needs for embedded pictures) last.
int noteResourceSyncPriority(NoteResource resource) {
  final name = resource.id.replaceAll('\\', '/').toLowerCase();
  if (name.endsWith('/screenshot.png')) return 0;
  if (name.endsWith('/snapshot.bin')) return 1;
  if (name.endsWith('/page_mdb/data.mdb')) return 2;
  if (name.endsWith('/page_mdb/lock.mdb')) return 3;
  if (name.contains('/res/image/')) return 4;
  return 5;
}

/// Stable ordering used by the local resource sync.
List<NoteResource> sortNoteResourcesForSync(Iterable<NoteResource> resources) {
  final decorated = [
    for (final (index, resource) in resources.indexed)
      (
        index: index,
        resource: resource,
        priority: noteResourceSyncPriority(resource),
      ),
  ];
  decorated.sort((a, b) {
    final byPriority = a.priority.compareTo(b.priority);
    if (byPriority != 0) return byPriority;
    final byPage = a.resource.pageIndex.compareTo(b.resource.pageIndex);
    if (byPage != 0) return byPage;
    return a.index.compareTo(b.index);
  });
  return [for (final item in decorated) item.resource];
}
