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
