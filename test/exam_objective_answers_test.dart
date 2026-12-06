import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/api/exam_api.dart';

Map<String, dynamic> _detail({
  required List<Map<String, dynamic>> flows,
  List<Map<String, dynamic>> answers = const [],
}) => {'qstFlows': flows, 'answerList': answers};

void main() {
  group('ExamApi.objectiveAnswers 客观题标准答案', () {
    test('单选 / 多选：按选项字母返回', () {
      final detail = _detail(
        flows: [
          {
            'uuid': 'u1',
            'number': 1,
            'options': ['A', 'B', 'C', 'D'],
          },
          {
            'uuid': 'u2',
            'number': 2,
            'options': ['A', 'B', 'C', 'D'],
          },
        ],
        answers: [
          {'uuid': 'u1', 'examAnswers': ['C'], 'examComments': ['A']},
          {
            'uuid': 'u2',
            'examAnswers': ['B'],
            'examComments': ['A', 'C', 'D'],
          },
        ],
      );
      final result = ExamApi.objectiveAnswers(detail);
      expect(result.map((e) => e.uuid).toList(), ['u1', 'u2']);
      expect(result.map((e) => e.answers).toList(), [
        ['A'],
        ['A', 'C', 'D'],
      ]);
    });

    test('判断题：提交原始选项文案 √ / ×', () {
      final detail = _detail(
        flows: [
          {
            'uuid': 'u1',
            'number': 1,
            'options': ['√', '×'],
          },
        ],
        answers: [
          {'uuid': 'u1', 'examAnswers': ['×'], 'examComments': ['√']},
        ],
      );
      final result = ExamApi.objectiveAnswers(detail);
      expect(result.single.answers, ['√']);
    });

    test('填空题 / 解答题（无 options）不参与', () {
      final detail = _detail(
        flows: [
          {'uuid': 'u1', 'number': 1, 'options': null},
          {'uuid': 'u2', 'number': 2, 'options': <String>[]},
        ],
        answers: [
          {'uuid': 'u1', 'examComments': ['A']},
        ],
      );
      expect(ExamApi.objectiveAnswers(detail), isEmpty);
    });

    test('批改文案不是选项时跳过（如 corrected）', () {
      final detail = _detail(
        flows: [
          {
            'uuid': 'u1',
            'number': 1,
            'options': ['A', 'B'],
          },
        ],
        answers: [
          {'uuid': 'u1', 'examComments': ['corrected']},
        ],
      );
      expect(ExamApi.objectiveAnswers(detail), isEmpty);
    });

    test('解答题带 subQuestions 时用子题 uuid', () {
      final detail = _detail(
        flows: [
          {
            'uuid': 'f1',
            'number': 1,
            'options': ['A', 'B'],
            'subQuestions': [
              {'uuid': 's1'},
            ],
          },
        ],
        answers: [
          {'uuid': 'f1', 'examComments': ['B']},
        ],
      );
      expect(ExamApi.objectiveAnswers(detail).single.uuid, 's1');
    });

    test('paperAnswers：答卷接口的标准答案按 questionId 归组', () {
      final paper = {
        'groupDetails': [
          {
            'questionDetails': [
              {
                'questionId': 11,
                'standardAnswers': [
                  {'uuid': 'u1', 'answers': ['B']},
                ],
              },
              {'questionId': 12, 'standardAnswers': <Map<String, dynamic>>[]},
            ],
          },
        ],
      };
      final map = ExamApi.paperAnswers(paper);
      expect(map.keys, [11]);
      expect(map[11]!.single.uuid, 'u1');
      expect(map[11]!.single.answers, ['B']);
    });
  });
}
