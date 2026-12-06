import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/api/exam_api.dart';
import 'package:zhongyu_toolbox/data/models/exam_paper_answers.dart';

List<int> _docx(String paragraphsXml) {
  final xml =
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:body>$paragraphsXml</w:body></w:document>';
  final bytes = utf8.encode(xml);
  final archive = Archive();
  archive.addFile(ArchiveFile('word/document.xml', bytes.length, bytes));
  return ZipEncoder().encode(archive)!;
}

String _p(String text) => '<w:p><w:r><w:t>$text</w:t></w:r></w:p>';

void main() {
  group('ExamPaperAnswers.parseDocx', () {
    test('按题号抽【答案】', () {
      final bytes = _docx(
        _p('1. 第一题') +
            _p('【答案】D') +
            _p('2、第二题') +
            _p('【答案】AC') +
            _p('3. 判断题') +
            _p('【答案】×'),
      );
      final answers = ExamPaperAnswers.parseDocx(bytes);
      expect(answers[1], 'D');
      expect(answers[2], 'AC');
      expect(answers[3], '×');
    });

    test('不是 docx 时返回空表', () {
      expect(ExamPaperAnswers.parseDocx(utf8.encode('not a zip')), isEmpty);
    });
  });

  group('ExamApi.answersFromDoc', () {
    Map<String, dynamic> detail(List<String> options) => {
      'qstFlows': [
        {
          'uuid': 'u1',
          'number': 1,
          'options': options,
        },
      ],
    };

    test('单选 / 多选：字母映射回选项', () {
      expect(
        ExamApi.answersFromDoc(detail(['A', 'B', 'C', 'D']), 'D').single.answers,
        ['D'],
      );
      expect(
        ExamApi.answersFromDoc(
          detail(['A', 'B', 'C', 'D']),
          'AC',
        ).single.answers.toSet(),
        {'A', 'C'},
      );
    });

    test('判断题：对/错映射回 √ / ×', () {
      expect(
        ExamApi.answersFromDoc(detail(['√', '×']), '×').single.answers,
        ['×'],
      );
      expect(
        ExamApi.answersFromDoc(detail(['√', '×']), '对').single.answers,
        ['√'],
      );
    });

    test('无 options 的题不参与', () {
      expect(ExamApi.answersFromDoc(detail(<String>[]), 'A'), isEmpty);
    });
  });
}
