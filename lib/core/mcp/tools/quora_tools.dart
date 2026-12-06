import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_navigation.dart';
import '../../mcp/mcp_tool.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../../data/api/quora_api.dart';
import '../../../data/models/quora.dart';

/// 随身答（分类 / 会话 / 消息 / 提问）工具。
void registerQuoraTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_quora_catalogs',
      title: '随身答分类',
      description: '列出随身答分类（含系统分类与未读数）。',
      category: '随身答',
      readOnly: true,
      run: (call) async {
        final catalogs = await QuoraApi.getCatalogs();
        return {
          'count': catalogs.length,
          'items': [for (final catalog in catalogs) _catalogJson(catalog)],
        };
      },
    ),
    mcpTool(
      name: 'tb_quora_catalog_add',
      title: '新建随身答分类',
      description: '新建自定义分类，返回后端生成的分类 id。',
      category: '随身答',
      properties: {'name': strProp('分类名称')},
      required: ['name'],
      run: (call) async {
        final id = await QuoraApi.addCatalog(call.requireString('name'));
        return {'ok': true, 'id': id};
      },
    ),
    mcpTool(
      name: 'tb_quora_catalog_update',
      title: '重命名随身答分类',
      description: '修改自定义分类名称（系统分类不可修改）。',
      category: '随身答',
      properties: {'id': intProp('分类 id'), 'name': strProp('新名称')},
      required: ['id', 'name'],
      run: (call) async {
        await QuoraApi.updateCatalog(
          id: call.requireInt('id'),
          name: call.requireString('name'),
        );
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_quora_catalog_delete',
      title: '删除随身答分类',
      description: '删除自定义分类（系统分类不可删除）。',
      category: '随身答',
      destructive: true,
      properties: {'id': intProp('分类 id')},
      required: ['id'],
      run: (call) async {
        await QuoraApi.deleteCatalog(call.requireInt('id'));
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_quora_catalog_sort',
      title: '调整分类顺序',
      description: '按给定 id 顺序重排自定义分类（系统分类保持最前）。',
      category: '随身答',
      properties: {'orderedIds': arrayProp('自定义分类 id 顺序', itemType: 'integer')},
      required: ['orderedIds'],
      run: (call) async {
        final ids = call.intList('orderedIds');
        final catalogs = await QuoraApi.getCatalogs();
        final custom = catalogs.where((item) => !item.isSystem).toList();
        final byId = {for (final item in custom) item.numericId: item};
        final ordered = <QuoraCatalog>[];
        for (final id in ids) {
          final item = byId.remove(id);
          if (item != null) ordered.add(item);
        }
        ordered.addAll(byId.values);
        await QuoraApi.alterCatalogSort(ordered.withContinuousSort());
        return {'ok': true, 'count': ordered.length};
      },
    ),
    mcpTool(
      name: 'tb_quora_topics',
      title: '随身答学科',
      description: '列出当前学生可见的随身答学科。',
      category: '随身答',
      readOnly: true,
      run: (call) async {
        final topics = await QuoraApi.getStudentTopics();
        return {
          'count': topics.length,
          'items': [
            for (final topic in topics) {'id': topic.id, 'name': topic.name},
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_quora_sessions',
      title: '随身答会话列表',
      description:
          '分页获取会话，可按关键词、分类、科目、我的/教师视角、问答状态、排序与时间过滤。'
          'isCollect=true 时改用收藏列表接口（只看科目与收藏时间）。',
      category: '随身答',
      readOnly: true,
      properties: {
        'keyword': strProp('关键词'),
        'catalogId': intProp('分类 id，0 表示全部', defaultValue: 0),
        'topicId': intProp('科目 id，0 表示全部科目', defaultValue: 0),
        'skip': intProp('跳过条数', defaultValue: 0, minimum: 0),
        'take': intProp('本次返回条数', defaultValue: 20, minimum: 1, maximum: 100),
        'orderBy': intProp(
          '排序：0 按更新时间 / 1 按加入时间 / 2 按评论数',
          defaultValue: 0,
          minimum: 0,
          maximum: 2,
        ),
        'myStatus': arrayProp(
          '「我的」多选：0 不限 / 1 我问的 / 2 我回复过 / 3 我未回复 / 4 我未查看',
          itemType: 'integer',
        ),
        'teacherStatus': arrayProp(
          '「教师」多选：0 不限 / 5 教师发起的 / 6 教师回复过',
          itemType: 'integer',
        ),
        'quoraState': intProp(
          '问答状态：0 不限 / 1 进行中 / 2 已关闭',
          defaultValue: 0,
          minimum: 0,
          maximum: 2,
        ),
        'isCollect': boolProp('只看收藏'),
        'updateStart': strProp('更新时间起点（yyyy-MM-dd HH:mm:ss）'),
        'updateEnd': strProp('更新时间终点'),
        'joinStart': strProp('加入时间起点（yyyy-MM-dd HH:mm:ss）'),
        'joinEnd': strProp('加入时间终点'),
        'collectStart': strProp('收藏时间起点（仅 isCollect=true 时生效）'),
        'collectEnd': strProp('收藏时间终点（仅 isCollect=true 时生效）'),
      },
      run: (call) async {
        final skip = call.intOr('skip', 0);
        final take = call.intOr('take', 20);
        final myStatus = _filterKeys(call.intList('myStatus'));
        final teacherStatus = _filterKeys(call.intList('teacherStatus'));
        final sessions = call.boolOr('isCollect')
            ? await QuoraApi.getCollectSessions(
                keyword: call.optString('keyword') ?? '',
                topicId: call.intOr('topicId', 0),
                skip: skip,
                take: take,
                collectStart: call.optString('collectStart') ?? '',
                collectEnd: call.optString('collectEnd') ?? '',
              )
            : await QuoraApi.getSessions(
                keyword: call.optString('keyword') ?? '',
                catalogId: call.intOr('catalogId', 0),
                topicId: call.intOr('topicId', 0),
                orderBy: call.intOr('orderBy', 0),
                skip: skip,
                take: take,
                justWatch: myStatus,
                justWatchByTeacher: teacherStatus,
                quoraState: call.intOr('quoraState', 0),
                updateStart: call.optString('updateStart') ?? '',
                updateEnd: call.optString('updateEnd') ?? '',
                joinStart: call.optString('joinStart') ?? '',
                joinEnd: call.optString('joinEnd') ?? '',
              );
        return {
          'items': [for (final session in sessions) _sessionJson(session)],
          'count': sessions.length,
          'skip': skip,
          'take': take,
          'hasMore': sessions.length >= take,
        };
      },
    ),
    mcpTool(
      name: 'tb_quora_session_info',
      title: '随身答会话详情',
      description: '获取会话详情（提问人 id、状态、是否收藏、是否已「懂了」）。',
      category: '随身答',
      readOnly: true,
      properties: {'sessionId': strProp('会话 id')},
      required: ['sessionId'],
      run: (call) async {
        final info = await QuoraApi.getSessionById(
          call.requireString('sessionId'),
        );
        if (info == null) throw McpToolException('找不到会话');
        return {
          'id': info.id,
          'askUserId': info.askUserId,
          'state': info.state,
          'understood': info.understood,
          'isCollect': info.isCollect,
          'sessionRole': info.sessionRole,
          'summary': info.summary,
        };
      },
    ),
    mcpTool(
      name: 'tb_quora_messages',
      title: '随身答消息列表',
      description: '获取某个会话的消息（默认一次最多 1000 条）。',
      category: '随身答',
      readOnly: true,
      properties: {
        'sessionId': strProp('会话 id'),
        'skip': intProp('跳过条数', defaultValue: 0, minimum: 0),
        'take': intProp('返回条数', defaultValue: 1000, minimum: 1, maximum: 1000),
      },
      required: ['sessionId'],
      run: (call) async {
        final messages = await QuoraApi.getMessages(
          call.requireString('sessionId'),
          skip: call.intOr('skip', 0),
          take: call.intOr('take', 1000),
        );
        return {
          'count': messages.length,
          'items': [for (final message in messages) _messageJson(message)],
        };
      },
    ),
    mcpTool(
      name: 'tb_quora_reset_read',
      title: '清除会话未读',
      description: '把会话标记为已读（ResetReadState）。',
      category: '随身答',
      properties: {'sessionId': strProp('会话 id')},
      required: ['sessionId'],
      run: (call) async {
        final id = call.requireString('sessionId');
        await QuoraApi.resetReadState(id);
        return {'ok': true, 'sessionId': id};
      },
    ),
    mcpTool(
      name: 'tb_quora_set_state',
      title: '标记「懂了」/恢复',
      description: '设置会话状态：2=懂了，1=普通（仅本人发起的会话可标记）。',
      category: '随身答',
      properties: {
        'sessionId': strProp('会话 id'),
        'state': intProp(
          '1 普通 / 2 懂了',
          defaultValue: 2,
          minimum: 1,
          maximum: 2,
        ),
      },
      required: ['sessionId'],
      run: (call) async {
        await QuoraApi.setSessionState(
          sessionId: call.requireString('sessionId'),
          state: call.intOr('state', 2),
        );
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_quora_set_collect',
      title: '收藏/取消收藏会话',
      description: 'collect=true 收藏，false 取消收藏。',
      category: '随身答',
      properties: {
        'sessionId': strProp('会话 id'),
        'collect': boolProp('是否收藏', defaultValue: true),
      },
      required: ['sessionId'],
      run: (call) async {
        await QuoraApi.setCollect(
          sessionId: call.requireString('sessionId'),
          isCollect: call.boolOr('collect', fallback: true),
        );
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_quora_move',
      title: '移动会话到分类',
      description: '把一个或多个会话移动到指定分类（0 讨论中 / -1 已归档）。',
      category: '随身答',
      properties: {
        'catalogId': intProp('目标分类 id'),
        'sessionIds': arrayProp('会话 id 列表'),
      },
      required: ['catalogId', 'sessionIds'],
      run: (call) async {
        final ids = call.requireStringList('sessionIds');
        await QuoraApi.multiChangeCatalog(
          catalogId: call.requireInt('catalogId'),
          sessionIds: ids,
        );
        return {'ok': true, 'count': ids.length};
      },
    ),
    mcpTool(
      name: 'tb_quora_remove_sessions',
      title: '删除随身答问题',
      description:
          '批量删除整个提问及其全部回复（`Quora/MultiRemoveSessionAsync`），'
          '删除后不可恢复。',
      category: '随身答',
      destructive: true,
      properties: {'sessionIds': arrayProp('会话 id 列表')},
      required: ['sessionIds'],
      run: (call) async {
        final ids = call.requireStringList('sessionIds');
        await QuoraApi.multiRemoveSessions(ids);
        return {'ok': true, 'count': ids.length};
      },
    ),
    mcpTool(
      name: 'tb_quora_send_text',
      title: '回复随身答（文字）',
      description: '向会话发送一条文字回复；不需要画板图片。',
      category: '随身答',
      properties: {
        'sessionId': strProp('会话 id'),
        'content': strProp('回复文字'),
        'snapshot': strProp('可选快照图 URL'),
      },
      required: ['sessionId', 'content'],
      run: (call) async {
        await QuoraApi.addMessage(
          content: call.requireString('content'),
          sessionId: call.requireString('sessionId'),
          snapshot: call.optString('snapshot') ?? '',
        );
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_quora_remove_message',
      title: '删除随身答回复',
      description:
          '删除会话里的一条回复（`Quora/RemoveSessionMessageAsync`，按消息 id）。'
          '只能删自己有权限的消息，删除后不可恢复。',
      category: '随身答',
      destructive: true,
      properties: {'messageId': strProp('消息 id（GetMessages 返回的 id）')},
      required: ['messageId'],
      run: (call) async {
        final id = call.requireString('messageId');
        await QuoraApi.removeSessionMessage(id);
        return {'ok': true, 'messageId': id};
      },
    ),
    mcpTool(
      name: 'tb_quora_courses',
      title: '可提问课程',
      description: '列出当前学生订阅的课程，并标出是否允许发起提问（canAsk）。',
      category: '随身答',
      readOnly: true,
      run: (call) async {
        final courses = await QuoraApi.getSubscribedCourses();
        return {
          'count': courses.length,
          'items': [
            for (final course in courses)
              {
                'id': course.id,
                'title': course.title,
                'allowQuora': course.allowQuora,
                'state': course.state,
                'canAsk': course.canAsk,
              },
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_quora_create_session',
      title: '发起随身答提问',
      description:
          '用已上传的画板 ZIP 地址与预览图 URL 发起提问。'
          '纯文字提问请传任意 content URL（服务端按字符串保存）。',
      category: '随身答',
      properties: {
        'courseId': strProp('课程 id'),
        'content': strProp('画板 ZIP 地址 / 内容地址'),
        'snapshot': strProp('预览图 URL'),
        'summary': strProp('问题摘要'),
      },
      required: ['courseId', 'content', 'snapshot'],
      run: (call) async {
        final id = await QuoraApi.createSession(
          courseId: call.requireString('courseId'),
          content: call.requireString('content'),
          snapshot: call.requireString('snapshot'),
          summary: call.optString('summary') ?? '',
        );
        return {'ok': true, 'sessionId': id};
      },
    ),
    mcpTool(
      name: 'tb_quora_image_search',
      title: '图片搜索问题',
      description: '用图片 URL 搜索相似随身答问题。',
      category: '随身答',
      readOnly: true,
      properties: {'imgUrl': strProp('图片 URL')},
      required: ['imgUrl'],
      run: (call) async {
        final sessions = await QuoraApi.searchQuora(
          call.requireString('imgUrl'),
        );
        return {
          'count': sessions.length,
          'items': [for (final session in sessions) _sessionJson(session)],
        };
      },
    ),
    mcpTool(
      name: 'tb_quora_open',
      title: '在 App 打开随身答会话',
      description: '在 App 内打开会话详情页（用户可见）。',
      category: '随身答',
      properties: {'sessionId': strProp('会话 id')},
      required: ['sessionId'],
      run: (call) {
        final id = call.requireString('sessionId');
        final location = '/qa/${Uri.encodeComponent(id)}';
        McpNavigation.open(location);
        return {'ok': true, 'route': location};
      },
    ),
  ]);
}

/// 与官方一致：空列表按「不限」（0）处理，且「不限」不与其它键共存。
List<int> _filterKeys(List<int> keys) {
  if (keys.isEmpty || keys.contains(0)) return const <int>[0];
  return keys.toSet().toList()..sort();
}

Map<String, Object?> _catalogJson(QuoraCatalog catalog) => {
  'id': catalog.id,
  'name': catalog.displayName,
  'isSystem': catalog.isSystem,
  'sort': catalog.sort,
  'newMsgCount': catalog.newMsgCount,
  'newPrimaryMsgCount': catalog.newPrimaryMsgCount,
};

Map<String, Object?> _sessionJson(QuoraSession session) => {
  'id': session.id,
  'askUserName': session.askUserName,
  'askUserPhoto': session.askUserPhoto,
  'summary': session.summary,
  'snapshot': session.snapshot,
  'topicName': session.topicName,
  'className': session.className,
  'unread': session.unRead,
  'isCollect': session.isCollect,
};

Map<String, Object?> _messageJson(QuoraMessage message) => {
  'id': message.id,
  'userId': message.userId,
  'userName': message.userName,
  'userPhoto': message.userPhoto,
  'sendTime': message.sendTime,
  'snapshot': message.snapshot,
  'content': message.content,
  'isPrimary': message.isPrimary,
  'roleType': message.roleType,
};
