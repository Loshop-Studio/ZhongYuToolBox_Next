import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_navigation.dart';
import '../../mcp/mcp_tool.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../../data/api/app_store_api.dart';
import '../../../data/api/linspirer_api.dart';
import '../../../data/api/net_read_api.dart';
import '../../../data/api/oss_api.dart';
import '../../../data/models/linspirer.dart';
import '../../../features/assessment/exam_pending_store.dart';
import '../../../features/home/message_unread_store.dart';
import '../../../features/linspirer/linspirer_binding_store.dart';
import '../../../features/qa/qa_unread_store.dart';
import '../../../features/resources/pdf_note_service.dart';
import '../../../features/questionnaire/questionnaire_page.dart';
import '../../network/api_client.dart';
import '../../plugins/plugin_manager.dart';
import '../../storage/session_manager.dart';

/// 中育应用下载 / 网阅联考 / 问卷调查 / 领创 / 插件 / 消息中心 / OSS 工具。
void registerMiscTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_app_downloads_catalog',
      title: '中育应用下载目录',
      description: '列出主页「中育应用下载」里的官方学生端应用包名。',
      category: '应用',
      readOnly: true,
      run: (call) async {
        return {
          'items': [
            for (final app in studentApps)
              {'name': app.name, 'packageName': app.packageName},
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_app_download_check',
      title: '检查官方应用更新',
      description: '按 Android 包名查询官方最新版本、大小与下载地址。',
      category: '应用',
      readOnly: true,
      properties: {'packageName': strProp('Android 包名，例如 com.zykj.mistake')},
      required: ['packageName'],
      run: (call) async {
        final app = await AppStoreApi.checkUpdate(
          call.requireString('packageName'),
        );
        if (app == null) {
          return {'found': false, 'message': '服务端未返回该应用或已下架'};
        }
        return {
          'found': true,
          'name': app.name,
          'packageName': app.packageName,
          'versionName': app.versionName,
          'versionCode': app.versionCode,
          'size': app.size,
          'sizeText': app.sizeText,
          'fileUrl': app.fileUrl,
          'icon': app.icon,
        };
      },
    ),
    mcpTool(
      name: 'tb_app_download',
      title: '下载官方 APK',
      description:
          '下载并校验官方 APK（包名、大小、ZIP 结构、SHA-256），保存到应用数据目录。'
          '文件可能较大，耗时较长。',
      category: '应用',
      properties: {'packageName': strProp('Android 包名')},
      required: ['packageName'],
      run: (call) async {
        final app = await AppStoreApi.checkUpdate(
          call.requireString('packageName'),
        );
        if (app == null) throw McpToolException('服务端未返回该应用或已下架');
        final result = await AppStoreApi.downloadApk(app);
        final path = await saveExportFile(
          fileName: AppStoreApi.fileName(app),
          bytes: result.bytes,
        );
        return {
          'ok': true,
          'path': path,
          'bytes': result.bytes.length,
          'sha256': result.sha256,
          'versionName': app.versionName,
        };
      },
    ),
    mcpTool(
      name: 'tb_download_url',
      title: '下载文件到本地',
      description:
          '下载任意 http(s) 地址（附件、画板 ZIP、图片、APK 等）到应用数据目录 exports/。'
          'useLoginToken=true 时携带当前登录令牌并支持 401 自动恢复。',
      category: '应用',
      properties: {
        'url': strProp('完整 http/https 地址'),
        'name': strProp('保存文件名，省略按 URL 推断'),
        'useLoginToken': boolProp('是否携带当前登录令牌'),
        'headers': objectProp('额外请求头'),
      },
      required: ['url'],
      run: (call) async {
        final url = call.requireString('url');
        final uri = Uri.tryParse(url);
        if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
          throw McpToolException('url 必须是 http/https 地址');
        }
        Uint8List bytes;
        if (call.boolOr('useLoginToken')) {
          bytes = await ApiClient.instance.getBytes(
            url,
            headers: call
                .mapOr('headers', const {})
                .map((key, value) => MapEntry(key, '$value')),
          );
        } else {
          final response = await Dio().get<List<int>>(
            url,
            options: Options(
              responseType: ResponseType.bytes,
              validateStatus: (_) => true,
              headers: call
                  .mapOr('headers', const {})
                  .map((key, value) => MapEntry(key, '$value')),
            ),
          );
          final status = response.statusCode ?? 0;
          if (status < 200 || status >= 300) {
            throw McpToolException('下载失败：HTTP $status');
          }
          bytes = Uint8List.fromList(response.data ?? const []);
        }
        if (bytes.isEmpty) throw McpToolException('下载内容为空');
        final fallback = uri.pathSegments.isEmpty
            ? 'download.bin'
            : uri.pathSegments.last;
        final name = call.optString('name') ?? fallback;
        final path = await saveExportFile(fileName: name, bytes: bytes);
        return {'ok': true, 'path': path, 'bytes': bytes.length};
      },
    ),
    mcpTool(
      name: 'tb_net_read_url',
      title: '网阅联考入口地址',
      description: '换取网阅联考（东泥）免登录入口地址（带有效期）。',
      category: '应用',
      readOnly: true,
      properties: {'clientType': intProp('客户端类型，默认 2', defaultValue: 2)},
      run: (call) async {
        final url = await NetReadApi.getDnUrl(
          clientType: call.intOr('clientType', 2),
        );
        return {'url': url};
      },
    ),
    mcpTool(
      name: 'tb_net_read_open',
      title: '在 App 打开网阅联考',
      description: '打开 App 内置的网阅联考 WebView；随后可用 webview_* 读取页面。',
      category: '应用',
      run: (call) {
        McpNavigation.open('/net-read');
        return {'ok': true, 'route': '/net-read'};
      },
    ),
    mcpTool(
      name: 'tb_questionnaire_url',
      title: '问卷调查入口地址',
      description: '生成学校网页端问卷调查入口（包含当前 token，注意保密）。',
      category: '应用',
      readOnly: true,
      run: (call) async {
        final session = SessionManager.instance.session;
        return {
          'url': questionnaireEntryUrl(session),
          'schoolWebBaseUrl': schoolWebBaseUrl(session),
        };
      },
    ),
    mcpTool(
      name: 'tb_questionnaire_open',
      title: '在 App 打开问卷调查',
      description: '打开 App 内置的问卷调查 WebView；随后可用 webview_* 读取页面。',
      category: '应用',
      run: (call) {
        McpNavigation.open('/questionnaire');
        return {'ok': true, 'route': '/questionnaire'};
      },
    ),
    mcpTool(
      name: 'tb_linspirer_apps',
      title: '领创设备应用',
      description: '读取当前账号绑定领创设备上的策略应用与兴趣应用。未绑定时可传 swdid/model 临时查询。',
      category: '应用',
      readOnly: true,
      properties: {
        'swdid': strProp('设备号（省略使用本地绑定）'),
        'model': strProp('设备型号（省略使用本地绑定）'),
      },
      run: (call) async {
        final context = await _linspirerContext(call);
        final apps = await LinspirerApi.getAllApps(
          context.swdid,
          context.account,
          context.model,
        );
        return {
          'device': {
            'swdid': context.swdid,
            'model': context.model,
            'account': context.account,
          },
          'count': apps.length,
          'items': [for (final app in apps) _linspirerAppJson(app)],
        };
      },
    ),
    mcpTool(
      name: 'tb_linspirer_app_detail',
      title: '领创应用详情',
      description: '读取领创设备上某个应用的详情。',
      category: '应用',
      readOnly: true,
      properties: {
        'appId': strProp('领创应用 id'),
        'swdid': strProp('设备号（省略使用本地绑定）'),
        'model': strProp('设备型号（省略使用本地绑定）'),
      },
      required: ['appId'],
      run: (call) async {
        final context = await _linspirerContext(call);
        final detail = await LinspirerApi.getAppDetail(
          context.swdid,
          context.account,
          context.model,
          call.requireString('appId'),
        );
        return {
          'appId': call.requireString('appId'),
          'name': detail.name,
          'packageName': detail.packageName,
          'version': detail.version,
          'icon': detail.icon,
          'description': detail.description,
          'downloadPath': detail.downloadPath(context.swdid),
        };
      },
    ),
    mcpTool(
      name: 'tb_linspirer_password',
      title: '领创管理员密码',
      description: '根据绑定设备号与当天日期计算领创管理员密码（与 App 内「管理员密码」一致）。',
      category: '应用',
      readOnly: true,
      properties: {
        'swdid': strProp('设备号（省略使用本地绑定）'),
        'model': strProp('设备型号（省略使用本地绑定）'),
      },
      run: (call) async {
        final context = await _linspirerContext(call);
        final password = await LinspirerApi.calcPassword(
          context.swdid,
          context.account,
          context.model,
          studentId: context.studentId,
        );
        return {'swdid': context.swdid, 'password': password};
      },
    ),
    mcpTool(
      name: 'tb_linspirer_open',
      title: '在 App 打开领创',
      description: '打开 App 的领创页面（用户可见）。',
      category: '应用',
      run: (call) {
        McpNavigation.open('/linspirer');
        return {'ok': true, 'route': '/linspirer'};
      },
    ),
    mcpTool(
      name: 'tb_plugins_list',
      title: '已安装插件',
      description: '列出已安装插件、版本、启用状态、页面与动作挂载点。',
      category: '插件',
      readOnly: true,
      run: (call) async {
        final manager = PluginManager.instance;
        return {
          'count': manager.plugins.length,
          'sources': [for (final source in manager.sources) source.url],
          'items': [
            for (final plugin in manager.plugins)
              {
                'id': plugin.manifest.id,
                'name': plugin.manifest.name,
                'version': plugin.manifest.version,
                'author': plugin.manifest.author,
                'description': plugin.manifest.description,
                'runtime': plugin.manifest.runtime,
                'enabled': plugin.enabled,
                'directory': plugin.directoryPath,
                'pages': [
                  for (final page in plugin.manifest.pages)
                    {
                      'id': page.id,
                      'title': page.title,
                      'title': page.title,
                    },
                ],
                'actions': [
                  for (final action in plugin.manifest.actions)
                    {
                      'id': action.id,
                      'posId': action.posId,
                      'label': action.label,
                      'pageId': action.pageId,
                    },
                ],
                'providers': [
                  for (final provider in plugin.manifest.providers)
                    {'id': provider.id, 'name': provider.name},
                ],
              },
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_plugin_open',
      title: '打开插件页面',
      description: '在 App 内打开某个插件的页面（用户可见）。',
      category: '插件',
      properties: {'pluginId': strProp('插件 id'), 'pageId': strProp('插件页面 id')},
      required: ['pluginId', 'pageId'],
      run: (call) {
        final pluginId = call.requireString('pluginId');
        final pageId = call.requireString('pageId');
        final location =
            '/plugin/${Uri.encodeComponent(pluginId)}/${Uri.encodeComponent(pageId)}';
        McpNavigation.open(location);
        return {'ok': true, 'route': location};
      },
    ),
    mcpTool(
      name: 'tb_plugin_install',
      title: '安装插件',
      description: '从本机 .zytbplugin 文件或 Base64 安装插件。',
      category: '插件',
      properties: {
        'path': strProp('插件包本机路径'),
        'base64': strProp('插件包 Base64'),
        'sourceUrl': strProp('来源地址（可选）'),
      },
      run: (call) async {
        final binary = await readBinaryArg(
          call,
          fallbackName: 'plugin.zytbplugin',
        );
        await PluginManager.instance.installPackage(
          binary.bytes,
          sourceUrl: call.optString('sourceUrl'),
        );
        return {'ok': true, 'bytes': binary.bytes.length};
      },
    ),
    mcpTool(
      name: 'tb_plugin_set_enabled',
      title: '启用/停用插件',
      description: '设置插件启用状态。',
      category: '插件',
      properties: {
        'pluginId': strProp('插件 id'),
        'enabled': boolProp('是否启用', defaultValue: true),
      },
      required: ['pluginId'],
      run: (call) async {
        await PluginManager.instance.setEnabled(
          call.requireString('pluginId'),
          call.boolOr('enabled', fallback: true),
        );
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_plugin_remove',
      title: '删除插件',
      description: '卸载并删除插件目录。',
      category: '插件',
      destructive: true,
      properties: {'pluginId': strProp('插件 id')},
      required: ['pluginId'],
      run: (call) async {
        await PluginManager.instance.remove(call.requireString('pluginId'));
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_plugin_source_add',
      title: '添加插件索引源',
      description: '添加一个插件索引源地址并刷新目录。',
      category: '插件',
      properties: {'url': strProp('索引源 URL')},
      required: ['url'],
      run: (call) async {
        final url = call.requireString('url');
        await PluginManager.instance.addSource(url);
        await PluginManager.instance.refreshCatalog();
        return {'ok': true, 'url': url};
      },
    ),
    mcpTool(
      name: 'tb_plugin_catalog',
      title: '插件索引目录',
      description: '列出插件索引源里的可安装插件。',
      category: '插件',
      readOnly: true,
      run: (call) async {
        final manager = PluginManager.instance;
        return {
          'count': manager.catalog.length,
          'isRefreshing': manager.isRefreshing,
          'items': [
            for (final entry in manager.catalog)
              {
                'id': entry.id,
                'name': entry.name,
                'version': entry.displayVersion,
                'description': entry.description,
                'sourceUrl': entry.source.url,
              },
          ],
          'errors': manager.catalogErrors,
        };
      },
    ),
    mcpTool(
      name: 'tb_plugin_catalog_refresh',
      title: '刷新插件索引',
      description: '刷新所有插件索引源。',
      category: '插件',
      run: (call) async {
        await PluginManager.instance.refreshCatalog();
        return {'ok': true, 'count': PluginManager.instance.catalog.length};
      },
    ),
    mcpTool(
      name: 'tb_dev_oss_upload',
      title: '上传文件到 OSS',
      description:
          '把本机文件或 Base64 内容上传到中育 OSS，返回可公开访问的 URL。'
          '可用于头像、错题截图、随身答画板等。',
      category: '开发者',
      properties: {
        'path': strProp('本机文件路径'),
        'base64': strProp('文件 Base64'),
        'name': strProp('远端文件名'),
        'mime': strProp('MIME 类型，省略按扩展名推断'),
        'fc': strProp(
          '业务类型（影响 OSS 路径）',
          enumValues: [
            'note_v2',
            'eval_v2',
            'quora_v2',
            'mistake_v2',
            'study_v2',
            'column_v2',
            'paper_v2',
            'revise_v2',
            'selection_v2',
            'manage_v2',
          ],
          defaultValue: 'manage_v2',
        ),
      },
      run: (call) async {
        final binary = await readBinaryArg(call, fallbackName: 'upload.bin');
        final userId = SessionManager.instance.session.userId.isNotEmpty
            ? SessionManager.instance.session.userId
            : await OssApi.fetchUserId();
        final url = await OssApi.uploadBytes(
          bytes: binary.bytes,
          fileName: binary.name,
          userId: userId,
          fc: call.stringOr('fc', 'manage_v2'),
          mime: call.optString('mime') ?? mimeTypeOf(binary.name),
        );
        return {'ok': true, 'url': url, 'bytes': binary.bytes.length};
      },
    ),
    mcpTool(
      name: 'tb_messages_unread',
      title: '未读角标统计',
      description: '刷新并返回消息（公告 + 专栏）、随身答、待处理测评的未读/待办数量。',
      category: '消息',
      readOnly: true,
      run: (call) async {
        await Future.wait([
          MessageUnreadStore.instance.refresh(),
          QaUnreadStore.instance.refresh(),
          ExamPendingStore.instance.refresh(),
        ]);
        return {
          'messages': {
            'total': MessageUnreadStore.instance.count,
            'announcements': MessageUnreadStore.instance.announcementUnread,
            'columns': MessageUnreadStore.instance.columnUnread,
          },
          'quora': QaUnreadStore.instance.count,
          'pendingExams': ExamPendingStore.instance.count,
        };
      },
    ),
    mcpTool(
      name: 'tb_notes_import_pdf',
      title: '导入 PDF 到云笔记',
      description: '把本机 PDF 逐页渲染并上传成一条云笔记（需要登录）。',
      category: '云笔记',
      properties: {
        'path': strProp('PDF 本机路径'),
        'noteName': strProp('笔记名称，省略用文件名'),
        'parentId': strProp('父文件夹 id，默认 0'),
      },
      run: (call) async {
        final path = call.requireString('path');
        final file = File(path);
        if (!await file.exists()) {
          throw StateError('文件不存在：$path');
        }
        final bytes = await file.readAsBytes();
        final fallbackName = file.uri.pathSegments.isEmpty
            ? 'PDF 笔记'
            : file.uri.pathSegments.last.replaceAll(RegExp(r'\\.pdf$', caseSensitive: false), '');
        final noteName = call.optString('noteName')?.trim();
        await PdfNoteService.importFiles(
          files: [NoteImportFile(name: file.uri.pathSegments.last, bytes: bytes)],
          noteName: noteName == null || noteName.isEmpty ? fallbackName : noteName,
          parentId: call.optString('parentId') ?? '0',
          onProgress: (percent, text) {
            debugPrint('[tb_notes_import_pdf] $percent% $text');
          },
        );
        return {'ok': true, 'noteName': noteName, 'bytes': bytes.length};
      },
    ),
    mcpTool(
      name: 'tb_messages_open',
      title: '在 App 打开消息中心',
      description: '打开 App 消息中心（公告 + 专栏消息）。',
      category: '消息',
      run: (call) {
        McpNavigation.open('/messages');
        return {'ok': true, 'route': '/messages'};
      },
    ),
  ]);
}

Future<_LinspirerContext> _linspirerContext(McpToolCall call) async {
  final manager = SessionManager.instance;
  final binding = await LinspirerBindingStore.instance.load(manager.accountKey);
  final swdid = call.optString('swdid') ?? binding.swdid;
  final model = call.optString('model') ?? binding.model;
  if (swdid.isEmpty) {
    throw McpToolException('当前账号未绑定领创设备。请先在 App「领创」页完成绑定，或传入 swdid 与 model。');
  }
  return _LinspirerContext(
    swdid: swdid,
    model: model,
    account: manager.session.userName,
    studentId: binding.studentId,
  );
}

class _LinspirerContext {
  const _LinspirerContext({
    required this.swdid,
    required this.model,
    required this.account,
    required this.studentId,
  });

  final String swdid;
  final String model;
  final String account;
  final String studentId;
}

Map<String, Object?> _linspirerAppJson(LinspirerApp app) => {
  'id': app.id,
  'name': app.name,
  'packageName': app.packageName,
  'version': app.version,
  'icon': app.icon,
  'source': app.source,
};



