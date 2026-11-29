import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/local_board_store.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('zy_board_store');
    LocalBoardStore.debugRoot = temp;
  });

  tearDown(() async {
    LocalBoardStore.debugRoot = null;
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('saves, lists, reads and deletes answer ZIPs', () async {
    final store = LocalBoardStore.instance;
    final bytes = Uint8List.fromList(List<int>.generate(4096, (i) => i % 251));
    final saved = await store.save(bytes, sessionId: '1191113');

    expect(saved.sessionId, '1191113');
    expect(saved.bytes, 4096);
    expect(saved.name, startsWith('qa_1191113_'));
    expect(saved.name, endsWith('.zip'));
    expect(await File(saved.path).exists(), isTrue);

    final listed = await store.list(sessionId: '1191113');
    expect(listed, hasLength(1));
    expect(listed.single.path, saved.path);
    expect(listed.single.displayName, isNotEmpty);

    final read = await store.read(listed.single);
    expect(read, orderedEquals(bytes));

    expect(await store.list(sessionId: '9999999'), isEmpty);

    await store.delete(listed.single);
    expect(await File(saved.path).exists(), isFalse);
    expect(await store.list(sessionId: '1191113'), isEmpty);
  });

  test('two saves keep distinct timestamps', () async {
    final store = LocalBoardStore.instance;
    final first = await store.save(Uint8List(16), sessionId: '42');
    final second = await store.save(Uint8List(16), sessionId: '42');
    expect(first.path, isNot(second.path));
    expect(await store.list(sessionId: '42'), hasLength(2));
  });
}
