import '../../mcp/mcp_registry.dart';
import '../../mcp/mcp_navigation.dart';
import '../../mcp/mcp_tool.dart';
import '../../mcp/mcp_tool_utils.dart';
import '../../../data/api/lesson_api.dart';
import '../../../data/models/lesson.dart';
import '../../../data/models/quiz.dart';

/// 优客畅学（课程 / 章节 / 习题）工具。
void registerLessonTools(McpToolRegistry registry) {
  registry.registerAll([
    mcpTool(
      name: 'tb_lesson_courses',
      title: '我的课程',
      description: '列出在学课程；kind=public 时列出公开课程（按页）。',
      category: '优客畅学',
      readOnly: true,
      properties: {
        'kind': strProp(
          '课程类型：learning 在学 / public 公开',
          enumValues: ['learning', 'public'],
          defaultValue: 'learning',
        ),
        'page': intProp('公开课程页码，从 1 开始', defaultValue: 1, minimum: 1),
      },
      run: (call) async {
        final kind = call.stringOr('kind', 'learning');
        final courses = kind == 'public'
            ? await LessonApi.getChannelCourses(call.intOr('page', 1))
            : await LessonApi.getLearningCourses();
        return {
          'kind': kind,
          'count': courses.length,
          'items': [for (final course in courses) _courseJson(course)],
        };
      },
    ),
    mcpTool(
      name: 'tb_lesson_detail',
      title: '课程详情与目录',
      description: '获取课程详情与章节目录。isVerify=false 用于未订阅公开课程的预览。',
      category: '优客畅学',
      readOnly: true,
      properties: {
        'courseId': intProp('课程 id'),
        'isVerify': boolProp('是否校验学习权限（默认 true）', defaultValue: true),
      },
      required: ['courseId'],
      run: (call) async {
        final detail = await LessonApi.getCourseDetail(
          call.requireInt('courseId'),
          isVerify: call.boolOr('isVerify', fallback: true),
        );
        return _courseDetailJson(detail);
      },
    ),
    mcpTool(
      name: 'tb_lesson_subscribe',
      title: '订阅课程',
      description: '订阅公开课程（订阅后才能进入章节学习）。',
      category: '优客畅学',
      properties: {'courseId': intProp('课程 id')},
      required: ['courseId'],
      run: (call) async {
        final courseId = call.requireInt('courseId');
        await LessonApi.learnCourse(courseId);
        return {'ok': true, 'courseId': courseId};
      },
    ),
    mcpTool(
      name: 'tb_lesson_unsubscribe',
      title: '取消订阅课程',
      description: '取消订阅课程（绑定老师统一管理的课程服务端会拒绝）。',
      category: '优客畅学',
      destructive: true,
      properties: {'courseId': intProp('课程 id')},
      required: ['courseId'],
      run: (call) async {
        final courseId = call.requireInt('courseId');
        await LessonApi.unlearnCourse(courseId);
        return {'ok': true, 'courseId': courseId};
      },
    ),
    mcpTool(
      name: 'tb_lesson_content',
      title: '章节内容 HTML',
      description: '读取章节内容 HTML（原始字符串，含附件/习题占位）。',
      category: '优客畅学',
      readOnly: true,
      properties: {
        'courseId': intProp('课程 id'),
        'catalogId': strProp('章节 catalogId'),
        'maxChars': intProp('最大字符数，0 表示不截断', defaultValue: 500000),
      },
      required: ['courseId', 'catalogId'],
      run: (call) async {
        final html = await LessonApi.readContent(
          call.requireString('catalogId'),
          call.requireInt('courseId'),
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
      name: 'tb_lesson_quiz_start',
      title: '开始/继续习题',
      description: '开始或继续一组习题（未做完时从第一道未答题继续）。',
      category: '优客畅学',
      readOnly: true,
      properties: {
        'courseId': intProp('课程 id'),
        'catalogId': intProp('章节 catalogId（数字）'),
        'groupId': intProp('习题组 id'),
      },
      required: ['courseId', 'catalogId', 'groupId'],
      run: (call) async {
        final detail = await LessonApi.startQuiz(
          courseId: call.requireInt('courseId'),
          catalogId: call.requireInt('catalogId'),
          groupId: call.requireInt('groupId'),
        );
        return _quizDetailJson(detail);
      },
    ),
    mcpTool(
      name: 'tb_lesson_quiz_show',
      title: '查看已完成习题',
      description: '查看已完成的习题（含每题作答、正确答案与解析）。',
      category: '优客畅学',
      readOnly: true,
      properties: {
        'courseId': intProp('课程 id'),
        'catalogId': intProp('章节 catalogId（数字）'),
        'groupId': intProp('习题组 id'),
      },
      required: ['courseId', 'catalogId', 'groupId'],
      run: (call) async {
        final detail = await LessonApi.showQuiz(
          courseId: call.requireInt('courseId'),
          catalogId: call.requireInt('catalogId'),
          groupId: call.requireInt('groupId'),
        );
        return _quizDetailJson(detail);
      },
    ),
    mcpTool(
      name: 'tb_lesson_quiz_answer',
      title: '提交单题作答',
      description:
          '提交一道题的作答。选择题传 answer（如 "C"），大题传 answerEx（画板图片 URL）；'
          'correct 由客户端判定 / 大题自评。',
      category: '优客畅学',
      properties: {
        'quizId': intProp('习题 id'),
        'groupId': intProp('习题组 id'),
        'questionId': strProp('题目 id'),
        'correct': boolProp('是否判定正确'),
        'answer': strProp('选择题答案（可多选，如 "AC"）'),
        'answerEx': strProp('大题作答图片 URL'),
      },
      required: ['quizId', 'groupId', 'questionId', 'correct'],
      run: (call) async {
        await LessonApi.updateQuiz(
          quizId: call.requireInt('quizId'),
          groupId: call.requireInt('groupId'),
          questionId: call.requireString('questionId'),
          correct: call.boolOr('correct'),
          answer: call.optString('answer'),
          answerEx: call.optString('answerEx'),
        );
        return {'ok': true};
      },
    ),
    mcpTool(
      name: 'tb_lesson_quiz_complete',
      title: '完成习题',
      description: '完成一组习题并返回完成度与每题最终状态。',
      category: '优客畅学',
      properties: {
        'courseId': intProp('课程 id'),
        'catalogId': intProp('章节 catalogId（数字）'),
        'groupId': intProp('习题组 id'),
        'quizId': intProp('习题 id'),
      },
      required: ['courseId', 'catalogId', 'groupId', 'quizId'],
      run: (call) async {
        final progress = await LessonApi.completeQuiz(
          courseId: call.requireInt('courseId'),
          catalogId: call.requireInt('catalogId'),
          groupId: call.requireInt('groupId'),
          quizId: call.requireInt('quizId'),
        );
        return {
          'quizId': progress.quizId,
          'groupId': progress.groupId,
          'progress': progress.progress,
          'questions': [
            for (final item in progress.questions)
              {
                'questionId': item.questionId,
                'status': item.status,
                'correct': item.correct,
                'answer': item.answer,
                'answerEx': item.answerEx,
              },
          ],
        };
      },
    ),
    mcpTool(
      name: 'tb_lesson_open',
      title: '在 App 打开课程/章节',
      description: '在 App 内打开优客畅学课程目录或章节页（用户可见，可继续用 webview_* 读取）。',
      category: '优客畅学',
      properties: {
        'courseId': intProp('课程 id'),
        'catalogId': strProp('章节 catalogId；省略打开课程目录'),
        'title': strProp('标题（可选）'),
        'verify': boolProp('课程目录是否校验订阅权限', defaultValue: true),
      },
      required: ['courseId'],
      run: (call) {
        final courseId = call.requireInt('courseId');
        final catalogId = call.optString('catalogId');
        final title = call.optString('title');
        final String location;
        if (catalogId != null) {
          location = Uri(
            path: '/lesson/$courseId/$catalogId',
            queryParameters: title == null ? null : {'title': title},
          ).toString();
        } else {
          location = Uri(
            path: '/lesson/$courseId',
            queryParameters: {
              if (title != null) 'title': title,
              if (!call.boolOr('verify', fallback: true)) 'verify': 'false',
            },
          ).toString();
        }
        McpNavigation.open(location);
        return {'ok': true, 'route': location};
      },
    ),
  ]);
}

Map<String, Object?> _courseJson(LessonCourse course) => {
  'id': course.id,
  'title': course.title,
  'cover': course.cover,
  'progress': course.progress,
  'subjectName': course.subjectName,
  'status': course.status,
  'userName': course.userName,
  'levelName': course.levelName,
  'gradeName': course.gradeName,
  'isPublic': course.isPublic,
  'learning': course.learning,
  'likes': course.likes,
};

Map<String, Object?> _courseDetailJson(LessonCourseDetail detail) => {
  'id': detail.id,
  'title': detail.title,
  'cover': detail.cover,
  'userName': detail.userName,
  'description': detail.description,
  'subjectName': detail.subjectName,
  'levelName': detail.levelName,
  'gradeName': detail.gradeName,
  'progress': detail.progress,
  'learning': detail.learning,
  'likes': detail.likes,
  'status': detail.status,
  'isPublic': detail.isPublic,
  'isLearning': detail.isLearning,
  'isSupervised': detail.isSupervised,
  'isSuperviser': detail.isSuperviser,
  'locked': detail.locked,
  'catalogs': [for (final catalog in detail.catalogs) _catalogJson(catalog)],
};

Map<String, Object?> _catalogJson(LessonCatalog catalog) => {
  'id': catalog.id,
  'title': catalog.title,
  'isLeaf': catalog.isLeaf,
  if (catalog.children.isNotEmpty)
    'children': [for (final child in catalog.children) _catalogJson(child)],
};

Map<String, Object?> _quizDetailJson(QuizDetail detail) => {
  'quizId': detail.quizId,
  'groupId': detail.groupId,
  'title': detail.title,
  'score': detail.score,
  'updateTime': detail.updateTime,
  'total': detail.total,
  'answeredCount': detail.answeredCount,
  'correctCount': detail.correctCount,
  'questions': [
    for (final question in detail.questions)
      {
        'id': question.id,
        'questionType': question.questionType,
        'kind': question.isChoice ? 'choice' : 'essay',
        'content': question.content,
        'answer': question.answer,
        'analysis': question.analysis,
        'extra': question.extra,
        'status': question.status,
        'correct': question.correct,
        'answerSubmited': question.answerSubmited,
        'answerEx': question.answerEx,
        'optionLabels': question.optionLabels,
        'correctChoices': question.correctChoices,
        'submittedChoices': question.submittedChoices,
      },
  ],
};
