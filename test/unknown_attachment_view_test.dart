import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/study/lesson_viewer_page.dart';

void main() {
  testWidgets('未知格式显示文件信息与下载按钮', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LessonViewerPage(
          kind: 'file',
          url: 'https://example.com/files/report.docx',
          name: 'report.docx',
        ),
      ),
    );

    expect(find.text('report.docx'), findsWidgets);
    expect(find.text('DOCX'), findsOneWidget);
    expect(find.text('下载文件'), findsOneWidget);
    expect(find.byIcon(Icons.download_outlined), findsWidgets);
  });
}
