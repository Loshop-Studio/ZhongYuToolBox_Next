import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/data/api/note_api.dart';
import 'package:zhongyu_toolbox/data/models/note.dart';

/// The note preview shows pages as soon as their screenshot and snapshot are
/// cached; the rest of the page data must not block that first paint.
void main() {
  NoteResource resource(String path, {required int pageIndex, int type = 1}) =>
      NoteResource(
        id:
            '/storage/emulated/0/Android/data/com.friday.cloudsnote/userNote/'
            '30875/note/abc/$path',
        md5: 'md5-$path',
        ossImageUrl: 'https://example.test/$path',
        pageIndex: pageIndex,
        resourceType: type,
      );

  test('prioritizes screenshots, then snapshots, then page data', () {
    final data = resource('page_mdb/data.mdb', pageIndex: 0);
    final lock = resource('page_mdb/lock.mdb', pageIndex: 0);
    final image = resource('res/image/picture.png', pageIndex: 0, type: 0);
    final snapshot = resource('page/snapshot.bin', pageIndex: 0);
    final screenshot = resource('page/screenshot.png', pageIndex: 0, type: 2);

    expect(noteResourceSyncPriority(screenshot), 0);
    expect(noteResourceSyncPriority(snapshot), 1);
    expect(noteResourceSyncPriority(data), 2);
    expect(noteResourceSyncPriority(lock), 3);
    expect(noteResourceSyncPriority(image), 4);

    final sorted = sortNoteResourcesForSync([
      image,
      lock,
      data,
      snapshot,
      screenshot,
    ]);
    expect(sorted, [screenshot, snapshot, data, lock, image]);
  });

  test('orders each priority group by page index', () {
    final page0Screenshot = resource(
      '0/page/screenshot.png',
      pageIndex: 0,
      type: 2,
    );
    final page1Screenshot = resource(
      '1/page/screenshot.png',
      pageIndex: 1,
      type: 2,
    );
    final page0Snapshot = resource('0/page/snapshot.bin', pageIndex: 0);
    final page1Snapshot = resource('1/page/snapshot.bin', pageIndex: 1);

    final sorted = sortNoteResourcesForSync([
      page1Snapshot,
      page1Screenshot,
      page0Snapshot,
      page0Screenshot,
    ]);
    expect(sorted, [
      page0Screenshot,
      page1Screenshot,
      page0Snapshot,
      page1Snapshot,
    ]);
  });

  test('keeps unrelated resources last', () {
    final unknown = resource('page/header.bin', pageIndex: 0);
    final snapshot = resource('page/snapshot.bin', pageIndex: 0);

    expect(noteResourceSyncPriority(unknown), 5);
    expect(sortNoteResourcesForSync([unknown, snapshot]), [snapshot, unknown]);
  });
}
