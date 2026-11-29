import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/note.dart';
import 'package:zhongyu_toolbox/features/resources/note_export_service.dart';

NoteResource _resource({
  required int pageIndex,
  required int type,
  required String url,
}) => NoteResource(
  id: '/page/$pageIndex/$url',
  md5: '',
  ossImageUrl: url,
  pageIndex: pageIndex,
  resourceType: type,
);

void main() {
  test('image zip entries are flat and page-numbered', () {
    final resources = <NoteResource>[
      _resource(
        pageIndex: 0,
        type: 2,
        url: 'https://cdn.example/note/0/screenshot.png',
      ),
      _resource(
        pageIndex: 0,
        type: 0,
        url: 'https://cdn.example/note/0/res/image/a.jpg',
      ),
      _resource(
        pageIndex: 0,
        type: 0,
        url: 'https://cdn.example/note/0/res/image/b.webp?v=2',
      ),
      _resource(
        pageIndex: 0,
        type: 1,
        url: 'https://cdn.example/note/0/page_mdb/data.mdb',
      ),
      _resource(
        pageIndex: 2,
        type: 2,
        url: 'https://cdn.example/note/2/screenshot',
      ),
    ];

    final entries = NoteExportService.imageEntries(resources);
    expect(entries.map((entry) => entry.name).toList(), <String>[
      '第1页_缩略图.png',
      '第1页_图片1.jpg',
      '第1页_图片2.webp',
      '第3页_缩略图.png',
    ]);
    expect(entries[2].resource.resourceType, 0);
    expect(entries[3].resource.pageIndex, 2);
  });
}
