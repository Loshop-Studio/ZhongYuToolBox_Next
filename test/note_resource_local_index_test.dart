import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/models/note.dart';
import 'package:zhongyu_toolbox/data/models/note_resource_local_index.dart';

void main() {
  test('collects all seven API page indices after locating the note root', () {
    final resources = [
      for (var page = 0; page < 7; page++) ...[
        _resource(page, 'snapshot.bin'),
        _resource(page, 'screenshot.png'),
        _resource(page, 'data.mdb'),
      ],
    ];
    final index = NoteResourceLocalIndex.fromResources(
      resources.reversed,
      fileId: 'note-id',
    )!;

    expect(
      index.noteRelativePath,
      'storage/emulated/0/Android/data/com.friday.cloudsnote/userNote/30875/note/note-id',
    );
    expect(index.pageIndicesByVersion, {
      for (var page = 0; page < 7; page++) '${1000 + page}': page,
    });
    expect(index.toJson()['pages'], [
      for (var page = 0; page < 7; page++)
        {'versionId': '${1000 + page}', 'pageIndex': page},
    ]);
  });

  test('uses the resource id version and accepts Windows path separators', () {
    final original = _resource(5, 'snapshot.bin');
    final index = NoteResourceLocalIndex.fromResources([
      NoteResource(
        id: original.id.replaceAll('/', '\\'),
        md5: '',
        ossImageUrl: '',
        pageIndex: 5,
        resourceType: 1,
        pageName: 'some-other-name',
      ),
    ], fileId: 'note-id')!;

    expect(index.pageIndicesByVersion, {'1005': 5});
  });

  test('does not infer a native note path from unrelated or unsafe ids', () {
    expect(
      NoteResourceLocalIndex.fromResources([
        _resource(0, 'snapshot.bin'),
      ], fileId: 'other-note'),
      isNull,
    );
    expect(
      NoteResourceLocalIndex.fromResources([
        NoteResource(
          id: '/storage/../note/note-id/1000/snapshot.bin',
          md5: '',
          ossImageUrl: '',
          pageIndex: 0,
          resourceType: 1,
        ),
      ], fileId: 'note-id'),
      isNull,
    );
  });
}

NoteResource _resource(int page, String name) => NoteResource(
  id: '/storage/emulated/0/Android/data/com.friday.cloudsnote/userNote/30875/note/note-id/${1000 + page}/page-id/$name',
  md5: '',
  ossImageUrl: '',
  pageIndex: page,
  resourceType: 1,
);
