import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/mistake_review.dart';

void main() {
  test('解析复习主页（含 *xxx* 粗体标记）', () {
    final home = ReviewHome.fromJson({
      'recommendCount': 21,
      'shouldDefaultReviewTab': true,
      'recommend': {
        'mode': 1,
        'name': '推荐练习',
        'description': '按记忆节奏推荐今天该练的题',
        'count': 21,
        'canPractice': true,
      },
      'needStrengthen': {
        'mode': 2,
        'name': '待加强',
        'description': '推荐练习中做错或需要重点复习的题',
        'count': 20,
        'canPractice': true,
      },
      'consolidating': {
        'mode': 3,
        'name': '巩固中',
        'description': '正在按复习计划巩固的题',
        'count': 1,
        'canPractice': true,
      },
      'mastered': {
        'mode': 4,
        'name': '已掌握',
        'description': '已完成常规复习，可自由抽查',
        'count': 0,
        'canPractice': false,
      },
      'performance': {
        'summaryText': '近7天你复习了 *1* 题，今天继续推荐练习，保持复习节奏',
        'newMistakeCount': 2,
        'practiceQuestionCount': 1,
        'practiceDayCount': 1,
        'consolidatingItemCount': 1,
        'masteredItemCount': 0,
        'continuousReviewDays': 0,
      },
    });

    expect(home.recommendCount, 21);
    expect(home.shouldDefaultReviewTab, isTrue);
    expect(home.recommend.canStart, isTrue);
    expect(home.mastered.canStart, isFalse);
    expect(home.poolModes.map((e) => e.mode), [2, 3, 4]);
    expect(home.performance.summaryText, contains('*1*'));
    expect(home.performance.newMistakeCount, 2);
  });

  test('解析客观题复习题与进度', () {
    final question = ReviewQuestion.fromJson({
      'sessionId': 14265,
      'mode': 1,
      'itemId': 1444957,
      'isRelatedQstGroup': false,
      'title': null,
      'source': '2027届高三物理补充作业13',
      'examName': '2027届高三物理补充作业13',
      'number': '7',
      'topicId': 7,
      'topicName': '物理',
      'hasStem': true,
      'stemShoot': 'http://example.com/stem.png',
      'questionDetail': {
        'questionId': 2551872,
        'itemType': 1,
        'qstPath': '/Question/View/2551872',
        'answerInfos': [],
      },
      'questionDetails': [],
      'totalCount': 21,
      'submittedCount': 0,
      'remainingCount': 21,
      'currentRoundSubmittedCount': 0,
      'currentRoundRemainingCount': 5,
      'isCurrentRoundCompleted': false,
      'isAllCompleted': false,
      'summary': {
        'totalCount': 21,
        'submittedCount': 0,
        'rightCount': 0,
        'wrongCount': 0,
        'promotedCount': 0,
        'masteredCount': 0,
      },
    });

    expect(question.itemId, 1444957);
    expect(question.isCustom, isFalse);
    expect(question.displayTitle, '2027届高三物理补充作业13');
    expect(question.totalCount, 21);
    expect(question.currentRoundRemainingCount, 5);
    expect(question.summary.submittedCount, 0);
    expect(question.questionDetail?['qstPath'], '/Question/View/2551872');
  });

  test('解析自定义错题', () {
    final question = ReviewQuestion.fromJson({
      'sessionId': 14267,
      'mode': 2,
      'itemId': 1420227,
      'source': null,
      'title': '1',
      'questionDetail': {
        'itemType': 0,
        'questionId': 0,
        'extraStems': ['http://example.com/a.jpg'],
        'answerInfos': [
          {
            'number': 1,
            'examAnswers': ['http://example.com/b.jpg'],
          },
        ],
      },
      'totalCount': 20,
      'summary': {'totalCount': 20, 'submittedCount': 10, 'rightCount': 10},
    });

    expect(question.isCustom, isTrue);
    expect(question.displayTitle, '1');
    expect(question.summary.submittedCount, 10);
  });

  test('解析提交结果与结束汇总', () {
    final submit = ReviewSubmitResult.fromJson({
      'reviewRecordId': 1,
      'itemId': 2,
      'isCorrect': true,
      'isPromoted': true,
      'enteredMastered': false,
      'isCurrentRoundCompleted': true,
      'isAllCompleted': false,
      'summary': {
        'totalCount': 20,
        'submittedCount': 10,
        'rightCount': 10,
        'wrongCount': 0,
        'promotedCount': 10,
      },
    });
    expect(submit.isCorrect, isTrue);
    expect(submit.isPromoted, isTrue);
    expect(submit.isCurrentRoundCompleted, isTrue);
    expect(submit.summary.promotedCount, 10);

    final finish = ReviewFinishResult.fromJson({
      'sessionId': 14267,
      'showSummary': true,
      'summary': {
        'totalCount': 20,
        'submittedCount': 15,
        'rightCount': 15,
        'wrongCount': 0,
        'promotedCount': 15,
        'masteredCount': 0,
      },
    });
    expect(finish.showSummary, isTrue);
    expect(finish.summary.submittedCount, 15);
  });
}
