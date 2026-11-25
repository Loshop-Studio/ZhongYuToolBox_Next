import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'cloud_note_mdb_source_index.dart';
import 'cloud_note_page_metadata.dart';
import 'cloud_note_snapshot.dart';

/// A page stored by the Android "中育云笔记" application.
///
/// The on-disk layout is intentionally kept separate from the ZIP/blackboard
/// format used by other note features:
///
/// ```text
/// <note>/
///   <timestamp>/
///     <page-id>/snapshot.bin
///     <page-id>/screenshot.png
///     <page-id>/header.bin              # record-file layout
///     <page-id>/router.bin
///     <page-id>/<uuid>_touch.bin
///     <page-id>/<uuid>_file.bin
///     <page-id>/<uuid>_geometry.bin
///     page_mdb/data.mdb                 # ObjectBox layout
///     res/image/*
/// ```
///
/// Newer pages store their sources in the shared ObjectBox database, while
/// pages written by the record-file layout keep one protobuf file per source
/// beside `snapshot.bin`. Both layouts share `snapshot.bin`, `screenshot.png`
/// and `res/image`.
///
/// [directory] is the page-id directory. The database and shared resources
/// belong to [versionDirectory], not to the page-id directory itself.
class CloudNoteLocalPage {
  CloudNoteLocalPage({
    required this.versionDirectory,
    required this.directory,
    required this.versionId,
    required this.pageId,
    this.pageIndex,
  });

  /// Timestamp directory containing this page.
  final Directory versionDirectory;

  /// UUID directory containing `snapshot.bin` and `screenshot.png`.
  final Directory directory;

  /// Usually a millisecond timestamp, kept as text to preserve the filename.
  final String versionId;

  /// UUID directory name. Some exports use a non-UUID name, so this is not
  /// validated beyond being a directory name.
  final String pageId;

  /// Zero-based page index supplied by NoteApi, when locally available.
  final int? pageIndex;

  File get snapshotFile => File(_join(directory.path, 'snapshot.bin'));

  File get screenshotFile => File(_join(directory.path, 'screenshot.png'));

  /// Page settings of the record-file layout.
  File get headerFile => File(_join(directory.path, 'header.bin'));

  /// Record file index of the record-file layout.
  File get routerFile => File(_join(directory.path, 'router.bin'));

  Directory get pageDatabaseDirectory =>
      Directory(_join(versionDirectory.path, 'page_mdb'));

  File get databaseFile => File(_join(pageDatabaseDirectory.path, 'data.mdb'));

  File get databaseLockFile =>
      File(_join(pageDatabaseDirectory.path, 'lock.mdb'));

  Directory get imageDirectory =>
      Directory(_join(_join(versionDirectory.path, 'res'), 'image'));

  bool get hasSnapshot => snapshotFile.existsSync();

  bool get hasScreenshot => screenshotFile.existsSync();

  bool get hasPageDatabase => databaseFile.existsSync();

  /// True when this page keeps its sources as standalone record files.
  bool get hasRouter => routerFile.existsSync();

  bool get hasHeader => headerFile.existsSync();

  /// Returns the raw protobuf bytes, or null when this page has no snapshot.
  Future<Uint8List?> readSnapshot() async {
    if (!await snapshotFile.exists()) return null;
    return snapshotFile.readAsBytes();
  }

  /// Reads and decodes this page's native protobuf snapshot.
  Future<CloudNoteSnapshot?> readParsedSnapshot() async {
    final bytes = await readSnapshot();
    return bytes == null ? null : CloudNoteSnapshot.parse(bytes);
  }

  /// Reads `header.bin` page settings for the record-file layout.
  ///
  /// ObjectBox pages have no standalone header; they return null and their
  /// settings come from the page database instead.
  Future<CloudNotePageMetadata?> readHeaderMetadata() async {
    if (!await headerFile.exists()) return null;
    try {
      return CloudNotePageMetadata.fromHeader(
        await headerFile.readAsBytes(),
        pageId: pageId,
      );
    } on FileSystemException {
      return null;
    }
  }

  /// Resolves a GraphSnapshot `sourceFileName` to a record file of this page.
  ///
  /// Record-file sources are plain file names inside the page directory.
  /// Absolute paths, separators and `..` segments are rejected so a malformed
  /// snapshot cannot escape it.
  File? resolveSourceFile(String fileName) {
    final normalized = fileName.trim().replaceAll('\\', '/');
    if (normalized.isEmpty ||
        normalized == '.' ||
        normalized == '..' ||
        normalized.contains('/') ||
        normalized.contains(':')) {
      return null;
    }
    return File(_join(directory.path, normalized));
  }

  /// Returns the rendered PNG bytes, or null when this page has no screenshot.
  Future<Uint8List?> readScreenshot() async {
    if (!await screenshotFile.exists()) return null;
    return screenshotFile.readAsBytes();
  }

  /// Lists shared image resources in deterministic filename order.
  Future<List<File>> listImageFiles() async {
    if (!await imageDirectory.exists()) return const <File>[];
    final files = await imageDirectory
        .list(followLinks: false)
        .where((entity) => entity is File)
        .cast<File>()
        .toList();
    files.sort((a, b) => _fileName(a.path).compareTo(_fileName(b.path)));
    return files;
  }

  /// Resolves a `filePath` stored in GraphSnapshot to a shared image file.
  ///
  /// Snapshot values occasionally contain `/` or `\\`; both are accepted.
  /// Absolute paths and `..` segments are rejected so a malformed snapshot
  /// cannot escape the page's `res/image` directory.
  File? resolveImage(String filePath) {
    final normalized = filePath.trim().replaceAll('\\', '/');
    if (normalized.isEmpty) return null;
    if (normalized.startsWith('/') || normalized.contains(':')) return null;
    var segments = normalized
        .split('/')
        .where((part) => part.isNotEmpty)
        .toList();
    if (segments.length >= 2 &&
        segments[0].toLowerCase() == 'res' &&
        segments[1].toLowerCase() == 'image') {
      segments = segments.skip(2).toList();
    } else if (segments.first.toLowerCase() == 'image') {
      segments = segments.skip(1).toList();
    }
    final safe = <String>[];
    for (final segment in segments) {
      if (segment == '.' || segment == '..') return null;
      safe.add(segment);
    }
    if (safe.isEmpty) return null;
    return File(_join(imageDirectory.path, safe.join('/')));
  }
}

/// A locally exported 中育云笔记 document.
class CloudNoteLocalDocument {
  CloudNoteLocalDocument._({required this.root, required this.pages});

  final Directory root;
  final List<CloudNoteLocalPage> pages;

  bool get isEmpty => pages.isEmpty;

  /// Opens a note directory and resolves pages across timestamp snapshots.
  ///
  /// The method also accepts a page directory directly (a directory that
  /// contains `snapshot.bin`), which is useful for small one-page exports.
  /// Resource indexes written by NoteApi provide the authoritative page order.
  /// Without one, every timestamp directory contributes one logical page.
  /// [preferredPageDirectoriesByVersion] identifies the page directory listed
  /// by the MDB when a timestamp contains duplicate copies.
  static Future<CloudNoteLocalDocument> open(
    String path, {
    Map<String, int>? pageIndicesByVersion,
    Map<String, Set<String>> preferredPageDirectoriesByVersion =
        const <String, Set<String>>{},
  }) async {
    final root = Directory(path);
    if (!await root.exists()) {
      throw FileSystemException('云笔记目录不存在', path);
    }

    final directVersion = await _directVersionDirectory(root);
    final direct = await _pageFromDirectory(
      root,
      versionDirectory: directVersion,
      versionId: _fileName(directVersion.path),
    );
    if (direct != null) {
      return CloudNoteLocalDocument._(
        root: root,
        pages: [
          CloudNoteLocalPage(
            versionDirectory: direct.versionDirectory,
            directory: direct.directory,
            versionId: direct.versionId,
            pageId: direct.pageId,
            pageIndex: pageIndicesByVersion?[direct.versionId],
          ),
        ],
      );
    }

    final resolvedPageIndices =
        pageIndicesByVersion ?? await _readPageIndices(root);

    final versions = await root
        .list(followLinks: false)
        .where((entity) => entity is Directory)
        .cast<Directory>()
        .toList();
    versions.sort(_compareVersionDirectories);
    final pagesByVersion = <String, List<CloudNoteLocalPage>>{};
    final preferredDirectories = <String, Set<String>>{
      for (final entry in preferredPageDirectoriesByVersion.entries)
        entry.key: Set<String>.of(entry.value),
    };
    for (final version in versions) {
      final versionId = _fileName(version.path);
      if (!preferredDirectories.containsKey(versionId)) {
        final database = File(
          _join(_join(version.path, 'page_mdb'), 'data.mdb'),
        );
        if (await database.exists()) {
          try {
            preferredDirectories[versionId] = CloudNoteMdbSourceIndex.pageIds(
              await database.readAsBytes(),
            );
          } on FormatException {
            // An incomplete/foreign database must not hide valid snapshots.
          } on FileSystemException {
            // The database may disappear while the note is being synced.
          }
        }
      }
      // Ignore unrelated folders (for example an accidental `tmp` folder).
      // A valid version has at least one page directory with a snapshot or
      // screenshot. Numeric timestamp names are used for tie-breaking, but
      // hand-exported fixtures with other names remain loadable.
      final children = await version
          .list(followLinks: false)
          .where((entity) => entity is Directory)
          .cast<Directory>()
          .toList();
      children.sort((a, b) => _fileName(a.path).compareTo(_fileName(b.path)));
      final versionPages = <CloudNoteLocalPage>[];
      for (final child in children) {
        final page = await _pageFromDirectory(
          child,
          versionDirectory: version,
          versionId: versionId,
        );
        if (page == null) continue;
        versionPages.add(
          CloudNoteLocalPage(
            versionDirectory: page.versionDirectory,
            directory: page.directory,
            versionId: page.versionId,
            pageId: page.pageId,
            pageIndex: resolvedPageIndices?[versionId],
          ),
        );
      }
      final preferred = preferredDirectories[versionId];
      final preferredPages = preferred == null
          ? <CloudNoteLocalPage>[]
          : versionPages
                .where((page) => preferred.contains(page.pageId))
                .toList();
      final selectedCopy = await _selectPageCopy(
        preferredPages.isNotEmpty ? preferredPages : versionPages,
      );
      pagesByVersion[versionId] = selectedCopy == null
          ? const <CloudNoteLocalPage>[]
          : <CloudNoteLocalPage>[selectedCopy];
    }

    if (resolvedPageIndices == null || resolvedPageIndices.isEmpty) {
      final pages = [
        for (final version in versions)
          ...?pagesByVersion[_fileName(version.path)],
      ];
      return CloudNoteLocalDocument._(root: root, pages: pages);
    }

    final indexedPages = <int, List<CloudNoteLocalPage>>{};
    for (final candidates in pagesByVersion.values) {
      for (final page in candidates) {
        final pageIndex = page.pageIndex;
        if (pageIndex == null) continue;
        indexedPages.putIfAbsent(pageIndex, () => []).add(page);
      }
    }

    final selectedPages = <CloudNoteLocalPage>[];
    final pageIndices = indexedPages.keys.toList()..sort();
    for (final pageIndex in pageIndices) {
      final candidates = indexedPages[pageIndex]!;
      candidates.sort(_comparePageVersionsDescending);
      final latestVersionId = candidates.first.versionId;
      final latest = candidates
          .where((page) => page.versionId == latestVersionId)
          .toList();
      final preferred = preferredDirectories[latestVersionId];
      final preferredCopies = preferred == null
          ? <CloudNoteLocalPage>[]
          : latest.where((page) => preferred.contains(page.pageId)).toList();
      final copies = preferredCopies.isEmpty ? latest : preferredCopies;
      copies.sort((a, b) => a.pageId.compareTo(b.pageId));
      // One API page index denotes one logical page. If a version contains
      // duplicate directories and no PageEntity match is available, choose
      // stably.
      final selected = copies.first;
      selectedPages.add(
        CloudNoteLocalPage(
          versionDirectory: selected.versionDirectory,
          directory: selected.directory,
          versionId: selected.versionId,
          pageId: selected.pageId,
          pageIndex: pageIndex,
        ),
      );
    }
    final unindexedPages =
        <CloudNoteLocalPage>[
          for (final candidates in pagesByVersion.values)
            for (final page in candidates)
              if (page.pageIndex == null) page,
        ]..sort(
          (a, b) => _compareVersionDirectories(
            a.versionDirectory,
            b.versionDirectory,
          ),
        );
    selectedPages.addAll(unindexedPages);
    return CloudNoteLocalDocument._(root: root, pages: selectedPages);
  }

  static Future<Map<String, int>?> _readPageIndices(Directory root) async {
    try {
      final indexFile = File(
        _join(root.path, '.cloud_note_resource_index.json'),
      );
      if (!await indexFile.exists()) return null;
      final decoded = jsonDecode(await indexFile.readAsString());
      if (decoded is! Map || decoded['pages'] is! List) return null;
      final indices = <String, int>{};
      for (final entry in decoded['pages'] as List) {
        if (entry is! Map || entry['versionId'] is! String) continue;
        final pageIndex = entry['pageIndex'];
        if (pageIndex is num) {
          indices[entry['versionId'] as String] = pageIndex.toInt();
        }
      }
      return indices;
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  static Future<CloudNoteLocalPage?> _pageFromDirectory(
    Directory directory, {
    Directory? versionDirectory,
    String? versionId,
  }) async {
    final snapshot = File(_join(directory.path, 'snapshot.bin'));
    final screenshot = File(_join(directory.path, 'screenshot.png'));
    if (!await snapshot.exists() && !await screenshot.exists()) return null;
    final version = versionDirectory ?? directory;
    return CloudNoteLocalPage(
      versionDirectory: version,
      directory: directory,
      versionId: versionId ?? _fileName(version.path),
      pageId: _fileName(directory.path),
    );
  }
}

Future<Directory> _directVersionDirectory(Directory pageDirectory) async {
  final parent = pageDirectory.parent;
  final hasSharedDatabase = await Directory(
    _join(parent.path, 'page_mdb'),
  ).exists();
  final hasSharedResources = await Directory(
    _join(parent.path, 'res'),
  ).exists();
  return hasSharedDatabase || hasSharedResources ? parent : pageDirectory;
}

Future<CloudNoteLocalPage?> _selectPageCopy(
  List<CloudNoteLocalPage> pages,
) async {
  if (pages.isEmpty) return null;
  final ranked = await Future.wait(
    pages.map(
      (page) async => (page: page, modified: await _pageCopyModified(page)),
    ),
  );
  ranked.sort((a, b) {
    final byModified = b.modified.compareTo(a.modified);
    return byModified != 0
        ? byModified
        : a.page.pageId.compareTo(b.page.pageId);
  });
  return ranked.first.page;
}

Future<DateTime> _pageCopyModified(CloudNoteLocalPage page) async {
  var modified = DateTime.fromMillisecondsSinceEpoch(0);
  var foundResource = false;
  for (final entity in <FileSystemEntity>[
    page.snapshotFile,
    page.screenshotFile,
  ]) {
    try {
      final stat = await entity.stat();
      if (stat.type != FileSystemEntityType.notFound) {
        foundResource = true;
      }
      if (stat.modified.isAfter(modified)) {
        modified = stat.modified;
      }
    } on FileSystemException {
      // A syncing copy can disappear between discovery and selection.
    }
  }
  if (!foundResource) {
    try {
      final stat = await page.directory.stat();
      if (stat.type != FileSystemEntityType.notFound) return stat.modified;
    } on FileSystemException {
      // Keep the epoch fallback for a disappearing directory.
    }
  }
  return modified;
}

int _comparePageVersionsDescending(CloudNoteLocalPage a, CloudNoteLocalPage b) {
  final byVersion = _compareVersionDirectories(
    b.versionDirectory,
    a.versionDirectory,
  );
  return byVersion != 0 ? byVersion : a.pageId.compareTo(b.pageId);
}

int _compareVersionDirectories(Directory a, Directory b) {
  final aName = _fileName(a.path);
  final bName = _fileName(b.path);
  final aNumber = int.tryParse(aName);
  final bNumber = int.tryParse(bName);
  if (aNumber != null && bNumber != null) return aNumber.compareTo(bNumber);
  if (aNumber != null) return -1;
  if (bNumber != null) return 1;
  return aName.compareTo(bName);
}

String _fileName(String path) {
  final normalized = path.replaceAll('\\', '/');
  final index = normalized.lastIndexOf('/');
  return index < 0 ? normalized : normalized.substring(index + 1);
}

String _join(String base, String child) {
  if (base.isEmpty) return child;
  final separator = Platform.pathSeparator;
  return '${base.endsWith(separator) ? base.substring(0, base.length - 1) : base}$separator${child.replaceAll('/', separator)}';
}
