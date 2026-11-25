import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/note.dart';
import 'package:zhongyu_toolbox/features/resources/note_renderer.dart';

void main() {
  test('includes every API pageIndex even when only board files exist', () {
    final resources = [
      for (var pageIndex = 0; pageIndex < 7; pageIndex++)
        NoteResource(
          id: '/note/page-$pageIndex/snapshot.bin',
          md5: '',
          ossImageUrl: '',
          pageIndex: pageIndex,
          resourceType: 1,
        ),
    ];

    final pages = groupNotePages(resources);

    expect(pages, hasLength(7));
    expect(pages.map((page) => page.pageNumber), [1, 2, 3, 4, 5, 6, 7]);
    expect(pages.every((page) => page.hasBoardData), isTrue);
    expect(pages.every((page) => !page.isEmpty), isTrue);
  });
}
