import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quiz.dart';

void main() {
  test('解析习题详情：选择题选项 / 正确答案 / 大题', () {
    final detail = QuizDetail.fromJson(<String, dynamic>{
      'quizId': 1,
      'groupId': 2651,
      'title': '11',
      'score': 12,
      'updateTime': '2026-11-29T01:33:12',
      'questions': <Map<String, dynamic>>[
        <String, dynamic>{
          'status': 0,
          'correct': false,
          'answerSubmited': '',
          'answerEx': '',
          'id': '639315126708191198',
          'questionType': 0,
          'content':
              '<p>1、下列物质不能用化合反应制得的是</p>'
              '<p><span data-type="option" data-label="A">A.FeCl<sub>2</sub></span>'
              '<span data-type="option" data-label="B">B.FeCl<sub>3</sub></span>'
              '<span data-type="option" data-label="C">C.Fe(OH)<sub>2</sub></span>'
              '<span data-type="option" data-label="D">D.Fe(OH)<sub>3</sub></span></p>',
          'answer': '["C"]',
          'analysis': '<p>A项……</p>',
          'extra': '{"options":["A","B","C","D"]}',
        },
        <String, dynamic>{
          'status': 1,
          'correct': true,
          'answerSubmited': '',
          'answerEx': 'http://example.com/answer.png',
          'id': '639314580327630742',
          'questionType': 2,
          'content': '<p>23、向FeI<sub>2</sub>溶液中通入Cl<sub>2</sub>的化学方程式</p>',
          'answer': '<p>2FeCl<sub>2</sub>+Cl<sub>2</sub>=2FeCl<sub>3</sub></p>',
          'analysis': '<p></p>',
          'extra': '{}',
        },
      ],
    });

    expect(detail.quizId, 1);
    expect(detail.groupId, 2651);
    expect(detail.total, 2);
    expect(detail.answeredCount, 1);
    expect(detail.correctCount, 1);
    expect(detail.score, 12);

    final choice = detail.questions.first;
    expect(choice.isChoice, isTrue);
    expect(choice.isEssay, isFalse);
    expect(choice.optionLabels, <String>['A', 'B', 'C', 'D']);
    expect(choice.correctChoices, <String>['C']);
    expect(choice.submittedChoices, isEmpty);

    final essay = detail.questions.last;
    expect(essay.isChoice, isFalse);
    expect(essay.isEssay, isTrue);
    expect(essay.answered, isTrue);
    expect(essay.correct, isTrue);
    expect(essay.answerEx, 'http://example.com/answer.png');
  });

  test('选择题已提交答案支持单字母 / 多字母 / JSON', () {
    QuizQuestion question(String submitted) => QuizQuestion(
      id: 'q',
      questionType: 0,
      content: '',
      answer: '["A","C"]',
      analysis: '',
      extra: '{"options":["A","B","C","D"]}',
      status: 1,
      correct: false,
      answerSubmited: submitted,
      answerEx: '',
    );

    expect(question('A').submittedChoices, <String>['A']);
    expect(question('AC').submittedChoices, <String>['A', 'C']);
    expect(question('A,C').submittedChoices, <String>['A', 'C']);
    expect(question('["A","C"]').submittedChoices, <String>['A', 'C']);
  });

  test('解析完成习题的逐题状态', () {
    final progress = QuizProgress.fromJson(<String, dynamic>{
      'quizId': 1,
      'groupId': 2651,
      'progress': 19,
      'questions': <Map<String, dynamic>>[
        <String, dynamic>{
          'questionId': '639315126708191198',
          'status': 1,
          'answer': 'A',
          'answerEx': '',
          'correct': false,
        },
        <String, dynamic>{
          'questionId': '639314580327630742',
          'status': 1,
          'answer': '',
          'answerEx': 'http://example.com/answer.png',
          'correct': true,
        },
      ],
    });

    expect(progress.progress, 19);
    expect(progress.questions, hasLength(2));
    expect(progress.questions.first.answer, 'A');
    expect(progress.questions.first.correct, isFalse);
    expect(progress.questions.last.answerEx, isNotEmpty);
    expect(progress.questions.last.correct, isTrue);
  });
}
