import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_navigation.dart';
import '../../mcp/mcp_tool.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../../data/api/column_api.dart';
import '../../../data/models/column.dart';
import '../../storage/session_manager.dart';

/// 在线专栏 / 收藏 / 消息 / 公告类工具。
void registerColumnTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_column_tree',
      title: '专栏学科树',
      description: '返回在线专栏的「学科 → 专栏」树，含专栏 id 与名称。',
      category: '专栏',
      readOnly: true,
      run: (call) async {
        final topics = await ColumnApi.getTopicSpecial();
        return {
          'count': topics.length,
          'items': [
            for (final topic in topics)
              {
                'topicId': topic.topicId,
                'topicName': topic.topicName,
                'columns': [
                  for (final column in topic.cols)
                    {'id': column.id, 'name': column.name},
                ],
              },
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_column_pages',
      title: '专栏文章列表',
      description: '分页列出某专栏的文章；传 keyword 时按标题搜索。',
      category: '专栏',
      readOnly: true,
      properties: {
        'colId': intProp('专栏 id（来自 tb_column_tree）'),
        'keyword': strProp('标题关键词'),
        'skip': intProp('跳过条数', defaultValue: 0, minimum: 0),
        'max': intProp('本次返回条数', defaultValue: 20, minimum: 1, maximum: 100),
        'orderBy': strProp('排序字段', defaultValue: 'PublishTime'),
      },
      required: ['colId'],
      run: (call) async {
        final skip = call.intOr('skip', 0);
        final max = call.intOr('max', 20);
        final result = await ColumnApi.searchPagesByColId(
          call.requireInt('colId'),
          pageTitle: call.optString('keyword') ?? '',
          skipCount: skip,
          maxResultCount: max,
          orderBy: call.stringOr('orderBy', 'PublishTime'),
        );
        return pageData(
          items: [for (final item in result.items) _pageItemJson(item)],
          total: result.total,
          skip: skip,
          max: max,
        );
      },
    ),
    mcpTool(
      name: 'tb_column_page_detail',
      title: '专栏文章详情',
      description: '获取文章详情与正文 HTML。maxChars=0 可关闭截断；返回 text 内容同时带元数据。',
      category: '专栏',
      readOnly: true,
      properties: {
        'pageId': intProp('文章 id'),
        'maxChars': intProp('正文最大字符数，0 表示不截断', defaultValue: 500000),
      },
      required: ['pageId'],
      run: (call) async {
        final detail = await ColumnApi.getPageDetail(call.requireInt('pageId'));
        final maxChars = call.intOr('maxChars', 500000);
        final truncated = maxChars > 0 && detail.content.length > maxChars;
        final content = truncated
            ? detail.content.substring(0, maxChars)
            : detail.content;
        final data = {
          'id': detail.id,
          'title': detail.title,
          'publisher': detail.publisher,
          'lastModificationTime': detail.lastModificationTime,
          'stars': detail.stars,
          'collects': detail.collects,
          'comments': detail.comments,
          'hits': detail.hits,
          'hasStar': detail.hasStar,
          'isCollected': detail.isCollected,
          'specialColId': detail.specialColId,
          'collectionId': detail.collectionIdFor(
            int.tryParse(SessionManager.instance.session.userId) ?? 0,
          ),
          'contentLength': detail.content.length,
          'contentTruncated': truncated,
          'content': content,
        };
        return McpToolResult(
          data: data,
          text: truncated || detail.content.isEmpty
              ? prettyJson(data)
              : detail.content,
        );
      },
    ),
    mcpTool(
      name: 'tb_column_like',
      title: '点赞/取消点赞文章',
      description: 'like=true 点赞，false 取消点赞。',
      category: '专栏',
      properties: {
        'pageId': intProp('文章 id'),
        'like': boolProp('true=点赞，false=取消', defaultValue: true),
      },
      required: ['pageId'],
      run: (call) async {
        final pageId = call.requireInt('pageId');
        if (call.boolOr('like', fallback: true)) {
          await ColumnApi.addStar(pageId);
        } else {
          await ColumnApi.removeStar(pageId);
        }
        return {'ok': true, 'pageId': pageId};
      },
    ),
    mcpTool(
      name: 'tb_column_collect',
      title: '收藏文章',
      description: '把文章收藏到指定收藏夹；catalogId=0 表示默认收藏夹。',
      category: '专栏',
      properties: {
        'pageId': intProp('文章 id'),
        'catalogId': intProp('收藏夹 id，0 表示默认', defaultValue: 0),
      },
      required: ['pageId'],
      run: (call) async {
        await ColumnApi.collectSpecialPage(
          catalogId: call.intOr('catalogId', 0),
          specialPageId: call.requireInt('pageId'),
        );
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_column_uncollect',
      title: '取消收藏文章',
      description: '按收藏记录 id（collectionId）取消收藏。文章详情里的 collectionId 字段可直接使用。',
      category: '专栏',
      properties: {'collectionId': intProp('收藏记录 id')},
      required: ['collectionId'],
      run: (call) async {
        await ColumnApi.unCollectSpecialPage(call.requireInt('collectionId'));
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_column_catalogs',
      title: '我的收藏夹',
      description: '列出我的收藏夹（含收藏数量）。',
      category: '专栏',
      readOnly: true,
      run: (call) async {
        final catalogs = await ColumnApi.getSpecialCatalog();
        return {
          'count': catalogs.length,
          'items': [
            for (final catalog in catalogs)
              {
                'id': catalog.id,
                'name': catalog.name,
                'collectCount': catalog.collectCount,
              },
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_column_catalog_save',
      title: '新建/重命名收藏夹',
      description: 'id 省略或为 0 时新建，否则重命名该收藏夹。',
      category: '专栏',
      properties: {
        'name': strProp('收藏夹名称'),
        'id': intProp('收藏夹 id；省略表示新建', defaultValue: 0),
      },
      required: ['name'],
      run: (call) async {
        final catalog = await ColumnApi.createOrEditCatalog(
          name: call.requireString('name'),
          id: call.intOr('id', 0),
        );
        return {
          'id': catalog.id,
          'name': catalog.name,
          'collectCount': catalog.collectCount,
        };
      },
    ),
    mcpTool(
      name: 'tb_column_catalog_delete',
      title: '删除收藏夹',
      description: '删除一个收藏夹（不会删除文章本身）。',
      category: '专栏',
      destructive: true,
      properties: {'id': intProp('收藏夹 id')},
      required: ['id'],
      run: (call) async {
        await ColumnApi.removeCatalog(call.requireInt('id'));
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_column_catalog_pages',
      title: '收藏夹文章',
      description: '分页列出某个收藏夹里的文章。',
      category: '专栏',
      readOnly: true,
      properties: {
        'catalogId': intProp('收藏夹 id'),
        'skip': intProp('跳过条数', defaultValue: 0, minimum: 0),
        'max': intProp('本次返回条数', defaultValue: 20, minimum: 1, maximum: 100),
      },
      required: ['catalogId'],
      run: (call) async {
        final skip = call.intOr('skip', 0);
        final max = call.intOr('max', 20);
        final result = await ColumnApi.getMyCatalogPages(
          call.requireInt('catalogId'),
          skipCount: skip,
          maxResultCount: max,
        );
        return pageData(
          items: [for (final item in result.items) _catalogPageJson(item)],
          total: result.total,
          skip: skip,
          max: max,
        );
      },
    ),
    mcpTool(
      name: 'tb_column_comments',
      title: '文章评论',
      description: '分页获取文章评论；publicOnly=true 只看公开评论，myOnly=true 只看我的评论。',
      category: '专栏',
      readOnly: true,
      properties: {
        'pageId': intProp('文章 id'),
        'publicOnly': boolProp('只看公开评论'),
        'myOnly': boolProp('只看我的评论'),
        'skip': intProp('跳过条数', defaultValue: 0, minimum: 0),
        'max': intProp('本次返回条数', defaultValue: 20, minimum: 1, maximum: 100),
      },
      required: ['pageId'],
      run: (call) async {
        final skip = call.intOr('skip', 0);
        final max = call.intOr('max', 20);
        final result = await ColumnApi.getPageComments(
          call.requireInt('pageId'),
          publicOnly: call.boolOr('publicOnly'),
          myOnly: call.boolOr('myOnly'),
          skipCount: skip,
          maxResultCount: max,
        );
        return pageData(
          items: [for (final item in result.items) _commentJson(item)],
          total: result.total,
          skip: skip,
          max: max,
        );
      },
    ),
    mcpTool(
      name: 'tb_column_comment_create',
      title: '发表评论',
      description: '在文章下发表评论（最多 100 字）。',
      category: '专栏',
      properties: {
        'pageId': intProp('文章 id'),
        'content': strProp('评论内容（≤100 字）'),
      },
      required: ['pageId', 'content'],
      run: (call) async {
        await ColumnApi.createPageComment(
          call.requireInt('pageId'),
          call.requireString('content'),
        );
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_column_comment_reply',
      title: '回复评论',
      description: '回复某条文章评论（最多 100 字）。',
      category: '专栏',
      properties: {
        'commentId': intProp('评论 id'),
        'reply': strProp('回复内容（≤100 字）'),
      },
      required: ['commentId', 'reply'],
      run: (call) async {
        await ColumnApi.replyPageComment(
          call.requireInt('commentId'),
          call.requireString('reply'),
        );
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_column_messages',
      title: '专栏消息列表',
      description: '分页获取消息中心列表；type=2 专栏更新，type=3 公告。',
      category: '专栏',
      readOnly: true,
      properties: {
        'type': intProp('消息类型：2 专栏消息 / 3 公告', defaultValue: 2),
        'skip': intProp('跳过条数', defaultValue: 0, minimum: 0),
        'max': intProp('本次返回条数', defaultValue: 20, minimum: 1, maximum: 100),
      },
      run: (call) async {
        final skip = call.intOr('skip', 0);
        final max = call.intOr('max', 20);
        final result = await ColumnApi.getMyMessageList(
          type: call.intOr('type', 2),
          skipCount: skip,
          maxResultCount: max,
        );
        return pageData(
          items: [for (final item in result.items) _messageJson(item)],
          total: result.total,
          skip: skip,
          max: max,
        );
      },
    ),
    mcpTool(
      name: 'tb_column_message_read',
      title: '标记消息已读',
      description: '把一条专栏/公告消息标记为已读。',
      category: '专栏',
      properties: {'messageId': strProp('消息 id')},
      required: ['messageId'],
      run: (call) async {
        final messageId = call.requireString('messageId');
        await ColumnApi.setMessageRead(messageId);
        return {'ok': true, 'messageId': messageId};
      },
    ),
    mcpTool(
      name: 'tb_notice_get',
      title: '公告详情',
      description: '获取公告标题与正文内容（HTML）。',
      category: '专栏',
      readOnly: true,
      properties: {'noticeId': intProp('公告 id')},
      required: ['noticeId'],
      run: (call) async {
        final notice = await ColumnApi.getNotice(call.requireInt('noticeId'));
        return {
          'title': notice.title,
          'content': notice.content,
          'type': notice.type,
          'targetCount': notice.targetCount,
          'readCount': notice.readCount,
        };
      },
    ),
    mcpTool(
      name: 'tb_column_open_article',
      title: '在 App 打开专栏文章',
      description: '在 App 内打开专栏文章页（用户可见，可继续用 webview_* 读取页面文本/HTML）。',
      category: '专栏',
      properties: {
        'pageId': intProp('文章 id'),
        'colId': intProp('专栏 id（可选）'),
        'colName': strProp('专栏名称（可选）'),
      },
      required: ['pageId'],
      run: (call) {
        final pageId = call.requireInt('pageId');
        final query = <String, String>{
          if (call.optInt('colId') != null) 'colId': '${call.optInt('colId')}',
          if (call.optString('colName') != null)
            'colName': call.optString('colName')!,
        };
        final location = Uri(
          path: '/article/$pageId',
          queryParameters: query.isEmpty ? null : query,
        ).toString();
        McpNavigation.open(location);
        return {'ok': true, 'route': location};
      },
    ),
  ]);
}

Map<String, Object?> _pageItemJson(ColumnPageItem item) => {
  'id': item.id,
  'title': item.title,
  'publishTime': item.publishTime,
  'hits': item.hits,
  'comments': item.comments,
  'stars': item.stars,
  'isRead': item.isRead,
  'isTop': item.isTop,
};

Map<String, Object?> _catalogPageJson(CatalogPageItem item) => {
  'id': item.id,
  'specialPageId': item.specialPageId,
  'title': item.title,
  'collectTime': item.collectTime,
  'hits': item.hits,
  'comments': item.comments,
  'stars': item.stars,
  'collects': item.collects,
};

Map<String, Object?> _commentJson(ColumnComment item) => {
  'id': item.id,
  'userId': item.userId,
  'userName': item.userName,
  'userPicture': item.userPicture,
  'commentTime': item.commentTime,
  'content': item.content,
  'isActive': item.isActive,
  'allowReply': item.allowReply,
  'replies': [
    for (final reply in item.replies)
      {
        'id': reply.id,
        'userName': reply.userName,
        'replyTime': reply.replyTime,
        'content': reply.content,
      },
  ],
};

Map<String, Object?> _messageJson(AppMessage item) => {
  'id': item.id,
  'title': item.title,
  'creationTime': item.creationTime,
  'isRead': item.isRead,
  'pageId': item.pageId,
  'senderName': item.senderName,
  'senderPhoto': item.senderPhoto,
};
