import 'dart:async';

import '../../core/crypto/zy_aes.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/note.dart';
import '../models/teacher_share.dart';

/// 云笔记「教师 / 同学分享」接口。
///
/// 官方客户端（com.friday.cloudsnote）的接口定义在反编译结果的 `n2.b`：
///
/// ```text
/// GET CloudNotes/api/SuperShare/SharedToMe                  ?keyword
/// GET CloudNotes/api/SuperShare/RetrieveTeachers
/// GET CloudNotes/api/SuperShare/GetSharedToMeByTeacher       ?teacherId
/// GET CloudNotes/api/SuperShare/GetByParentId                ?parentId&ownerId&isNoteNode
/// GET CloudNotes/api/SuperShare/GetResourceByFileId          ?fileId&ownerId
/// GET CloudNotes/api/SuperShare/GetShareFileById             ?id&ownerId
/// ```
///
/// 两个和 Notes/Resources 接口不一样的地方（已用真实账号实测）：
/// - **整条查询串要 AES 加密后再拼到 `?` 后面**（不是 `k=v` 明文，
///   明文会 500）；不传参数时不带 `?`；
/// - 打开别人的文件必须带 `ownerId`，`GetResourceByFileId` 缺了它返回
///   `code: 1001`。
///
/// 响应体统一是 `{code, msg, data}`，`data` 为当日密钥加密的 JSON。
class TeacherShareApi {
  TeacherShareApi._();

  /// 官方 App 会在请求头带上这两个值，分享接口依赖它们做来源校验。
  static const Map<String, String> _appHeaders = {
    'AppName': 'com.friday.cloudsnote',
    'AppVersion': '11306',
  };

  static String get _base => ApiClient.instance.defaultBaseUrl;

  static void _ensureOk(dynamic envelope) {
    if (envelope is! Map) return;
    final code = envelope['code'];
    final isOk =
        code == null ||
        (code is num ? code.toInt() == 0 : code.toString() == '0');
    if (!isOk) {
      throw ApiException((envelope['msg'] ?? '教师分享操作失败').toString());
    }
  }

  static Map<String, dynamic> _decode(dynamic envelope) {
    _ensureOk(envelope);
    final cipher = envelope is Map ? envelope['data']?.toString() : null;
    if (cipher == null || cipher.isEmpty) return <String, dynamic>{};
    return ZyAes.decryptJson(cipher);
  }

  /// 请求某个 SuperShare 接口，[params] 非空时整体 AES 加密后作为查询串。
  static Future<Map<String, dynamic>> _get(
    String endpoint, [
    String params = '',
  ]) async {
    final query = params.isEmpty ? '' : '?${ZyAes.encrypt(params)}';
    final envelope = await ApiClient.instance.request(
      '$_base/CloudNotes/api/SuperShare/$endpoint$query',
      headers: _appHeaders,
    );
    return _decode(envelope);
  }

  static List<TeacherShareFile> _files(dynamic list) {
    if (list is! List) return const <TeacherShareFile>[];
    return list
        .whereType<Map>()
        .map((e) => TeacherShareFile.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => !e.isRecycleBin)
        .toList();
  }

  /// 所有分享给我的内容（可按文件名关键字过滤）。
  static Future<({int totalCount, List<TeacherShareFile> files})> sharedToMe([
    String keyword = '',
  ]) async {
    final trimmed = keyword.trim();
    final data = await _get(
      'SharedToMe',
      trimmed.isEmpty ? '' : 'keyword=$trimmed',
    );
    final files = _files(data['shareFileList']);
    return (
      totalCount: (data['totalCount'] as num?)?.toInt() ?? files.length,
      files: files,
    );
  }

  /// 分享过内容的老师列表（含头像与最近分享时间）。
  static Future<List<TeacherShareTeacher>> retrieveTeachers() async {
    final data = await _get('RetrieveTeachers');
    final list = data['teachers'];
    if (list is! List) return const <TeacherShareTeacher>[];
    return list
        .whereType<Map>()
        .map((e) => TeacherShareTeacher.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// 某位老师分享的全部内容（官方「按教师」页）。
  static Future<({int totalCount, List<TeacherShareFile> files})>
  sharedByTeacher(int teacherId) async {
    final data = await _get('GetSharedToMeByTeacher', 'teacherId=$teacherId');
    final files = _files(data['shareFileList']);
    return (
      totalCount: (data['totalCount'] as num?)?.toInt() ?? files.length,
      files: files,
    );
  }

  /// 分享内容里的文件夹子节点。
  ///
  /// 官方传 `isNoteNode=false`：这样文件夹里既可能返回云笔记，也可能返回
  /// 子文件夹，服务端不会只挑笔记节点。
  static Future<({int totalCount, List<TeacherShareFile> files})> children({
    required String parentId,
    required int ownerId,
    bool isNoteNode = false,
  }) async {
    final data = await _get(
      'GetByParentId',
      'parentId=$parentId&ownerId=$ownerId&isNoteNode=$isNoteNode',
    );
    final files = _files(data['shareFileList']);
    return (
      totalCount: (data['totalCount'] as num?)?.toInt() ?? files.length,
      files: files,
    );
  }

  /// 单个分享节点的详情（用于分享列表里只有摘要时补全字段）。
  static Future<TeacherShareFile?> shareFileById({
    required String fileId,
    required int ownerId,
  }) async {
    final data = await _get('GetShareFileById', 'id=$fileId&ownerId=$ownerId');
    if (data.isEmpty) return null;
    return TeacherShareFile.fromJson(data);
  }

  /// 云笔记（type 1/12）的分页资源清单，字段与 [NoteApi.getResources] 相同。
  static Future<List<NoteResource>> resourcesOf({
    required String fileId,
    required int ownerId,
  }) async {
    final data = await _get(
      'GetResourceByFileId',
      'fileId=$fileId&ownerId=$ownerId',
    );
    final list = data['resourceList'];
    if (list is! List) return const <NoteResource>[];
    return list
        .whereType<Map>()
        .map((e) => NoteResource.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// 部分接口的 `code` 是学校代号（例如 `sxz`），只要求业务字段存在。
  static bool hasPayload(Map<String, dynamic> data) => data.isNotEmpty;
}
