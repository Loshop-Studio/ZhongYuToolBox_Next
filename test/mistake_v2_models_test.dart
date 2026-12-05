import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/mistake_review.dart';
import 'package:zhongyu_toolbox/data/models/mistake_v2.dart';

void main() {
  test('source 和 title 同时存在时，错题列表显示 title', () {
    final item = MistakeItemV2.fromJson({
      'id': '1',
      'source': '高三化学一轮复习作业2',
      'title': '选择题+错误测试',
      'topicName': '化学',
      'stemShoot': '',
      'creationTime': '2026-12-05 11:03:37',
    });
    expect(item.displayTitle, '选择题+错误测试');
  });

  test('只有 source 或只有 title 时正常回退', () {
    final onlySource = MistakeItemV2.fromJson({
      'id': '2',
      'source': '2027届高三物理补充作业13',
      'title': null,
    });
    expect(onlySource.displayTitle, '2027届高三物理补充作业13');

    final onlyTitle = MistakeItemV2.fromJson({
      'id': '3',
      'source': null,
      'title': '自定义问题测试',
    });
    expect(onlyTitle.displayTitle, '自定义问题测试');
  });

  test('复习题同样优先显示 title', () {
    final question = ReviewQuestion.fromJson({
      'itemId': 1,
      'source': '作业来源',
      'title': '题目标题',
      'summary': <String, dynamic>{},
    });
    expect(question.displayTitle, '题目标题');
  });
}
