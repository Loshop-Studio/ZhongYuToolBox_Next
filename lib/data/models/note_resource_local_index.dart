import 'note.dart';

/// Maps API page indices to the downloaded native note directory.
class NoteResourceLocalIndex {
  NoteResourceLocalIndex._({
    required this.fileId,
    required this.noteRelativePath,
    required Map<String, int> pageIndicesByVersion,
  }) : pageIndicesByVersion = Map.unmodifiable(pageIndicesByVersion);

  final String fileId;

  /// Relative to the application's `note/filesystem` directory.
  final String noteRelativePath;
  final Map<String, int> pageIndicesByVersion;

  static NoteResourceLocalIndex? fromResources(
    Iterable<NoteResource> resources, {
    required String fileId,
  }) {
    String? notePath;
    final pageIndices = <String, int>{};
    for (final resource in resources) {
      final segments = resource.id
          .replaceAll('\\', '/')
          .split('/')
          .where((part) => part.isNotEmpty)
          .toList();
      if (segments.any(
        (part) => part == '.' || part == '..' || part.contains(':'),
      )) {
        continue;
      }
      for (var index = 0; index + 2 < segments.length; index++) {
        if (segments[index] != 'note' || segments[index + 1] != fileId) {
          continue;
        }
        final candidate = segments.take(index + 2).join('/');
        notePath ??= candidate;
        if (candidate == notePath && resource.pageIndex >= 0) {
          pageIndices[segments[index + 2]] = resource.pageIndex;
        }
        break;
      }
    }
    if (notePath == null || pageIndices.isEmpty) return null;
    return NoteResourceLocalIndex._(
      fileId: fileId,
      noteRelativePath: notePath,
      pageIndicesByVersion: pageIndices,
    );
  }

  Map<String, Object> toJson() {
    final pages = pageIndicesByVersion.entries.toList()
      ..sort((a, b) {
        final byIndex = a.value.compareTo(b.value);
        return byIndex != 0 ? byIndex : a.key.compareTo(b.key);
      });
    return {
      'fileId': fileId,
      'pages': [
        for (final page in pages)
          {'versionId': page.key, 'pageIndex': page.value},
      ],
    };
  }
}
