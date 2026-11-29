import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_local_document.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_pdf_exporter.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_text_font.dart';

/// Exports every locally cached note as a vector PDF.
///
/// Skipped unless `CLOUD_NOTE_NOTES_ROOT` points at the 中育云笔记 note folder:
///
/// ```text
/// $env:CLOUD_NOTE_NOTES_ROOT='C:\...\userNote\30875\note'
/// flutter test --no-pub test/cloud_note_pdf_sample_test.dart
/// ```
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final notesRoot = Platform.environment['CLOUD_NOTE_NOTES_ROOT'];

  test(
    'exports every local note as a vector PDF',
    () async {
      final font = await CloudNoteTextFonts.ensureLoaded(candidates: const []);
      final fontData = await CloudNoteTextFonts.fontBytesFor(font);
      expect(fontData, isNotNull);
      final output = Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'cloud_note_pdf_export',
      );
      await output.create(recursive: true);
      final root = Directory(notesRoot!);
      final notes = root.listSync().whereType<Directory>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      var totalPages = 0;
      var exported = 0;
      for (final note in notes) {
        final CloudNoteLocalDocument document;
        try {
          document = await CloudNoteLocalDocument.open(
            note.path,
            pageIndicesByVersion: _pageIndices(note),
          );
        } on Object {
          continue;
        }
        final pages = <CloudNotePdfPage>[];
        for (final page in document.pages) {
          final pdfPage = await cloudNotePdfPageFromLocalPage(page);
          if (pdfPage != null) pages.add(pdfPage);
        }
        if (pages.isEmpty) continue;
        final bytes = await CloudNotePdfExporter.build(
          pages: pages,
          textFont: font,
          fontData: fontData!,
        );
        final name = _basename(note.path);
        final content = latin1.decode(bytes, allowInvalid: true);
        expect(content, contains('%PDF-'));
        expect(
          content,
          contains('/Count ${pages.length}'),
          reason: '$name should keep all ${pages.length} pages',
        );
        await File(
          '${output.path}${Platform.pathSeparator}$name.pdf',
        ).writeAsBytes(bytes);
        totalPages += pages.length;
        exported++;
        debugPrint('$name: ${pages.length} pages, ${bytes.length} bytes');
      }
      expect(exported, greaterThan(0));
      expect(totalPages, greaterThan(0));
      debugPrint('pdf output: ${output.path}');
    },
    skip: notesRoot == null,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

String _basename(String path) {
  final normalized = path.replaceAll('\\', '/');
  return normalized.substring(normalized.lastIndexOf('/') + 1);
}

/// API page order recorded when the note was synced.
Map<String, int> _pageIndices(Directory note) {
  final file = File(
    '${note.path}${Platform.pathSeparator}.cloud_note_resource_index.json',
  );
  if (!file.existsSync()) return const <String, int>{};
  try {
    final data = jsonDecode(file.readAsStringSync());
    final pages = (data as Map)['pages'];
    if (pages is! List) return const <String, int>{};
    return <String, int>{
      for (final page in pages.whereType<Map>())
        if (page['versionId'] is String && page['pageIndex'] is int)
          page['versionId'] as String: page['pageIndex'] as int,
    };
  } on Object {
    return const <String, int>{};
  }
}
