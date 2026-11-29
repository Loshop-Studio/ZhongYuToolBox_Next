import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/note_editor/mdb/note_snapshot_writer.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_interactive_view.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_local_document.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_page_metadata.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_snapshot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('interactive preview handles wheel, click and right drag', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final snapshot = CloudNoteSnapshot.parse(
      NoteMdbSnapshotWriter.build(
        MdbSnapshotGraph(
          graphEnum: 0,
          rect: (left: -3.4e38, top: -3.4e38, right: 3.4e38, bottom: 3.4e38),
          children: <MdbSnapshotGraph>[
            MdbSnapshotGraph(
              id: 'text',
              graphEnum: 5,
              rect: (left: 100, top: 100, right: 700, bottom: 200),
              paint: const MdbSnapshotPaint(
                width: 40,
                color: 0xFF000000,
                style: 0,
                textSize: 40,
              ),
              content: 'Hello',
            ),
            MdbSnapshotGraph(
              id: 'matrix-text',
              graphEnum: 5,
              rect: (left: 0, top: 0, right: 300, bottom: 60),
              paint: const MdbSnapshotPaint(
                width: 40,
                color: 0xFF000000,
                style: 0,
                textSize: 40,
              ),
              content: 'Moved',
              matrix: const MdbSnapshotMatrix(transX: 1400, transY: 900),
            ),
            MdbSnapshotGraph(
              id: 'image',
              graphEnum: 2,
              rect: (left: 100, top: 300, right: 500, bottom: 700),
              filePath: 'missing.png',
            ),
          ],
        ),
      ),
    );

    final dir = Directory.systemTemp.createTempSync('note_interactive_');
    addTearDown(() => dir.deleteSync(recursive: true));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 900,
            height: 700,
            child: CloudNoteInteractiveView(
              snapshot: snapshot,
              page: CloudNoteLocalPage(
                versionDirectory: dir,
                directory: dir,
                versionId: '1',
                pageId: 'p',
              ),
              images: const <String, ui.Image>{},
              metadata: CloudNotePageMetadata(
                pageId: 'p',
                width: 2200,
                height: 1389,
                version: 6,
                defaultBackgroundColor: 0xFFFFFFFF,
                lastBackgroundColor: 0xFFFFFFFF,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CloudNoteInteractiveView), findsOneWidget);

    final center = tester.getCenter(find.byType(CloudNoteInteractiveView));

    // Left click on the text box selects it and shows the copy action.
    await tester.tapAt(const Offset(170, 130));
    await tester.pumpAndSettle();
    expect(find.text('复制'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // A graph transformed by its matrix is still selectable at its page spot.
    await tester.tapAt(const Offset(589, 444));
    await tester.pumpAndSettle();
    expect(find.text('复制'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Left drag must not pan: the text is still under the same point.
    final leftDrag = await tester.startGesture(const Offset(700, 600));
    await leftDrag.moveBy(const Offset(60, 40));
    await leftDrag.up();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(170, 130));
    await tester.pumpAndSettle();
    expect(find.text('复制'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Right click on the image opens the save menu.
    final imageClick = await tester.startGesture(
      const Offset(150, 250),
      buttons: kSecondaryButton,
    );
    await imageClick.up();
    await tester.pumpAndSettle();
    expect(find.text('保存图片'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Wheel / ctrl+wheel / shift+wheel must not throw.
    await tester.sendEventToBinding(
      PointerScrollEvent(position: center, scrollDelta: const Offset(0, -80)),
    );
    await tester.pumpAndSettle();

    // Right drag pans.
    final drag = await tester.startGesture(center, buttons: kSecondaryButton);
    await drag.moveBy(const Offset(40, 30));
    await drag.up();
    await tester.pumpAndSettle();

    // Long press path.
    await tester.longPressAt(const Offset(170, 130));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
