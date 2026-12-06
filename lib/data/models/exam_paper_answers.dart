import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// 从导出试卷（docx）里抽「题号 → 标准答案」。
///
/// `Test/ExportWordAsync?showAnswer=true` 导出的文档里，每题后跟一行
/// `【答案】D`（多选可能是 `【答案】AC`，判断题是 `√` / `×`）。
/// 题号取 `1.` `2、` 这种段落开头的数字，按出现顺序归属到答案行。
class ExamPaperAnswers {
  ExamPaperAnswers._();

  static final RegExp _questionRe = RegExp(r'^\s*(\d{1,3})\s*[.、．]');
  static final RegExp _answerRe = RegExp(r'【答案】\s*([A-H√×对错]+)');

  /// 返回题号 → 答案文本（如 `3: 'D'`、`9: 'AC'`、`4: '×'`）。
  static Map<int, String> parseDocx(List<int> bytes) {
    try {
      return _parse(bytes);
    } catch (_) {
      // 不是合法 docx（下载失败、返回了 HTML 等）就当没有答案
      return const {};
    }
  }

  static Map<int, String> _parse(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    ArchiveFile? document;
    for (final file in archive.files) {
      if (file.name == 'word/document.xml') {
        document = file;
        break;
      }
    }
    final content = document?.content;
    if (content == null) return const {};
    final xml = XmlDocument.parse(
      utf8.decode(content as List<int>, allowMalformed: true),
    );

    final result = <int, String>{};
    var current = 0;
    for (final paragraph in xml.findAllElements('w:p')) {
      final buffer = StringBuffer();
      for (final text in paragraph.findAllElements('w:t')) {
        buffer.write(text.innerText);
      }
      final line = buffer.toString();
      if (line.trim().isEmpty) continue;
      final question = _questionRe.firstMatch(line);
      if (question != null) {
        current = int.parse(question.group(1)!);
      }
      final answer = _answerRe.firstMatch(line);
      if (answer != null && current > 0) {
        result[current] = answer.group(1)!.trim();
      }
    }
    return result;
  }
}
