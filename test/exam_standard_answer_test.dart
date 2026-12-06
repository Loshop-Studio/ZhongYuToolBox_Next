import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/api/exam_api.dart';

void main() {
  group('ExamApi.standardAnswerLabel 标准答案', () {
    test('选择题取 examComments，而不是我的作答', () {
      final detail = {
        'answerList': [
          {
            'number': 1,
            'examAnswers': ['C'],
            'examComments': ['A'],
            'revisingAnswers': ['A'],
            'revisingComments': ['A'],
          },
        ],
      };
      expect(ExamApi.standardAnswerLabel(detail), 'A');
    });

    test('判断题返回 √ / ×', () {
      expect(
        ExamApi.standardAnswerLabel({
          'answerList': [
            {
              'examAnswers': ['√'],
              'examComments': ['√'],
            },
          ],
        }),
        '√',
      );
    });

    test('多选拼成顿号串', () {
      expect(
        ExamApi.standardAnswerLabel({
          'answerList': [
            {
              'examComments': ['A', 'C', 'D'],
            },
          ],
        }),
        'A、C、D',
      );
    });

    test('examComments 缺失时退回 revisingComments', () {
      expect(
        ExamApi.standardAnswerLabel({
          'answerList': [
            {
              'examComments': <String>[],
              'revisingComments': ['B'],
            },
          ],
        }),
        'B',
      );
    });

    test('解答题的批改图 / 文案不作为标准答案', () {
      expect(
        ExamApi.standardAnswerLabel({
          'answerList': [
            {
              'examComments': ['corrected'],
            },
          ],
        }),
        isNull,
      );
      expect(ExamApi.standardAnswerLabel({'answerList': []}), isNull);
      expect(ExamApi.standardAnswerLabel(const {}), isNull);
    });
  });
}
