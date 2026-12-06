import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_navigation.dart';
import '../../mcp/mcp_tool.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../../data/api/exam_api.dart';
import '../../../data/api/exam_mistake_api.dart';
import '../../../data/models/exam.dart';

/// 测评类工具。
void registerExamTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_exam_tasks',
      title: '测评任务列表',
      description: '列出待处理 / 已完成 / 全部测评任务。pending=待处理，finished=已完成，all=全部。',
      category: '测评',
      readOnly: true,
      properties: {
        'status': strProp(
          '任务类型',
          enumValues: ['pending', 'finished', 'all'],
          defaultValue: 'pending',
        ),
        'page': intProp('页码，从 1 开始', defaultValue: 1, minimum: 1),
      },
      run: (call) async {
        final status = call.stringOr('status', 'pending');
        final type = switch (status) {
          'pending' => 1,
          'finished' => 4,
          _ => 2,
        };
        final page = call.intOr('page', 1);
        final result = await ExamApi.getTasks(page, taskListType: type);
        return pageData(
          items: [for (final task in result.items) _taskJson(task)],
          total: result.total,
          skip: (page - 1) * ExamApi.pageSize,
          max: ExamApi.pageSize,
        );
      },
    ),
    mcpTool(
      name: 'tb_exam_pending_count',
      title: '未完成测评数量',
      description: '返回待处理测评总数（与主页「未完成测评」卡片一致）。',
      category: '测评',
      readOnly: true,
      run: (call) async {
        final result = await ExamApi.getTasks(1, taskListType: 1);
        return {'count': result.total};
      },
    ),
    mcpTool(
      name: 'tb_exam_detail',
      title: '测评详情与题目',
      description: '获取测评详情（原始字段）并拍平 groups[].questions[]，返回每道题的 id 与原始字段。',
      category: '测评',
      readOnly: true,
      properties: {'examId': intProp('测评 id')},
      required: ['examId'],
      run: (call) async {
        final examId = call.requireInt('examId');
        final task = await ExamApi.getTask(examId);
        final questions = ExamApi.questionsOf(task);
        return {
          'examId': examId,
          'task': task,
          'questions': [
            for (final question in questions)
              {'id': question.id, ...question.raw},
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_exam_overview',
      title: '测评概览',
      description: '获取测评概览（总分/均分/最高最低、进度、学生成绩表）。',
      category: '测评',
      readOnly: true,
      properties: {'examId': intProp('测评 id')},
      required: ['examId'],
      run: (call) async {
        return await ExamApi.getOverview(call.requireInt('examId'));
      },
    ),
    mcpTool(
      name: 'tb_exam_analysis',
      title: '测评题目分析',
      description: '获取题目分析（分组递归、正确率、错误学生姓名）。',
      category: '测评',
      readOnly: true,
      properties: {'examId': intProp('测评 id')},
      required: ['examId'],
      run: (call) async {
        return await ExamApi.getQuestionAnalysis(call.requireInt('examId'));
      },
    ),
    mcpTool(
      name: 'tb_exam_question_html',
      title: '单题原始 HTML',
      description: '以当前登录身份获取官方单题页面 HTML（含解析），直接返回原始 HTML。',
      category: '测评',
      readOnly: true,
      properties: {
        'questionId': intProp('题目 id（qstId）'),
        'maxChars': intProp('最大字符数，0 表示不截断', defaultValue: 500000),
      },
      required: ['questionId'],
      run: (call) async {
        final html = await ExamApi.getQuestionHtml(
          call.requireInt('questionId'),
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
      name: 'tb_exam_question_view',
      title: '官方题目视图',
      description:
          '调用官方题目视图接口，返回 isInMistakeBook / path 等字段；related=true 时取关联题组。',
      category: '测评',
      readOnly: true,
      properties: {
        'examId': intProp('测评 id'),
        'questionId': intProp('题目 id'),
        'related': boolProp('是否取关联题组'),
      },
      required: ['examId', 'questionId'],
      run: (call) async {
        final items = await ExamMistakeApi.officialView(
          call.requireInt('examId'),
          call.requireInt('questionId'),
          related: call.boolOr('related'),
        );
        return {'count': items.length, 'items': items};
      },
    ),
    mcpTool(
      name: 'tb_exam_add_mistake',
      title: '加入官方错题本',
      description: '把测评题目加入官方错题本。stemShoot 是题干截图 URL（可先上传到 OSS 再传入）。',
      category: '测评',
      properties: {
        'examId': intProp('测评 id'),
        'questionId': intProp('题目 id'),
        'isRelatedGroup': boolProp('是否关联题组'),
        'stemShoot': strProp('题干截图 URL'),
      },
      required: ['examId', 'questionId', 'stemShoot'],
      run: (call) async {
        await ExamMistakeApi.addToMistakeBook(
          examId: call.requireInt('examId'),
          questionId: call.requireInt('questionId'),
          isRelatedGroup: call.boolOr('isRelatedGroup'),
          stemShoot: call.requireString('stemShoot'),
        );
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_exam_export_answers',
      title: '导出客观题答案 xlsx',
      description: '导出测评客观题答案表格（xlsx），保存到应用数据目录并返回路径。',
      category: '测评',
      properties: {'examId': intProp('测评 id'), 'name': strProp('输出文件名，省略自动生成')},
      required: ['examId'],
      run: (call) async {
        final examId = call.requireInt('examId');
        final bytes = await ExamMistakeApi.exportObjectiveAnswers(examId);
        final fileName = call.optString('name') ?? 'exam-$examId-answers.xlsx';
        final path = await saveExportFile(fileName: fileName, bytes: bytes);
        return {'ok': true, 'path': path, 'bytes': bytes.length};
      },
    ),
    mcpTool(
      name: 'tb_exam_open',
      title: '在 App 打开测评',
      description: '在 App 内打开测评详情页（用户可见）。',
      category: '测评',
      properties: {'examId': intProp('测评 id'), 'name': strProp('测评名称（用于标题）')},
      required: ['examId'],
      run: (call) {
        final examId = call.requireInt('examId');
        final name = call.optString('name') ?? '';
        final location = Uri(
          path: '/exam/$examId',
          queryParameters: name.isEmpty ? null : {'name': name},
        ).toString();
        McpNavigation.open(location);
        return {'ok': true, 'route': location};
      },
    ),
  ]);
}

Map<String, Object?> _taskJson(ExamTask task) => {
  ...task.raw,
  'examId': task.id,
  'name': task.name,
  'state': task.state,
  'taskState': task.taskState,
  'finished': task.finished,
  'subject': task.subject,
  'createTime': task.createTime,
};
