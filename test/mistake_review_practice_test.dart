import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/theme/app_theme.dart';
import 'package:zhongyu_toolbox/data/models/mistake_review.dart';
import 'package:zhongyu_toolbox/features/assessment/mistake_review_practice.dart';

Map<String, dynamic> _questionJson({
  required int itemId,
  required int submitted,
  required int right,
  required int wrong,
}) => {
  'sessionId': 14267,
  'mode': 1,
  'itemId': itemId,
  'isRelatedQstGroup': false,
  'title': null,
  'source': '测试作业',
  'examName': '测试作业',
  'number': '3',
  'topicId': 5,
  'topicName': '数学',
  'hasStem': false,
  'stemShoot': '',
  'questionDetail': {
    'itemType': 0,
    'extraStems': <String>[],
    'pictureNote': <String>[],
    'note': '',
    'qstPath': '',
    'questionId': 0,
    'answerInfos': <Map<String, dynamic>>[],
    'microClassToQuestionList': <Map<String, dynamic>>[],
    'microClassToStudentList': <Map<String, dynamic>>[],
  },
  'questionDetails': <Map<String, dynamic>>[],
  'totalCount': 3,
  'submittedCount': submitted,
  'remainingCount': 3 - submitted,
  'currentRoundSubmittedCount': submitted,
  'currentRoundRemainingCount': 3 - submitted,
  'isCurrentRoundCompleted': false,
  'isAllCompleted': false,
  'hasMoreAvailableAfterBatch': false,
  'canContinue': false,
  'message': null,
  'summary': {
    'totalCount': 3,
    'submittedCount': submitted,
    'rightCount': right,
    'wrongCount': wrong,
    'promotedCount': right,
    'masteredCount': 0,
    'hasPromoted': right > 0,
    'hasMastered': false,
  },
};

void main() {
  testWidgets('答对后提交并进入下一题，结束练习展示汇总', (tester) async {
    var loadCount = 0;
    bool? submittedCorrect;

    final page = MistakeReviewPracticePage(
      sessionId: 14267,
      mode: 1,
      modeName: '推荐练习',
      questionLoader: (sessionId, continueNextRound) async {
        loadCount++;
        return ReviewQuestion.fromJson(
          loadCount == 1
              ? _questionJson(itemId: 101, submitted: 0, right: 0, wrong: 0)
              : _questionJson(itemId: 102, submitted: 1, right: 1, wrong: 0),
        );
      },
      submitter:
          ({
            required int sessionId,
            required int itemId,
            required bool isCorrect,
          }) async {
            submittedCorrect = isCorrect;
            return ReviewSubmitResult.fromJson({
              'reviewRecordId': 1,
              'itemId': itemId,
              'isCorrect': isCorrect,
              'isPromoted': true,
              'isAllCompleted': false,
              'isCurrentRoundCompleted': false,
              'summary': {
                'totalCount': 3,
                'submittedCount': 1,
                'rightCount': 1,
                'wrongCount': 0,
                'promotedCount': 1,
                'masteredCount': 0,
              },
            });
          },
      finisher: (sessionId) async => ReviewFinishResult.fromJson({
        'sessionId': sessionId,
        'showSummary': true,
        'summary': {
          'totalCount': 3,
          'submittedCount': 1,
          'rightCount': 1,
          'wrongCount': 0,
          'promotedCount': 1,
          'masteredCount': 0,
        },
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => page)),
                child: const Text('打开练习'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开练习'));
    await tester.pumpAndSettle();

    expect(find.text('推荐练习'), findsOneWidget);
    expect(find.text('答对了'), findsOneWidget);

    await tester.tap(find.text('答对了'));
    await tester.pumpAndSettle();

    expect(submittedCorrect, isTrue);
    expect(loadCount, 2);
    expect(find.text('答对了'), findsOneWidget);

    await tester.tap(find.text('结束练习'));
    await tester.pumpAndSettle();
    expect(find.text('结束练习？'), findsOneWidget);
    await tester.tap(find.text('结束'));
    await tester.pumpAndSettle();

    expect(find.text('练习已结束'), findsOneWidget);
    expect(find.text('答对'), findsOneWidget);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(find.text('打开练习'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
