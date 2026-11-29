import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/core/config/app_config.dart';
import 'package:zhongyu_toolbox/data/models/teacher_share.dart';
import 'package:zhongyu_toolbox/features/study/teacher_share_page.dart';

TeacherShareFile _file({
  required int type,
  String fileUrl = '',
  String fileName = 'file',
  String updateTime = '2025-01-01 00:00:00',
}) {
  return TeacherShareFile.fromJson({
    'fileId': 'id-$type-$fileName',
    'fileName': fileName,
    'fileUrl': fileUrl,
    'parentId': '0',
    'ownerId': 30946,
    'ownerName': '王坤',
    'shareTime': '2025-03-18 08:29:29',
    'type': type,
    'updateTime': updateTime,
  });
}

void main() {
  group('ShareFileKind', () {
    test('映射官方 FileType 的全部取值', () {
      const expected = {
        0: ShareFileKind.folder,
        1: ShareFileKind.note,
        2: ShareFileKind.page,
        3: ShareFileKind.ppt,
        4: ShareFileKind.word,
        5: ShareFileKind.pdf,
        6: ShareFileKind.text,
        7: ShareFileKind.picture,
        8: ShareFileKind.video,
        9: ShareFileKind.audio,
        10: ShareFileKind.excel,
        11: ShareFileKind.microClass,
        12: ShareFileKind.newNote,
      };
      expected.forEach((code, kind) {
        expect(ShareFileKind.fromCode(code), kind, reason: 'type=$code');
      });
      expect(ShareFileKind.fromCode(99), ShareFileKind.unknown);
    });

    test('三类内容归类：云笔记 / 微课 / 源文件', () {
      expect(ShareFileKind.newNote.isCloudNote, isTrue);
      expect(ShareFileKind.note.isCloudNote, isTrue);
      expect(ShareFileKind.page.isCloudNote, isTrue);
      expect(ShareFileKind.microClass.isMicroClass, isTrue);
      expect(ShareFileKind.pdf.isSourceFile, isTrue);
      expect(ShareFileKind.folder.isSourceFile, isFalse);
      expect(ShareFileKind.folder.isCloudNote, isFalse);
    });
  });

  group('TeacherShareFile', () {
    test('文件夹没有下载地址，识别为 folder', () {
      final folder = _file(type: 0, fileName: '新建文件夹');
      expect(folder.isFolder, isTrue);
      expect(folder.absoluteUrl, isEmpty);
      expect(folder.convertedPdfUrl, isNull);
      expect(folder.subtitle, '文件夹');
    });

    test('相对 OSS 键补上 friday-note 域名', () {
      final file = _file(
        type: 3,
        fileName: '8.1法治国家.pptx',
        fileUrl:
            'cloudnote/notes/sxz/30946/9221f131038f11f0859e6510ca1713b7.pptx',
      );
      expect(file.absoluteUrl, startsWith(AppConfig.ossBase));
      expect(file.absoluteUrl, endsWith('.pptx'));
      expect(file.extension, 'pptx');
      expect(file.isOffice, isTrue);
    });

    test('office 文件的同名 PDF 与微课封面地址', () {
      final docx = _file(
        type: 4,
        fileName: '九年级政治重点问题2025.1.docx',
        fileUrl:
            'http://sxz.alicdn.zykj.org/note_v2/res/30946/20250106/abc.docx',
      );
      expect(
        docx.convertedPdfUrl,
        'http://sxz.alicdn.zykj.org/note_v2/res/30946/20250106/abc.pdf',
      );

      final microClass = _file(
        type: 11,
        fileName: '1',
        fileUrl: 'http://ezy-sxz.oss-cn-hangzhou.aliyuncs.com/a/b/c.zip',
      );
      expect(microClass.kind, ShareFileKind.microClass);
      expect(microClass.packageCoverUrl, endsWith('/a/b/c.jpg'));
    });
  });

  group('sortTeacherShareFiles', () {
    test('文件夹在前，其余按更新时间倒序', () {
      final files = [
        _file(type: 5, fileName: 'a.pdf', updateTime: '2024-01-01 00:00:00'),
        _file(type: 0, fileName: 'folder'),
        _file(type: 3, fileName: 'b.pptx', updateTime: '2026-03-18 08:28:38'),
        _file(type: 4, fileName: 'c.docx', updateTime: '2025-02-26 10:34:42'),
      ];
      final sorted = sortTeacherShareFiles(files);
      expect(sorted.map((e) => e.fileName).toList(), [
        'folder',
        'b.pptx',
        'c.docx',
        'a.pdf',
      ]);
    });
  });
}
