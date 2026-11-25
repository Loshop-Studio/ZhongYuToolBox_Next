import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_text_font.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled device typeface carries native metrics', () {
    const font = CloudNoteTextFont.loadedDevice;

    expect(font.family, 'Cloud Note Text');
    expect(font.package, isNull);
    expect(font.measureScale, 1);
    expect(font.drawScale, 1);
    expect(font.offsetX, 0);
  });

  test('Roboto Flex fallback keeps the tuned metrics', () {
    const font = CloudNoteTextFont.fallback;

    expect(font.family, 'Board Cloud Note');
    expect(font.package, isNull);
    expect(font.measureScale, 1.04);
    expect(font.drawScale, 1.04);
    expect(font.offsetX, -0.35);
  });

  test('no external font loads the bundled device typeface', () async {
    final font = await CloudNoteTextFonts.ensureLoaded(
      candidates: const <File>[],
    );

    expect(font.family, 'Cloud Note Text');
    expect(font.measureScale, 1);
    expect(font.drawScale, 1);
    expect(font.offsetX, 0);
  });

  test('fallback flag selects Roboto Flex', () async {
    final font = await CloudNoteTextFonts.ensureLoaded(
      candidates: const <File>[],
      useBundled: false,
    );

    expect(font.family, 'Board Cloud Note');
    expect(font.package, isNull);
    expect(font.measureScale, 1.04);
    expect(font.drawScale, 1.04);
    expect(font.offsetX, -0.35);
  });

  test('a missing override path falls back without throwing', () async {
    CloudNoteTextFonts.overridePath = Platform.isWindows
        ? r'C:\does\not\exist\HarmonyOS_Sans_SC_Regular.ttf'
        : '/does/not/exist/HarmonyOS_Sans_SC_Regular.ttf';
    addTearDown(() => CloudNoteTextFonts.overridePath = null);

    final font = await CloudNoteTextFonts.ensureLoaded(candidates: const []);
    expect(font.family, isNotEmpty);
    expect(font.measureScale, greaterThan(0));
  });

  test('resolution always yields a usable font descriptor', () async {
    CloudNoteTextFonts.overridePath = null;
    final font = await CloudNoteTextFonts.ensureLoaded();

    expect(font.family, isNotEmpty);
    expect(font.measureScale, greaterThan(0));
    expect(font.drawScale, greaterThan(0));
    expect(font.measureScale, lessThan(2));
    expect(font.drawScale, lessThan(2));
    expect(CloudNoteTextFonts.current.family, font.family);
  });
}
