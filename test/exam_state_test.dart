import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/exam.dart';
import 'package:zhongyu_toolbox/features/assessment/assessment_page.dart';

void main() {
  group('ExamTask 状态字段', () {
    test('examState 0/1/2 分别对应进行中 / 已结束 / 作废', () {
      final doing = ExamTask.fromJson({
        'examTaskId': 1,
        'examName': '进行中',
        'examState': ExamState.doing,
        'taskState': TaskState.toCorrect,
      });
      expect(doing.isQuashed, isFalse);
      expect(doing.finished, isFalse);
      expect(doing.taskState, TaskState.toCorrect);

      final done = ExamTask.fromJson({
        'examTaskId': 2,
        'examName': '已结束',
        'examState': ExamState.done,
        'taskState': TaskState.done,
      });
      expect(done.finished, isTrue);
      expect(done.isQuashed, isFalse);
      expect(done.taskState, TaskState.done);

      final quash = ExamTask.fromJson({
        'examTaskId': 3,
        'examName': '作废',
        'examState': ExamState.quash,
      });
      expect(quash.isQuashed, isTrue);
      expect(quash.finished, isFalse);
    });

    test('缺 examState / taskState 时兜底为 0 / -1', () {
      final task = ExamTask.fromJson({'examTaskId': 4, 'examName': '缺字段'});
      expect(task.state, ExamState.doing);
      expect(task.isQuashed, isFalse);
      expect(task.taskState, TaskState.handling);
    });
  });

  testWidgets('作废测评（examState=2）不出现在列表里', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final tasks = <ExamTask>[
      ExamTask(
        id: 1,
        name: '正常测评',
        state: ExamState.done,
        raw: const <String, dynamic>{'taskState': TaskState.done},
      ),
      ExamTask(
        id: 2,
        name: '已作废测评',
        state: ExamState.quash,
        raw: const <String, dynamic>{'taskState': TaskState.toDo},
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: AssessmentPage(
          tasksLoader: (page, listType) async =>
              (items: List<ExamTask>.of(tasks), total: 2, fetched: 2),
          detailBuilder: (task) => Center(child: Text('exam-${task.id}')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('正常测评'), findsOneWidget);
    expect(find.text('已作废测评'), findsNothing);
  });

  group('「待订正」角标', () {
    Future<void> pumpTasks(WidgetTester tester, List<ExamTask> tasks) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: AssessmentPage(
            tasksLoader: (page, listType) async =>
                (items: List<ExamTask>.of(tasks), total: tasks.length, fetched: tasks.length),
            detailBuilder: (task) => Center(child: Text('exam-${task.id}')),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('taskState=3（待订正）显示角标', (tester) async {
      await pumpTasks(tester, [
        ExamTask(
          id: 1,
          name: '要订正的作业',
          state: ExamState.doing,
          raw: const <String, dynamic>{'taskState': TaskState.toCorrect},
        ),
      ]);
      expect(find.text('待订正'), findsOneWidget);
    });

    testWidgets('taskState=6（已完成）不显示角标', (tester) async {
      await pumpTasks(tester, [
        ExamTask(
          id: 1,
          name: '已完成作业',
          state: ExamState.doing,
          raw: const <String, dynamic>{'taskState': TaskState.done},
        ),
      ]);
      expect(find.text('待订正'), findsNothing);
    });

    testWidgets('examState=1 时按已完成算，不显示角标', (tester) async {
      await pumpTasks(tester, [
        ExamTask(
          id: 1,
          name: '测评已结束',
          state: ExamState.done,
          raw: const <String, dynamic>{'taskState': TaskState.toCorrect},
        ),
      ]);
      expect(find.text('待订正'), findsNothing);
    });
  });
}
