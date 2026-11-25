import 'dart:io';

import 'package:zhongyu_toolbox/features/resources/cloud_note_local_document.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_page_metadata.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    throw ArgumentError('用法: dart run tool/inspect_cloud_metadata.dart <笔记目录>');
  }
  final document = await CloudNoteLocalDocument.open(args.single);
  for (final page in document.pages) {
    final metadata = CloudNotePageMetadata.read(
      await page.databaseFile.readAsBytes(),
      pageId: page.pageId,
    );
    final line = metadata?.lastBackgroundLineConfig;
    final move = metadata?.moveConfig;
    stdout.writeln(
      'page=${page.pageIndex} id=${page.pageId} '
      'size=${metadata?.width}x${metadata?.height} '
      'bg=${metadata?.lastBackgroundColorArgb.toRadixString(16)} '
      'line=${line?.colorArgb.toRadixString(16)},'
      '${line?.space},${line?.type},${line?.width} '
      'move=${move?.isEnable},${move?.maxWidthTimes},${move?.maxHeightTimes}',
    );
  }
}
