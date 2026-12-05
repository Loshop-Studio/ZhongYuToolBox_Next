import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_tool.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../../data/api/mistake_api.dart';
import '../../../data/api/mistake_v2_api.dart';
import '../../../data/models/mistake.dart';
import '../../../data/models/mistake_v2.dart';

/// 错题本（旧版 / 新版）工具。
void registerMistakeTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_mistake_books',
      title: '错题本列表',
      description: '列出当前学生的错题本（旧版 MistakeBook/* 接口）。',
      category: '错题本',
      readOnly: true,
      run: (call) async {
        final books = await MistakeApi.getMyBooks();
        return {
          'count': books.length,
          'items': [
            for (final book in books)
              {'id': book.id, 'name': book.name, ...book.raw},
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_mistake_items',
      title: '错题列表',
      description: '分页列出某本错题本里的错题。',
      category: '错题本',
      readOnly: true,
      properties: {
        'bookId': strProp('错题本 id'),
        'skip': intProp('跳过条数', defaultValue: 0, minimum: 0),
        'max': intProp('本次返回条数', defaultValue: 50, minimum: 1, maximum: 200),
      },
      required: ['bookId'],
      run: (call) async {
        final skip = call.intOr('skip', 0);
        final max = call.intOr('max', 50);
        final result = await MistakeApi.searchItems(
          call.requireString('bookId'),
          skipCount: skip,
          maxResultCount: max,
        );
        return pageData(
          items: [for (final item in result.items) _itemJson(item)],
          total: result.total,
          skip: skip,
          max: max,
        );
      },
    ),
    mcpTool(
      name: 'tb_mistake_detail',
      title: '错题详情（旧版）',
      description: '获取错题详情：题目路径、笔记、图片笔记。',
      category: '错题本',
      readOnly: true,
      properties: {'itemId': strProp('错题 id')},
      required: ['itemId'],
      run: (call) async {
        final detail = await MistakeApi.getDetail(call.requireString('itemId'));
        if (detail == null) throw McpToolException('找不到错题');
        return {
          'qstPath': detail.qstPath,
          'note': detail.note,
          'pictureNote': detail.pictureNote,
        };
      },
    ),
    mcpTool(
      name: 'tb_mistake_question_html',
      title: '错题原始 HTML',
      description: '按 qstPath 获取错题题目 HTML（含解析），直接返回原始 HTML。',
      category: '错题本',
      readOnly: true,
      properties: {
        'qstPath': strProp('错题题目路径（tb_mistake_detail 返回的 qstPath）'),
        'maxChars': intProp('最大字符数，0 表示不截断', defaultValue: 500000),
      },
      required: ['qstPath'],
      run: (call) async {
        final html = await MistakeApi.fetchQuestionHtml(
          call.requireString('qstPath'),
        );
        final maxChars = call.intOr('maxChars', 500000);
        final truncated = maxChars > 0 && html.length > maxChars;
        return McpToolResult(
          data: {
            'length': html.length,
            'truncated': truncated,
            'html': truncated ? html.substring(0, maxChars) : html,
          },
          text: truncated ? html.substring(0, maxChars) : html,
        );
      },
    ),
    mcpTool(
      name: 'tb_mistake_note_screenshot',
      title: '错题笔记截图地址',
      description: '从笔记 fileList.json 里解析出错题笔记截图 screenshot.png 的地址。',
      category: '错题本',
      readOnly: true,
      properties: {'noteUrl': strProp('错题笔记地址（fileList.json）')},
      required: ['noteUrl'],
      run: (call) async {
        final url = await MistakeApi.fetchNoteScreenshot(
          call.requireString('noteUrl'),
        );
        return {'url': url};
      },
    ),
    mcpTool(
      name: 'tb_mistake_remove',
      title: '移除错题',
      description: '从错题本移除一个或多个错题。',
      category: '错题本',
      destructive: true,
      properties: {
        'bookId': strProp('错题本 id'),
        'itemIds': arrayProp('错题 id 列表'),
      },
      required: ['bookId', 'itemIds'],
      run: (call) async {
        final ids = call.requireStringList('itemIds');
        await MistakeApi.removeItems(call.requireString('bookId'), ids);
        return {'ok': true, 'count': ids.length};
      },
    ),
    mcpTool(
      name: 'tb_mistake_v2_topics',
      title: '错题知识点筛选',
      description: '返回错题本题目的知识点 / 筛选选项。',
      category: '错题本',
      readOnly: true,
      run: (call) async {
        final topics = await MistakeV2Api.getTopics();
        return {
          'count': topics.length,
          'items': [
            for (final topic in topics)
              {'id': topic.id, 'name': topic.name, 'count': topic.count},
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_mistake_v2_search',
      title: '新版错题搜索',
      description: '分页搜索新版错题本，可按知识点 id 过滤。',
      category: '错题本',
      readOnly: true,
      properties: {
        'topicIds': arrayProp('知识点 id 列表', itemType: 'integer'),
        'skip': intProp('跳过条数', defaultValue: 0, minimum: 0),
        'max': intProp('本次返回条数', defaultValue: 30, minimum: 1, maximum: 100),
      },
      run: (call) async {
        final skip = call.intOr('skip', 0);
        final max = call.intOr('max', 30);
        final result = await MistakeV2Api.search(
          topicIds: call.intList('topicIds'),
          skipCount: skip,
          maxResultCount: max,
        );
        return pageData(
          items: [for (final item in result.items) _itemV2Json(item)],
          total: result.total,
          skip: skip,
          max: max,
        );
      },
    ),
    mcpTool(
      name: 'tb_mistake_v2_detail',
      title: '新版错题详情',
      description: '获取新版错题详情（题目、答案、解析、标签等）。',
      category: '错题本',
      readOnly: true,
      properties: {
        'itemId': strProp('错题 id'),
        'custom': boolProp('是否自建错题（GetCustom... 接口）'),
      },
      required: ['itemId'],
      run: (call) async {
        final detail = await MistakeV2Api.getDetail(
          call.requireString('itemId'),
          custom: call.boolOr('custom'),
        );
        if (detail == null) throw McpToolException('找不到错题');
        return detail;
      },
    ),
    mcpTool(
      name: 'tb_mistake_v2_review_home',
      title: '错题复习首页',
      description: '获取错题复习首页数据（待复习数量、计划等）。',
      category: '错题本',
      readOnly: true,
      run: (call) async {
        return (await MistakeV2Api.getReviewHome()).toJson();
      },
    ),
    mcpTool(
      name: 'tb_mistake_v2_collections',
      title: '错题集列表',
      description: '列出当前学生的错题集（自定义分组）。',
      category: '错题本',
      readOnly: true,
      run: (call) async {
        final items = await MistakeV2Api.getCollections();
        return {'count': items.length, 'items': items};
      },
    ),
    mcpTool(
      name: 'tb_mistake_v2_collection_items',
      title: '错题集内容',
      description: '分页列出某个错题集里的错题。',
      category: '错题本',
      readOnly: true,
      properties: {
        'collectionId': strProp('错题集 id'),
        'skip': intProp('跳过条数', defaultValue: 0, minimum: 0),
        'max': intProp('本次返回条数', defaultValue: 30, minimum: 1, maximum: 100),
      },
      required: ['collectionId'],
      run: (call) async {
        final skip = call.intOr('skip', 0);
        final max = call.intOr('max', 30);
        final result = await MistakeV2Api.getCollectionItems(
          call.requireString('collectionId'),
          skipCount: skip,
          maxResultCount: max,
        );
        return pageData(
          items: [for (final item in result.items) _itemV2Json(item)],
          total: result.total,
          skip: skip,
          max: max,
        );
      },
    ),
    mcpTool(
      name: 'tb_mistake_v2_create_collection',
      title: '新建错题集',
      description: '新建一个自定义错题集。',
      category: '错题本',
      properties: {'name': strProp('错题集名称')},
      required: ['name'],
      run: (call) async {
        final name = call.requireString('name');
        await MistakeV2Api.createCollection(name);
        return {'ok': true, 'name': name};
      },
    ),
    mcpTool(
      name: 'tb_mistake_v2_add_to_collections',
      title: '加入错题集',
      description: '把若干错题加入一个或多个错题集。',
      category: '错题本',
      properties: {
        'collectionIds': arrayProp('错题集 id 列表', itemType: 'integer'),
        'itemIds': arrayProp('错题 id 列表', itemType: 'integer'),
      },
      required: ['collectionIds', 'itemIds'],
      run: (call) async {
        final collectionIds = call.intList('collectionIds');
        final itemIds = call.intList('itemIds');
        await MistakeV2Api.addItemsToCollections(
          collectionIds: collectionIds,
          itemIds: itemIds,
        );
        return {
          'ok': true,
          'collections': collectionIds.length,
          'items': itemIds.length,
        };
      },
    ),
    mcpTool(
      name: 'tb_mistake_v2_remove_from_collection',
      title: '从错题集移除',
      description: '从一个错题集移除若干错题。',
      category: '错题本',
      destructive: true,
      properties: {
        'collectionId': intProp('错题集 id'),
        'itemIds': arrayProp('错题 id 列表', itemType: 'integer'),
      },
      required: ['collectionId', 'itemIds'],
      run: (call) async {
        final itemIds = call.intList('itemIds');
        await MistakeV2Api.removeItemsFromCollection(
          collectionId: call.requireInt('collectionId'),
          itemIds: itemIds,
        );
        return {'ok': true, 'count': itemIds.length};
      },
    ),
  ]);
}

Map<String, Object?> _itemJson(MistakeItem item) => {
  ...item.raw,
  'id': item.id,
  'source': item.source,
  'stemShoot': item.stemShoot,
  'creationTime': item.creationTime,
};

Map<String, Object?> _itemV2Json(MistakeItemV2 item) => {
  ...item.raw,
  'id': item.id,
  'topicName': item.topicName,
  'source': item.source,
  'title': item.title,
  'examName': item.examName,
  'number': item.number,
  'stemShoot': item.stemShoot,
  'creationTime': item.creationTime,
};
