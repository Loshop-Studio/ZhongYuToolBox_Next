import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/storage/session_manager.dart';
import 'core/plugins/runtime/plugin_runtime_page.dart';
import 'features/about/about_page.dart';
import 'features/about/feedback_page.dart';
import 'features/assessment/assessment_page.dart';
import 'features/assessment/exam_detail_page.dart';
import 'features/assessment/mistake_pages.dart';
import 'features/assessment/mistake_v2_page.dart';
import 'features/assessment/question_page.dart';
import 'features/auth/add_account_page.dart';
import 'features/auth/login_page.dart';
import 'features/dev/develop_page.dart';
import 'features/download/app_downloads_page.dart';
import 'features/home/change_password_page.dart';
import 'features/home/home_page.dart';
import 'features/home/announcement_detail_page.dart';
import 'features/home/message_center_page.dart';
import 'features/home/screenshot_assistant/screenshot_assistant_page.dart';
import 'features/linspirer/linspirer_page.dart';
import 'features/mcp/mcp_page.dart';
import 'features/net_read/net_read_page.dart';
import 'features/oobe/oobe_agreement.dart';
import 'features/oobe/oobe_page.dart';
import 'features/oobe/oobe_store.dart';
import 'features/qa/qa_detail_page.dart';
import 'features/qa/qa_image_search_page.dart';
import 'features/qa/qa_page.dart';
import 'features/questionnaire/questionnaire_page.dart';
import '../data/models/quora.dart';
import '../data/models/quiz.dart';
import 'features/note_editor/note_editor_page.dart';
import 'features/resources/pdf_import_page.dart';
import 'features/resources/cloud_note_local_preview_page.dart';
import 'features/resources/note_detail_page.dart';
import 'features/resources/resources_page.dart';
import 'features/settings/account_management_page.dart';
import 'features/settings/display_personalization_page.dart';
import 'features/settings/settings_page.dart';
import 'features/settings/plugin_manager_page.dart';
import 'features/settings/proxy_settings_page.dart';
import 'features/settings/webview_settings_page.dart';
import 'features/shell/app_shell.dart';
import 'features/study/article_page.dart';
import 'features/study/article_comments_page.dart';
import 'features/study/audio_player_page.dart';
import 'features/study/column_pages_page.dart';
import 'features/study/course_choosing_page.dart';
import 'features/study/favorite_pages_page.dart';
import 'features/study/lesson_pages.dart';
import 'features/study/lesson_viewer_page.dart';
import 'features/study/lesson_web_page.dart';
import 'features/study/quiz_controller.dart';
import 'features/study/quiz_page.dart';
import 'features/study/video_player_page.dart';
import 'features/study/pdf_viewer_page.dart';
import 'features/study/pptx_viewer_page.dart';
import 'features/study/study_page.dart';
import 'features/study/teacher_share_micro_class_page.dart';
import 'features/study/teacher_share_note_page.dart';
import 'features/study/teacher_share_page.dart';
import 'features/study/web_viewer_page.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

int _intParam(String? value) => int.tryParse(value ?? '') ?? 0;

/// 引导门禁：没走完 OOBE 时，任何页面都送回 `/oobe`。
///
/// 两个例外：
/// - `/oobe` 本身（含 `/oobe/agreement`），否则会无限重定向；
/// - `/add-account`，第 4 步要跳出去添加账号。
///
/// 抽成纯函数方便单测，不依赖全局状态。
String? resolveOobeRedirect({
  required String path,
  required bool needsOobe,
}) {
  if (!needsOobe) return null;
  if (path == OobePage.route || path.startsWith('${OobePage.route}/')) {
    return null;
  }
  if (path == '/add-account' || path.startsWith('/add-account/')) return null;
  return OobePage.route;
}

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/home',
  refreshListenable: Listenable.merge([
    SessionManager.instance,
    OobeStore.instance,
  ]),
  redirect: (context, state) {
    final loggedIn = SessionManager.instance.isLoggedIn;
    final path = state.matchedLocation;

    // 1) 先把首次引导走完（协议优先于登录）。
    final oobeRedirect = resolveOobeRedirect(
      path: path,
      needsOobe: OobeStore.instance.needsOobe,
    );
    if (oobeRedirect != null) return oobeRedirect;

    // 2) 再看登录态。
    // 登录页同时是「切换账号」入口，登录态下也要能进入
    final isAuthRoute =
        path == '/login' ||
        path.startsWith('/add-account') ||
        path == OobePage.route ||
        path.startsWith('${OobePage.route}/');
    // 登录页有「设置」入口；代理配错导致登录不上时，也要能进去改回来。
    final isSettingsRoute =
        path == '/settings' || path.startsWith('/settings/');
    if (!loggedIn && !isAuthRoute && !isSettingsRoute) return '/login';
    return null;
  },
  routes: [
    GoRoute(path: '/', redirect: (_, __) => '/home'),
    GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
    GoRoute(
      path: OobePage.route,
      builder: (_, state) => OobePage(
        replay: state.uri.queryParameters['replay'] == '1',
      ),
    ),
    GoRoute(
      path: AgreementPage.route,
      builder: (_, __) => const AgreementPage(),
    ),
    GoRoute(
      path: '/add-account',
      builder: (_, __) => const AddAccountSchoolPage(),
    ),
    GoRoute(
      path: '/add-account/credential',
      builder: (_, state) => AddAccountCredentialPage(
        schoolCode: state.uri.queryParameters['code'] ?? '',
        schoolName: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          AppShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/resources',
              builder: (_, state) => ResourcesPage(
                initialTab: state.uri.queryParameters['tab'] == 'gallery'
                    ? 1
                    : 0,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/assessment',
              builder: (_, __) => const AssessmentPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/home', builder: (_, __) => const HomePage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/study', builder: (_, __) => const StudyPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/qa', builder: (_, __) => const QaPage())],
        ),
      ],
    ),
    GoRoute(
      path: '/note/:fileId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => NoteDetailPage(
        fileId: state.pathParameters['fileId'] ?? '',
        fileName: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/cloud-note-local',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => CloudNoteLocalPreviewPage(
        path: state.uri.queryParameters['path'] ?? '',
      ),
    ),
    GoRoute(
      path: '/note-editor',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => NoteEditorPage(
        notePath: state.uri.queryParameters['path'],
        noteName: state.uri.queryParameters['name'],
        parentId: state.uri.queryParameters['parentId'] ?? '0',
        initialFileId: state.uri.queryParameters['fileId'],
      ),
    ),
    GoRoute(
      path: '/pdf-import',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => PdfImportPage(
        parentId: state.uri.queryParameters['parentId'] ?? '0',
        parentName: state.uri.queryParameters['name'] ?? '根目录',
      ),
    ),
    GoRoute(
      path: '/note-search',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const NoteSearchPage(),
    ),
    GoRoute(
      path: '/note-recycle',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const NoteRecyclePage(),
    ),
    GoRoute(
      path: '/exam/:taskId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => ExamDetailPage(
        taskId: _intParam(state.pathParameters['taskId']),
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/question/:qstId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => QuestionPage(
        qstId: _intParam(state.pathParameters['qstId']),
        index: _intParam(state.uri.queryParameters['index']),
      ),
    ),
    GoRoute(
      path: '/mistake/item/:itemId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) =>
          MistakeDetailPage(itemId: state.pathParameters['itemId'] ?? ''),
    ),
    GoRoute(
      path: '/mistake-v2/item/:itemId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => MistakeV2DetailPage(
        itemId: state.pathParameters['itemId'] ?? '',
        custom: state.uri.queryParameters['custom'] == 'true',
        fallbackStem: state.uri.queryParameters['stem'] ?? '',
        topicId: _intParam(state.uri.queryParameters['topic']),
        title: state.uri.queryParameters['title'],
      ),
    ),
    GoRoute(
      path: '/mistake',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const MistakeBookEntryPage(),
    ),
    GoRoute(
      path: '/mistake/:bookId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => MistakeItemsPage(
        bookId: state.pathParameters['bookId'] ?? '',
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/favorites/:catalogId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => FavoritePagesPage(
        catalogId: _intParam(state.pathParameters['catalogId']),
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/column/:colId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => ColumnPagesPage(
        colId: _intParam(state.pathParameters['colId']),
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/teacher-share',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, _) => const TeacherSharePage(),
    ),
    GoRoute(
      path: '/teacher-share/note',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => TeacherShareNotePage(
        fileId: state.uri.queryParameters['fileId'] ?? '',
        ownerId: _intParam(state.uri.queryParameters['ownerId']),
        fileName: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/teacher-share/micro',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => TeacherShareMicroClassPage(
        url: state.uri.queryParameters['url'] ?? '',
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/article/:pageId/comments',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => ArticleCommentsPage(
        pageId: _intParam(state.pathParameters['pageId']),
      ),
    ),
    GoRoute(
      path: '/article/:pageId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => ArticlePage(
        pageId: _intParam(state.pathParameters['pageId']),
        colId: _intParam(state.uri.queryParameters['colId']),
        colName: state.uri.queryParameters['colName'] ?? '',
      ),
    ),
    GoRoute(
      path: '/messages',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const MessageCenterPage(),
    ),
    GoRoute(
      path: '/change-password',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const ChangePasswordPage(),
    ),
    GoRoute(
      path: '/announcement',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => AnnouncementDetailPage(
        noticeId: _intParam(state.uri.queryParameters['noticeId']),
        messageId: state.uri.queryParameters['messageId'] ?? '',
        title: state.uri.queryParameters['title'] ?? '',
      ),
    ),
    GoRoute(
      path: '/lesson/viewer',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => LessonViewerPage(
        kind: state.uri.queryParameters['kind'] ?? 'file',
        url: state.uri.queryParameters['url'] ?? '',
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/course',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const CourseChoosingPage(),
    ),
    GoRoute(
      path: '/file/pdf',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => PdfViewerPage(
        url: state.uri.queryParameters['url'] ?? '',
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/file/pptx',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => PptxViewerPage(
        url: state.uri.queryParameters['url'] ?? '',
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/file/web',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => WebViewerPage(
        url: state.uri.queryParameters['url'] ?? '',
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/linspirer',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const LinspirerPage(),
    ),
    GoRoute(
      path: '/net-read',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const NetReadPage(),
    ),
    GoRoute(
      path: '/questionnaire',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, _) => const QuestionnairePage(),
    ),
    GoRoute(
      path: '/lesson',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const LessonCoursesPage(),
    ),
    GoRoute(
      path: '/lesson/video',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => VideoPlayerPage(
        url: state.uri.queryParameters['url'] ?? '',
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/lesson/audio',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => AudioPlayerPage(
        url: state.uri.queryParameters['url'] ?? '',
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/lesson/quiz',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) {
        final extra = state.extra;
        return QuizPage(
          courseId: _intParam(state.uri.queryParameters['courseId']),
          catalogId: _intParam(state.uri.queryParameters['catalogId']),
          groupId: _intParam(state.uri.queryParameters['groupId']),
          initialMode: state.uri.queryParameters['mode'] == 'view'
              ? QuizMode.review
              : QuizMode.practice,
          statistic: state.uri.queryParameters['statistic'] == '1',
          onCompleted: extra is ValueChanged<QuizCompletion> ? extra : null,
        );
      },
    ),
    GoRoute(
      path: '/lesson/:courseId/:catalogId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => LessonWebPage(
        courseId: _intParam(state.pathParameters['courseId']),
        catalogId: state.pathParameters['catalogId'] ?? '',
        title: state.uri.queryParameters['title'] ?? '',
      ),
    ),
    GoRoute(
      path: '/lesson/:courseId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => LessonCatalogPage(
        courseId: _intParam(state.pathParameters['courseId']),
        title: state.uri.queryParameters['title'] ?? '',
        // 公开课程从列表进入时先预览（verify=false），已订阅课程默认校验。
        initialVerify: state.uri.queryParameters['verify'] != 'false',
      ),
    ),
    GoRoute(
      path: '/qa/image-search',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) {
        final sessions = state.extra is List<QuoraSession>
            ? state.extra as List<QuoraSession>
            : const <QuoraSession>[];
        return QaImageSearchPage(sessions: sessions);
      },
    ),
    GoRoute(
      path: '/qa/:sessionId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) {
        final extra = state.extra is QaDetailExtra
            ? state.extra as QaDetailExtra
            : null;
        final collectParam = state.uri.queryParameters['isCollect'] ?? '';
        final showCollectParam = state.uri.queryParameters['showCollect'] ?? '';
        return QaDetailPage(
          sessionId: state.pathParameters['sessionId'] ?? '',
          askUserPhoto: state.uri.queryParameters['askUserPhoto'] ?? '',
          initialCollected:
              extra?.isCollect == true ||
              collectParam == '1' ||
              collectParam == 'true',
          showCollect: showCollectParam == '1' || showCollectParam == 'true',
          onCollectChanged: extra?.onCollectChanged,
        );
      },
    ),
    GoRoute(
      path: '/settings',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const SettingsPage(),
    ),
    GoRoute(
      path: '/mcp',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const McpPage(),
    ),
    GoRoute(
      path: '/settings/accounts',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const AccountManagementPage(),
    ),
    GoRoute(
      path: '/settings/webview',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const WebViewSettingsPage(),
    ),
    GoRoute(
      path: '/settings/display',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const DisplayPersonalizationPage(),
    ),
    GoRoute(
      path: '/settings/proxy',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const ProxySettingsPage(),
    ),
    GoRoute(
      path: '/plugins',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const PluginManagerPage(),
    ),
    GoRoute(
      path: '/plugin/:pluginId/:pageId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => PluginRuntimePage(
        pluginId: state.pathParameters['pluginId'] ?? '',
        pageId: state.pathParameters['pageId'] ?? '',
        pageContext: state.extra is Map
            ? Map<String, dynamic>.from(state.extra! as Map)
            : const <String, dynamic>{},
      ),
    ),
    GoRoute(
      path: '/downloads',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const AppDownloadsPage(),
    ),
    GoRoute(
      path: '/screenshot-assistant',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const ScreenshotAssistantPage(),
    ),
    GoRoute(
      path: '/about',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const AboutPage(),
    ),
    GoRoute(
      path: '/feedback',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const FeedbackPage(),
    ),
    GoRoute(
      path: '/dev',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const DevelopPage(),
    ),
  ],
);
