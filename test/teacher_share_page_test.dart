import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/teacher_share.dart';
import 'package:zhongyu_toolbox/features/study/teacher_share_page.dart';

const _teacher = TeacherShareTeacher(
  teacherId: 30946,
  teacherName: '王坤',
  updateTime: '2025-03-18 08:29:43',
);

final _folder = TeacherShareFile.fromJson({
  'fileId': 'folder-1',
  'fileName': '资料文件夹',
  'fileUrl': '',
  'parentId': '0',
  'ownerId': 30946,
  'ownerName': '王坤',
  'shareTime': '2025-03-18 08:29:40',
  'type': 0,
  'updateTime': '2025-03-18 08:29:40',
});

final _pdf = TeacherShareFile.fromJson({
  'fileId': 'pdf-1',
  'fileName': '8.1法治国家.pdf',
  'fileUrl': 'http://sxz.alicdn.zykj.org/note_v2/res/30946/20250318/a.pdf',
  'parentId': '0',
  'ownerId': 30946,
  'ownerName': '王坤',
  'shareTime': '2025-03-18 08:29:29',
  'type': 5,
  'updateTime': '2025-03-18 08:28:38',
});

final _note = TeacherShareFile.fromJson({
  'fileId': 'note-1',
  'fileName': '新建笔记',
  'fileUrl': 'http://ezy-sxz.oss-cn-hangzhou.aliyuncs.com/note_v2/res/30946/',
  'parentId': 'folder-1',
  'ownerId': 30946,
  'ownerName': '王坤',
  'shareTime': '2025-03-18 08:29:30',
  'type': 12,
  'updateTime': '2025-03-18 08:28:38',
});

class _FakeSource extends TeacherShareDataSource {
  const _FakeSource();

  @override
  Future<List<TeacherShareTeacher>> teachers() async => const [_teacher];

  @override
  Future<({int totalCount, List<TeacherShareFile> files})> all() async =>
      (totalCount: 3, files: [_folder, _pdf]);

  @override
  Future<({int totalCount, List<TeacherShareFile> files})> byTeacher(
    int teacherId,
  ) async => (totalCount: 2, files: [_folder, _pdf]);

  @override
  Future<({int totalCount, List<TeacherShareFile> files})> children({
    required String parentId,
    required int ownerId,
  }) async => (totalCount: 1, files: [_note]);

  @override
  Future<List<TeacherShareFile>> search(String keyword) async => [_pdf];
}

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(home: TeacherSharePage(dataSource: _FakeSource())),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('老师列表 → 老师内容 → 文件夹逐层进入，返回键逐层退回', (tester) async {
    await _pump(tester);

    expect(find.text('教师分享'), findsOneWidget);
    expect(find.text('王坤'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    await tester.tap(find.text('王坤'));
    await tester.pumpAndSettle();

    // 进入老师后标题变成老师名，列表里文件夹在前。
    expect(find.text('8.1法治国家.pdf'), findsOneWidget);
    expect(find.text('资料文件夹'), findsOneWidget);

    await tester.tap(find.text('资料文件夹'));
    await tester.pumpAndSettle();
    expect(find.text('新建笔记'), findsOneWidget);

    // AppBar 返回：先回到老师内容根目录。
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('8.1法治国家.pdf'), findsOneWidget);

    // 再返回一次回到老师列表。
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('王坤'), findsOneWidget);
  });

  testWidgets('切到「全部内容」显示总份数与来源标记', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('全部内容'));
    await tester.pumpAndSettle();

    expect(find.text('3'), findsOneWidget);
    expect(find.text('份分享'), findsOneWidget);
    expect(find.textContaining('王坤 ·'), findsWidgets);
  });

  testWidgets('搜索分享内容', (tester) async {
    await _pump(tester);

    await tester.tap(find.byTooltip('搜索分享内容'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '法治');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('8.1法治国家.pdf'), findsOneWidget);
    expect(find.text('搜索结果'), findsOneWidget);
  });
}
