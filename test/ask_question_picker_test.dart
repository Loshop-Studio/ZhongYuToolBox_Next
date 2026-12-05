import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';
import 'package:zhongyu_toolbox/features/qa/ask_question_picker.dart';

const _courses = <QuoraCourse>[
  QuoraCourse(id: '8872', title: '高一（21）班语文', allowQuora: true, state: 1),
  QuoraCourse(id: '8893', title: '高一（21）班数学', allowQuora: true, state: 1),
  QuoraCourse(id: '13933', title: '高三信息技术', allowQuora: true, state: 2),
  QuoraCourse(id: '9999', title: '未开启问答的课程', allowQuora: false, state: 1),
];

Future<void> _pumpHost(
  WidgetTester tester,
  Size size,
  ValueNotifier<AskQuestionSelection?> result, {
  List<QuoraCourse> courses = _courses,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result.value = await showAskQuestionPicker(
                context,
                loadCourses: () async => courses,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// 复刻 AppShell 的移动端结构：分支 Navigator 在 Scaffold body 内，
/// 底部 tab（NavigationBar）在 body 之外。
Future<void> _pumpShellHost(
  WidgetTester tester,
  Size size,
  ValueNotifier<AskQuestionSelection?> result, {
  List<QuoraCourse> courses = _courses,
  double bottomInset = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (bottomInset > 0) {
    tester.view.padding = FakeViewPadding(bottom: bottomInset);
    tester.view.viewPadding = FakeViewPadding(bottom: bottomInset);
  }
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result.value = await showAskQuestionPicker(
                      context,
                      loadCourses: () async => courses,
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: 4,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.folder), label: '资源'),
            NavigationDestination(icon: Icon(Icons.assignment), label: '测评'),
            NavigationDestination(icon: Icon(Icons.home), label: '主页'),
            NavigationDestination(icon: Icon(Icons.menu_book), label: '学习'),
            NavigationDestination(icon: Icon(Icons.forum), label: '问答'),
          ],
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  test('QuoraCourse parses numeric ids and enforces the askable rule', () {
    final course = QuoraCourse.fromJson({
      'id': 8872,
      'title': '高一（21）班语文',
      'allowQuora': true,
      'state': 1,
    });
    expect(course.id, '8872');
    expect(course.canAsk, isTrue);

    expect(
      QuoraCourse.fromJson({'id': '1', 'allowQuora': true, 'state': 2}).canAsk,
      isFalse,
    );
    expect(
      QuoraCourse.fromJson({'id': '1', 'allowQuora': false, 'state': 1}).canAsk,
      isFalse,
    );
  });

  testWidgets('desktop dialog shows only askable course titles', (
    tester,
  ) async {
    final result = ValueNotifier<AskQuestionSelection?>(null);
    await _pumpHost(tester, const Size(1200, 820), result);

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('高一（21）班语文'), findsOneWidget);
    expect(find.text('高一（21）班数学'), findsOneWidget);
    expect(find.text('高三信息技术'), findsNothing);
    expect(find.text('未开启问答的课程'), findsNothing);

    await tester.tap(find.text('高一（21）班数学'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '第三题第（2）问');
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();

    expect(result.value, isNotNull);
    expect(result.value!.course.id, '8893');
    expect(result.value!.summary, '第三题第（2）问');
    result.dispose();
  });

  testWidgets('phone opens a bottom sheet and returns the selection', (
    tester,
  ) async {
    final result = ValueNotifier<AskQuestionSelection?>(null);
    await _pumpHost(tester, const Size(390, 844), result);

    expect(find.byType(Dialog), findsNothing);
    expect(find.text('选择提问课程'), findsOneWidget);
    expect(find.text('高三信息技术'), findsNothing);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();

    expect(result.value, isNotNull);
    expect(result.value!.course.id, '8872');
    expect(result.value!.summary, isEmpty);
    result.dispose();
  });

  testWidgets('手机端抽屉从屏幕底部开始并盖住底部 tab', (tester) async {
    final result = ValueNotifier<AskQuestionSelection?>(null);
    await _pumpShellHost(tester, const Size(390, 844), result);

    // 抽屉在根 Navigator 上弹出，尺寸按整屏算而不是 body 区域。
    final sheetRect = tester.getRect(find.byType(BottomSheet));
    final navRect = tester.getRect(find.byType(NavigationBar));
    expect(sheetRect.bottom, moreOrLessEquals(844));
    expect(sheetRect.top, lessThan(navRect.top));

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    result.dispose();
  });

  testWidgets('带手势条时抽屉仍到底、操作按钮让出安全区', (tester) async {
    final result = ValueNotifier<AskQuestionSelection?>(null);
    await _pumpShellHost(
      tester,
      const Size(390, 844),
      result,
      bottomInset: 34,
    );

    expect(
      tester.getRect(find.byType(BottomSheet)).bottom,
      moreOrLessEquals(844),
    );
    expect(tester.getRect(find.text('取消')).bottom, lessThanOrEqualTo(844 - 34));
    result.dispose();
  });

  testWidgets('tablet also gets the desktop dialog', (tester) async {
    final result = ValueNotifier<AskQuestionSelection?>(null);
    await _pumpHost(tester, const Size(768, 1024), result);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('高一（21）班语文'), findsOneWidget);
    result.dispose();
  });

  testWidgets('empty course list disables the next step', (tester) async {
    final result = ValueNotifier<AskQuestionSelection?>(null);
    await _pumpHost(
      tester,
      const Size(1200, 820),
      result,
      courses: const <QuoraCourse>[],
    );

    expect(find.text('暂无可提问的课程'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '下一步'),
    );
    expect(button.onPressed, isNull);
    expect(result.value, isNull);
    result.dispose();
  });
}
