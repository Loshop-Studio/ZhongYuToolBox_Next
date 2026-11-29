import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'cloud_note_local_document.dart';
import 'cloud_note_snapshot.dart';
import 'cloud_note_source.dart';

/// Resolves the source payloads of the record-file page layout.
///
/// Pages written before the ObjectBox migration keep every source as a
/// standalone protobuf file next to `snapshot.bin` instead of inside
/// `page_mdb/data.mdb`:
///
/// ```text
/// <page>/router.bin             # declares the record files
/// <page>/<uuid>_touch.bin       # TouchSource
/// <page>/<uuid>_file.bin        # FileSource
/// <page>/<uuid>_geometry.bin    # GeometrySource
/// <page>/<uuid>_text.bin        # TextSource
/// <page>/<uuid>_matrix.bin      # MatrixSource
/// ```
///
/// A graph's `sourceFileName` is the record file name and `sourceId` indexes
/// the repeated info list inside that file, exactly like
/// [CloudNoteMdbSourceIndex] does for the database layout.
class CloudNoteFileSourceIndex {
  CloudNoteFileSourceIndex._({
    required Map<String, CloudNoteSource> sources,
    required Set<String> declaredFileNames,
  }) : _sources = Map.unmodifiable(sources),
       declaredFileNames = Set.unmodifiable(declaredFileNames);

  final Map<String, CloudNoteSource> _sources;

  /// Record file names declared by `router.bin`.
  ///
  /// Empty when the page has no router file, which keeps pages that only store
  /// an image or geometry file loadable.
  final Set<String> declaredFileNames;

  bool get isEmpty => _sources.isEmpty;

  /// Reads the record files addressed by [sourceFileNames].
  ///
  /// Without explicit names every file declared by `router.bin` is loaded.
  /// Unreadable, unknown or damaged record files are skipped so one broken
  /// source cannot hide the rest of the page.
  static Future<CloudNoteFileSourceIndex> read(
    CloudNoteLocalPage page, {
    Iterable<String> sourceFileNames = const <String>[],
  }) async {
    final declaredFileNames = await _readRouterFileNames(page);
    final names = <String>{};
    for (final name in sourceFileNames) {
      final normalized = _normalizeSourceFileName(name);
      if (normalized != null) names.add(normalized);
    }
    if (names.isEmpty) names.addAll(declaredFileNames);

    final sources = <String, CloudNoteSource>{};
    for (final name in names) {
      final source = await _readSourceFile(page, name);
      if (source != null) sources[name] = source;
    }
    return CloudNoteFileSourceIndex._(
      sources: sources,
      declaredFileNames: declaredFileNames,
    );
  }

  /// Returns a one-entry source for the GraphSnapshot `sourceId`.
  ///
  /// Unknown files, out-of-range ids and malformed names return null.
  CloudNoteSource? lookup(String sourceFileName, int sourceId) {
    final normalized = _normalizeSourceFileName(sourceFileName);
    if (normalized == null) return null;
    return CloudNoteSource.slice(_sources[normalized], sourceId);
  }
}

Future<Set<String>> _readRouterFileNames(CloudNoteLocalPage page) async {
  try {
    if (!await page.routerFile.exists()) return const <String>{};
    return _routerFileNames(await page.routerFile.readAsBytes());
  } on FileSystemException {
    return const <String>{};
  } on FormatException {
    return const <String>{};
  }
}

/// Reads `RouterRecord`, whose fields 1-7 are repeated source records.
Set<String> _routerFileNames(Uint8List bytes) {
  final reader = CloudNoteProtoReader(bytes);
  final names = <String>{};
  while (!reader.done) {
    final field = reader.readTag();
    if (field.number >= 1 && field.number <= 7) {
      expectCloudNoteWire(field, 2);
      names.addAll(_sourceRecordFileNames(reader.readBytes()));
    } else {
      reader.skip(field.wireType);
    }
  }
  return names;
}

/// Reads one `RouterRecord.SourceCommandRecord` (`fileName`, `validate`).
Set<String> _sourceRecordFileNames(Uint8List bytes) {
  final reader = CloudNoteProtoReader(bytes);
  final names = <String>{};
  while (!reader.done) {
    final field = reader.readTag();
    if (field.number == 1) {
      expectCloudNoteWire(field, 2);
      final name = _decodeFileName(reader.readBytes());
      if (name.isNotEmpty) names.add(name);
    } else {
      reader.skip(field.wireType);
    }
  }
  return names;
}

Future<CloudNoteSource?> _readSourceFile(
  CloudNoteLocalPage page,
  String fileName,
) async {
  final file = page.resolveSourceFile(fileName);
  if (file == null) return null;
  try {
    if (!await file.exists()) return null;
    return CloudNoteSource.parse(fileName, await file.readAsBytes());
  } on FileSystemException {
    return null;
  } on FormatException {
    return null;
  }
}

String? _normalizeSourceFileName(String fileName) {
  final normalized = fileName.trim().replaceAll('\\', '/');
  if (normalized.isEmpty ||
      normalized == '.' ||
      normalized == '..' ||
      normalized.contains('/') ||
      normalized.contains(':')) {
    return null;
  }
  return normalized;
}

String _decodeFileName(Uint8List bytes) {
  try {
    return const Utf8Decoder(allowMalformed: false).convert(bytes);
  } on FormatException {
    return '';
  }
}
