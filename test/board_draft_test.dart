import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zy_board_renderer/board_renderer.dart';
import 'package:zy_board_renderer/src/codec/board_file.dart';
import 'package:zy_board_renderer/src/codec/generated/board/Command.pb.dart'
    as cmd;
import 'package:zy_board_renderer/src/codec/generated/board/enums/CommandEnum.pbenum.dart'
    as cmd_enum;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('draft exports a static answer ZIP that reads back', (
    tester,
  ) async {
    final draft = BoardDraft(size: const Size(800, 600));
    draft.add(
      const BoardStroke(
        points: [Offset(100, 100), Offset(200, 140), Offset(300, 100)],
        argb: 0xff000000,
        width: 6,
        eventTimes: [1000, 1016, 1032],
      ),
    );
    draft.add(
      const BoardStroke(
        points: [Offset(100, 300), Offset(180, 380), Offset(320, 360)],
        argb: 0xffe53935,
        width: 12,
        eventTimes: [2000, 2024, 2048],
      ),
    );

    final bytes = await tester.runAsync(() => draft.buildZip(crop: false));
    expect(bytes, isNotNull);
    final archive = BoardArchive.open('answer.zip', bytes!);
    expect(archive.current, isA<BlackboardPage>());
    expect(archive.current.size, const Size(800, 600));
    expect(archive.current.background, -1);
    expect(archive.current.strokes, hasLength(2));
    expect(archive.current.strokes.first.argb, 0xff000000.toSigned(32));
    expect(archive.current.strokes.first.width, 6);
    expect(archive.current.strokes.last.argb, 0xffe53935.toSigned(32));
    expect(archive.current.strokes.last.points, hasLength(3));
    expect(archive.has('page_router.bin'), isTrue);
    expect(bytes.length, greaterThan(1000));

    final names = ZipDecoder()
        .decodeBytes(bytes)
        .files
        .where((f) => f.isFile)
        .map((f) => f.name)
        .toList();
    expect(names.where((n) => n.endsWith('/screenshot.png')), hasLength(1));
    expect(names.where((n) => n.endsWith('_touch.bin')), hasLength(2));
    expect(names.where((n) => n.endsWith('_command.bin')), hasLength(3));
    // A static answer has no audio track, so the viewer shows the final page.
    expect(names.where((n) => n.endsWith('_audio.bin')), isEmpty);
  });

  testWidgets('draft undo and redo cover add, erase and clear', (tester) async {
    final draft = BoardDraft(size: const Size(400, 400));
    draft.add(
      const BoardStroke(
        points: [Offset(10, 10), Offset(90, 90)],
        argb: 0xff000000,
        width: 4,
      ),
    );
    draft.add(
      const BoardStroke(
        points: [Offset(200, 200), Offset(300, 300)],
        argb: 0xff1565c0,
        width: 4,
      ),
    );
    expect(draft.strokeCount, 2);
    expect(draft.eraseAt(const Offset(12, 12), 12), 1);
    expect(draft.strokeCount, 1);
    expect(draft.undo(), isTrue);
    expect(draft.strokeCount, 2);
    expect(draft.redo(), isTrue);
    expect(draft.strokeCount, 1);
    draft.clear();
    expect(draft.isEmpty, isTrue);
    expect(draft.undo(), isTrue);
    expect(draft.strokeCount, 1);
  });

  testWidgets('viewer opens the exported draft ZIP', (tester) async {
    final draft = BoardDraft(size: const Size(600, 480));
    draft.add(
      const BoardStroke(
        points: [Offset(80, 80), Offset(220, 160), Offset(400, 120)],
        argb: 0xff000000,
        width: 8,
      ),
    );
    final bytes = await tester.runAsync(draft.buildZip);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 480,
            child: BoardZipViewer(
              url: 'answer.zip',
              loadBytes: (_) async => Uint8List.fromList(bytes!),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('画板加载失败'), findsNothing);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('export trims the empty bottom of a portrait page', (
    tester,
  ) async {
    final draft = BoardDraft(size: const Size(800, 1400));
    draft.add(
      const BoardStroke(
        points: [Offset(120, 100), Offset(300, 140), Offset(520, 120)],
        argb: 0xff000000,
        width: 8,
      ),
    );
    final bytes = await tester.runAsync(draft.buildZip);
    final archive = BoardArchive.open('answer.zip', bytes!);
    expect(archive.current.size.width, lessThan(600));
    expect(archive.current.size.height, lessThan(400));
    expect(archive.current.size.height, lessThan(1400));
  });

  testWidgets('text, shapes and background survive the export', (tester) async {
    final draft = BoardDraft(size: const Size(900, 700))
      ..setBackground(
        color: 0xFF1A1A1A,
        paper: PaperRuling.grid,
        line: 0xFFEEEEEE,
      );
    draft.add(
      const BoardText(
        position: Offset(120, 120),
        text: '第一题',
        argb: 0xFFFF4931,
        size: 36,
      ),
    );
    draft.add(
      const BoardShape(
        rect: Rect.fromLTWH(300, 260, 180, 120),
        kind: BoardShapeKind.oval,
        argb: 0xFF000000,
        width: 5,
      ),
    );
    final bytes = await tester.runAsync(() => draft.buildZip(crop: false));
    final archive = BoardArchive.open('answer.zip', bytes!);
    final page = archive.current as BlackboardPage;
    expect(page.background, 0xFF1A1A1A.toSigned(32));
    expect(page.ruling, PaperRuling.grid);
    expect(page.artwork, hasLength(2));
    expect(page.artwork.any((item) => item.text == '第一题'), isTrue);
    expect(page.artwork.any((item) => item.oval), isTrue);
  });

  testWidgets('recording export keeps the timeline and audio', (tester) async {
    final draft = BoardDraft(size: const Size(800, 600));
    draft.add(
      const BoardStroke(
        points: [Offset(100, 100), Offset(200, 140)],
        argb: 0xff000000,
        width: 6,
        timeMs: 0,
        durationMs: 120,
      ),
    );
    draft.add(
      const BoardStroke(
        points: [Offset(300, 200), Offset(420, 260)],
        argb: 0xffe53935,
        width: 6,
        timeMs: 500,
        durationMs: 240,
      ),
    );
    final audio = Uint8List.fromList([1, 2, 3, 4, 5]);
    final bytes = await tester.runAsync(
      () => draft.buildZip(
        record: true,
        audioBytes: audio,
        audioName: 'voice.mp3',
        audioDurationMs: 1000,
        crop: false,
      ),
    );
    final archive = BoardArchive.open('answer.zip', bytes!);
    final page = archive.current as BlackboardPage;
    expect(page.pageAudio.durationMs, greaterThanOrEqualTo(1000));
    expect(page.audioBytes('voice.mp3'), orderedEquals(audio));

    final names = ZipDecoder()
        .decodeBytes(bytes)
        .files
        .where((file) => file.isFile)
        .map((file) => file.name)
        .toList();
    expect(names.any((name) => name.endsWith('_audio.bin')), isTrue);
    final zip = ZipDecoder().decodeBytes(bytes);
    final contents = <String, List<int>>{
      for (final file in zip.files)
        if (file.isFile) file.name: file.content as List<int>,
    };
    var sawPlayingStroke = false;
    for (final entry in contents.entries) {
      if (!entry.key.endsWith('_command.bin') || !entry.key.contains('/')) {
        continue;
      }
      final source = cmd.CommandSource.fromBuffer(
        Uint8List.fromList(entry.value),
      );
      for (final info in source.commandInfo) {
        if (info.isPlay &&
            info.commandEnum == cmd_enum.CommandEnum.ACTION_GRAPH_ADD) {
          sawPlayingStroke = true;
        }
      }
    }
    expect(sawPlayingStroke, isTrue);
  });

  testWidgets('recording trim keeps only the selected time range', (
    tester,
  ) async {
    final draft = BoardDraft(size: const Size(800, 600));
    draft.add(
      const BoardStroke(
        points: [Offset(100, 100), Offset(200, 140)],
        argb: 0xff000000,
        width: 6,
        timeMs: 0,
        durationMs: 100,
      ),
    );
    draft.add(
      const BoardStroke(
        points: [Offset(300, 200), Offset(420, 260)],
        argb: 0xffe53935,
        width: 6,
        timeMs: 500,
        durationMs: 200,
      ),
    );
    final bytes = await tester.runAsync(
      () => draft.buildZip(
        record: true,
        trimStartMs: 400,
        trimEndMs: 900,
        audioBytes: Uint8List.fromList([1, 2, 3]),
        audioName: 'voice.mp3',
        audioDurationMs: 1000,
        crop: false,
      ),
    );
    final archive = BoardArchive.open('answer.zip', bytes!);
    final page = archive.current as BlackboardPage;
    expect(page.strokes, hasLength(1));
    expect(page.strokes.single.argb, 0xffe53935.toSigned(32));
    // 裁掉开头后录音被移除，时长只剩保留的画面区间。
    expect(page.pageAudio.durationMs, 500);
    expect(page.audioBytes('voice.mp3'), isNull);
  });

  testWidgets('rotated artwork exports and reports larger visual bounds', (
    tester,
  ) async {
    const shape = BoardShape(
      rect: Rect.fromLTWH(100, 100, 180, 80),
      kind: BoardShapeKind.rectangle,
      argb: 0xFF000000,
      width: 5,
      rotation: 0.6,
    );
    expect(shape.visualBounds().width, greaterThan(shape.rect.width));

    final draft = BoardDraft(size: const Size(800, 600))..add(shape);
    final bytes = await tester.runAsync(() => draft.buildZip(crop: false));
    final archive = BoardArchive.open('answer.zip', bytes!);
    expect(archive.current.artwork, isNotEmpty);
  });

  testWidgets('text width wraps and controls box width', (tester) async {
    const text = BoardText(
      position: Offset(10, 20),
      text: '这是一段需要自动换行的很长很长的文字内容',
      argb: 0xFF000000,
      size: 36,
      width: 120,
    );
    final bounds = text.bounds();
    expect(bounds.width, 120);
    expect(bounds.height, greaterThan(36 * 1.25));
  });
}
