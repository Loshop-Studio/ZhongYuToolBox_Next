import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_tool.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../../data/api/note_api.dart';
import '../../../data/api/teacher_share_api.dart';
import '../../../data/models/note.dart';
import '../../../data/models/teacher_share.dart';
import '../../../features/resources/note_export_service.dart';
import '../../../features/resources/pdf_note_service.dart';

/// 云笔记 / 教师分享类工具。
void registerNoteTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_notes_list',
      title: '列出云笔记节点',
      description:
          '列出云笔记目录（文件夹 + 笔记）。不传 parentId 时默认根目录；'
          '传 all=true 返回全部节点，recycle=true 查看回收站。',
      category: '云笔记',
      readOnly: true,
      properties: {
        'parentId': strProp('父文件夹 id，默认 0（根目录）'),
        'all': boolProp('返回全部节点（忽略 parentId）'),
        'recycle': boolProp('只看回收站'),
        'notesOnly': boolProp('只返回笔记，不含文件夹'),
      },
      run: (call) async {
        final parentId = call.optString('parentId') ?? '0';
        final all = call.boolOr('all');
        final recycle = call.boolOr('recycle');
        final notesOnly = call.boolOr('notesOnly');
        final List<NoteItem> items;
        if (all || recycle) {
          items = await NoteApi.getAllNodes(recycle: recycle);
        } else {
          items = await NoteApi.getByParentId(parentId);
        }
        final filtered = notesOnly
            ? items.where((item) => item.isNote).toList()
            : items;
        return {
          'parentId': all || recycle ? null : parentId,
          'count': filtered.length,
          'items': [for (final item in filtered) _noteSummary(item)],
        };
      },
    ),
    mcpTool(
      name: 'tb_notes_tree',
      title: '云笔记目录树',
      description: '返回完整云笔记目录树（文件夹嵌套），适合一次性了解资料结构。',
      category: '云笔记',
      readOnly: true,
      properties: {'includeRecycle': boolProp('是否包含回收站节点')},
      run: (call) async {
        final nodes = await NoteApi.getAllNodes();
        final recycleNodes = call.boolOr('includeRecycle')
            ? await NoteApi.getAllNodes(recycle: true)
            : const <NoteItem>[];
        final all = [...nodes, ...recycleNodes];
        return {'count': all.length, 'tree': _buildTree(all)};
      },
    ),
    mcpTool(
      name: 'tb_notes_search',
      title: '搜索云笔记',
      description: '按文件名关键词搜索云笔记（不含回收站）。',
      category: '云笔记',
      readOnly: true,
      properties: {'keyword': strProp('文件名关键词')},
      required: ['keyword'],
      run: (call) async {
        final items = await NoteApi.search(
          call.requireString('keyword', example: '数学'),
        );
        return {
          'count': items.length,
          'items': [for (final item in items) _noteSummary(item)],
        };
      },
    ),
    mcpTool(
      name: 'tb_notes_get',
      title: '云笔记详情',
      description:
          '按 fileId 获取节点信息与页面资源清单。syncLocal=true 时会同步下载到本地缓存'
          '（可能较慢），一般查询用默认 false。',
      category: '云笔记',
      readOnly: true,
      properties: {
        'fileId': strProp('云笔记 fileId'),
        'syncLocal': boolProp('是否把资源同步到本地缓存'),
      },
      required: ['fileId'],
      run: (call) async {
        final fileId = call.requireString('fileId');
        final node = await _findNote(fileId);
        if (node == null) throw McpToolException('找不到云笔记节点：$fileId');
        final resources = await NoteApi.getResources(
          fileId,
          syncLocal: call.boolOr('syncLocal'),
        );
        return {
          'note': _noteSummary(node),
          'raw': node.raw,
          'resources': [
            for (final resource in resources) _resourceJson(resource),
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_notes_resources',
      title: '云笔记页面资源',
      description: '只返回某篇云笔记的页面资源清单（截图 / 快照 / 矢量数据库 / 图片）。',
      category: '云笔记',
      readOnly: true,
      properties: {
        'fileId': strProp('云笔记 fileId'),
        'syncLocal': boolProp('是否同步下载到本地'),
      },
      required: ['fileId'],
      run: (call) async {
        final resources = await NoteApi.getResources(
          call.requireString('fileId'),
          syncLocal: call.boolOr('syncLocal'),
        );
        return {
          'count': resources.length,
          'items': [for (final resource in resources) _resourceJson(resource)],
        };
      },
    ),
    mcpTool(
      name: 'tb_notes_create_folder',
      title: '新建云笔记文件夹',
      description: '在指定父目录下新建文件夹。',
      category: '云笔记',
      properties: {
        'name': strProp('文件夹名称'),
        'parentId': strProp('父文件夹 id，默认 0（根目录）', defaultValue: '0'),
      },
      required: ['name'],
      run: (call) async {
        final name = call.requireString('name');
        final parentId = call.stringOr('parentId', '0');
        await NoteApi.createFolder(name, parentId);
        return {'ok': true, 'name': name, 'parentId': parentId};
      },
    ),
    mcpTool(
      name: 'tb_notes_create_note',
      title: '新建云笔记',
      description: '在指定父目录下新建空白云笔记。',
      category: '云笔记',
      properties: {
        'name': strProp('笔记名称'),
        'parentId': strProp('父文件夹 id，默认 0（根目录）', defaultValue: '0'),
        'pdfPath': strProp('可选：本机 PDF 路径，提供时逐页导入'),
      },
      required: ['name'],
      run: (call) async {
        final name = call.requireString('name');
        final parentId = call.stringOr('parentId', '0');
        final pdfPath = call.optString('pdfPath');
        if (pdfPath != null && pdfPath.trim().isNotEmpty) {
          final file = File(pdfPath);
          if (!await file.exists()) throw McpToolException('文件不存在：$pdfPath');
          final bytes = await file.readAsBytes();
          await PdfNoteService.importFiles(
            files: [NoteImportFile(name: file.uri.pathSegments.last, bytes: bytes)],
            noteName: name,
            parentId: parentId,
            onProgress: (percent, text) {
              debugPrint('[tb_notes_import_pdf] $percent% $text');
            },
          );
          return {'ok': true, 'name': name, 'parentId': parentId, 'pdf': file.uri.pathSegments.last};
        }
        await NoteApi.createNote(name, parentId);
        return {'ok': true, 'name': name, 'parentId': parentId};
      },
    ),
    mcpTool(
      name: 'tb_notes_rename',
      title: '重命名云笔记',
      description: '修改云笔记或文件夹名称。',
      category: '云笔记',
      properties: {'fileId': strProp('云笔记 fileId'), 'name': strProp('新名称')},
      required: ['fileId', 'name'],
      run: (call) async {
        final fileId = call.requireString('fileId');
        final note = await _findNote(fileId);
        if (note == null) throw McpToolException('找不到云笔记节点：$fileId');
        final name = call.requireString('name');
        await NoteApi.rename(note, name);
        return {'ok': true, 'fileId': fileId, 'name': name};
      },
    ),
    mcpTool(
      name: 'tb_notes_move',
      title: '移动云笔记',
      description: '把一个或多个云笔记/文件夹移动到目标文件夹。',
      category: '云笔记',
      properties: {
        'fileIds': arrayProp('要移动的 fileId 列表', itemDescription: '云笔记 fileId'),
        'parentId': strProp('目标文件夹 id，0 表示根目录'),
      },
      required: ['fileIds', 'parentId'],
      run: (call) async {
        final result = await NoteApi.moveToFolder(
          call.requireStringList('fileIds'),
          call.requireString('parentId', example: '0'),
        );
        return {
          'moved': result.moved,
          'skipped': result.skipped,
          'failed': result.failed,
        };
      },
    ),
    mcpTool(
      name: 'tb_notes_trash',
      title: '移入回收站',
      description: '把一个或多个云笔记移入官方回收站（可在官方客户端恢复）。',
      category: '云笔记',
      destructive: true,
      properties: {'fileIds': arrayProp('要移入回收站的 fileId 列表')},
      required: ['fileIds'],
      run: (call) async {
        final ids = call.requireStringList('fileIds');
        await NoteApi.moveToRecycleBin(ids);
        return {'ok': true, 'count': ids.length};
      },
    ),
    mcpTool(
      name: 'tb_notes_delete',
      title: '彻底删除云笔记',
      description: '彻底删除回收站里的云笔记（不可恢复）。',
      category: '云笔记',
      destructive: true,
      properties: {'fileIds': arrayProp('要彻底删除的 fileId 列表')},
      required: ['fileIds'],
      run: (call) async {
        final ids = call.requireStringList('fileIds');
        await NoteApi.deletePermanently(ids);
        return {'ok': true, 'count': ids.length};
      },
    ),
    mcpTool(
      name: 'tb_notes_export_zip',
      title: '导出云笔记图片 ZIP',
      description: '下载云笔记的全部页面截图与页内图片，打包成 ZIP 保存到应用数据目录。',
      category: '云笔记',
      properties: {
        'fileId': strProp('云笔记 fileId'),
        'name': strProp('输出文件名，省略自动生成'),
      },
      required: ['fileId'],
      run: (call) async {
        final fileId = call.requireString('fileId');
        final bytes = await NoteExportService.buildZip(fileId);
        final fileName =
            call.optString('name') ??
            'note-${fileId.length > 8 ? fileId.substring(0, 8) : fileId}.zip';
        final path = await saveExportFile(fileName: fileName, bytes: bytes);
        return {'ok': true, 'path': path, 'bytes': bytes.length};
      },
    ),
    mcpTool(
      name: 'tb_notes_export_pdf',
      title: '导出云笔记 PDF',
      description:
          '用本地矢量数据生成 PDF（笔迹/图形/文字/图片），保存到应用数据目录。'
          '首次导出会先同步整篇笔记的资源，耗时可能较长。',
      category: '云笔记',
      properties: {
        'fileId': strProp('云笔记 fileId'),
        'name': strProp('输出文件名，省略自动生成'),
      },
      required: ['fileId'],
      run: (call) async {
        final fileId = call.requireString('fileId');
        final bytes = await NoteExportService.buildPdf(fileId);
        final fileName =
            call.optString('name') ??
            'note-${fileId.length > 8 ? fileId.substring(0, 8) : fileId}.pdf';
        final path = await saveExportFile(fileName: fileName, bytes: bytes);
        return {'ok': true, 'path': path, 'bytes': bytes.length};
      },
    ),
    mcpTool(
      name: 'tb_teacher_share_list',
      title: '老师/同学分享给我的内容',
      description: '列出分享给我的云笔记、文件夹与源文件，可按文件名过滤。',
      category: '云笔记',
      readOnly: true,
      properties: {'keyword': strProp('文件名关键词')},
      run: (call) async {
        final result = await TeacherShareApi.sharedToMe(
          call.optString('keyword') ?? '',
        );
        return {
          'total': result.totalCount,
          'items': [for (final file in result.files) _shareSummary(file)],
        };
      },
    ),
    mcpTool(
      name: 'tb_teacher_share_teachers',
      title: '分享过内容的老师',
      description: '列出给当前学生分享过内容的老师（含最近分享时间）。',
      category: '云笔记',
      readOnly: true,
      run: (call) async {
        final teachers = await TeacherShareApi.retrieveTeachers();
        return {
          'count': teachers.length,
          'items': [
            for (final teacher in teachers)
              {
                'teacherId': teacher.teacherId,
                'teacherName': teacher.teacherName,
                'picture': teacher.picture,
                'updateTime': teacher.updateTime,
              },
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_teacher_share_by_teacher',
      title: '按老师查看分享',
      description: '列出某位老师分享给当前学生的全部内容。',
      category: '云笔记',
      readOnly: true,
      properties: {
        'teacherId': intProp('老师 id，可用 tb_teacher_share_teachers 查询'),
      },
      required: ['teacherId'],
      run: (call) async {
        final result = await TeacherShareApi.sharedByTeacher(
          call.requireInt('teacherId'),
        );
        return {
          'total': result.totalCount,
          'items': [for (final file in result.files) _shareSummary(file)],
        };
      },
    ),
    mcpTool(
      name: 'tb_teacher_share_children',
      title: '分享文件夹子节点',
      description: '浏览老师分享的文件夹里的子文件夹/文件。',
      category: '云笔记',
      readOnly: true,
      properties: {
        'parentId': strProp('文件夹 fileId'),
        'ownerId': intProp('分享者 ownerId'),
      },
      required: ['parentId', 'ownerId'],
      run: (call) async {
        final result = await TeacherShareApi.children(
          parentId: call.requireString('parentId'),
          ownerId: call.requireInt('ownerId'),
        );
        return {
          'total': result.totalCount,
          'items': [for (final file in result.files) _shareSummary(file)],
        };
      },
    ),
    mcpTool(
      name: 'tb_teacher_share_detail',
      title: '分享内容详情',
      description: '获取分享文件详情；若是云笔记，同时返回页面资源清单。打开他人文件必须带 ownerId。',
      category: '云笔记',
      readOnly: true,
      properties: {
        'fileId': strProp('分享文件 fileId'),
        'ownerId': intProp('分享者 ownerId'),
      },
      required: ['fileId', 'ownerId'],
      run: (call) async {
        final fileId = call.requireString('fileId');
        final ownerId = call.requireInt('ownerId');
        final file = await TeacherShareApi.shareFileById(
          fileId: fileId,
          ownerId: ownerId,
        );
        if (file == null) throw McpToolException('找不到分享内容：$fileId');
        final resources = file.isCloudNote
            ? await TeacherShareApi.resourcesOf(
                fileId: fileId,
                ownerId: ownerId,
              )
            : const <NoteResource>[];
        return {
          'file': _shareSummary(file),
          'absoluteUrl': file.absoluteUrl,
          'resources': [
            for (final resource in resources) _resourceJson(resource),
          ],
        };
      },
    ),
  ]);
}

Future<NoteItem?> _findNote(String fileId) async {
  final normal = await NoteApi.getAllNodes();
  for (final item in normal) {
    if (item.fileId == fileId) return item;
  }
  final recycled = await NoteApi.getAllNodes(recycle: true);
  for (final item in recycled) {
    if (item.fileId == fileId) return item;
  }
  return null;
}

Map<String, Object?> _noteSummary(NoteItem item) => {
  'fileId': item.fileId,
  'fileName': item.fileName,
  'type': item.type,
  'kind': item.isFolder ? 'folder' : (item.isNote ? 'note' : 'other'),
  'parentId': item.parentId,
  'createTime': item.createTime,
  'updateTime': item.updateTime,
  'isRecycleBin': item.isRecycleBin,
  if (item.raw['fileUrl'] != null) 'fileUrl': item.raw['fileUrl'],
  if (item.raw['version'] != null) 'version': item.raw['version'],
};

Map<String, Object?> _resourceJson(NoteResource resource) => {
  'id': resource.id,
  'md5': resource.md5,
  'url': resource.ossImageUrl,
  'pageIndex': resource.pageIndex,
  'pageName': resource.pageName,
  'resourceType': resource.resourceType,
};

Map<String, Object?> _shareSummary(TeacherShareFile file) => {
  'fileId': file.fileId,
  'fileName': file.fileName,
  'type': file.type,
  'kind': file.kind.label,
  'isFolder': file.isFolder,
  'isCloudNote': file.isCloudNote,
  'parentId': file.parentId,
  'ownerId': file.ownerId,
  'ownerName': file.ownerName,
  'shareTime': file.shareTime,
  'updateTime': file.updateTime,
  'absoluteUrl': file.absoluteUrl,
};

List<Map<String, Object?>> _buildTree(List<NoteItem> nodes) {
  final byParent = <String, List<NoteItem>>{};
  for (final node in nodes) {
    byParent.putIfAbsent(node.parentId, () => <NoteItem>[]).add(node);
  }
  for (final children in byParent.values) {
    children.sort((a, b) {
      if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
      return a.fileName.compareTo(b.fileName);
    });
  }
  final seen = <String>{};
  List<Map<String, Object?>> walk(String parentId, int depth) {
    if (depth > 20) return const [];
    final children = byParent[parentId] ?? const <NoteItem>[];
    final result = <Map<String, Object?>>[];
    for (final node in children) {
      if (!seen.add(node.fileId)) continue;
      result.add({
        ..._noteSummary(node),
        if (node.isFolder) 'children': walk(node.fileId, depth + 1),
      });
    }
    return result;
  }

  final tree = walk('0', 0);
  final orphans = nodes.where((node) => !seen.contains(node.fileId));
  return [
    ...tree,
    for (final node in orphans) {..._noteSummary(node), 'orphan': true},
  ];
}


