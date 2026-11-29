import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/quora.dart';

QuoraCatalog _catalog(String id, String name, int sort) =>
    QuoraCatalog(id: id, name: name, sort: sort);

void main() {
  test('系统分类置顶，自定义分类按 sort 升序', () {
    final ordered = [
      _catalog('97189', '空名', 4),
      _catalog('0', '讨论中', 0),
      _catalog('89502', '其他同学', 1),
      _catalog('-1', '已归档', 0),
      _catalog('136205', '⍤⃝*', 3),
      _catalog('90059', '废话', 2),
    ].orderedForDisplay();

    expect(ordered.map((catalog) => catalog.name).toList(), [
      '讨论中',
      '已归档',
      '其他同学',
      '废话',
      '⍤⃝*',
      '空名',
    ]);
  });

  test('sort 相同时保持接口返回顺序', () {
    final ordered = [
      _catalog('3', 'C', 1),
      _catalog('1', 'A', 1),
      _catalog('2', 'B', 1),
    ].orderedForDisplay();

    expect(ordered.map((catalog) => catalog.name).toList(), ['C', 'A', 'B']);
  });

  test('withContinuousSort 只重排自定义分类且从 1 开始', () {
    final next = [
      _catalog('0', '讨论中', 0),
      _catalog('-1', '已归档', 0),
      _catalog('90059', '废话', 7),
      _catalog('89502', '其他同学', 3),
    ].withContinuousSort();

    expect(next.map((catalog) => catalog.sort).toList(), [0, 0, 1, 2]);
    expect(next.map((catalog) => catalog.name).toList(), [
      '讨论中',
      '已归档',
      '废话',
      '其他同学',
    ]);
  });

  test('isSystem 以 sort == 0 判定，id 转 int 供接口使用', () {
    expect(_catalog('0', '讨论中', 0).isSystem, isTrue);
    expect(_catalog('-1', '已归档', 0).isSystem, isTrue);
    expect(_catalog('89502', '其他同学', 1).isSystem, isFalse);
    expect(_catalog('89502', '其他同学', 1).numericId, 89502);
    expect(_catalog('x', '坏 id', 1).numericId, 0);
  });

  test('空名字展示为未命名', () {
    expect(_catalog('97189', '   ', 2).displayName, '未命名');
    expect(_catalog('97189', '废话', 2).displayName, '废话');
  });
}
