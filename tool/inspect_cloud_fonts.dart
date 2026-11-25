import 'dart:convert';
import 'dart:io';
import 'package:zhongyu_toolbox/features/resources/cloud_note_snapshot.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_mdb_source_index.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_source.dart';

void main(List<String> args) {
  final snapshot = CloudNoteSnapshot.parse(File(args.first).readAsBytesSync());
  print('camera=${snapshot.cameraMatrix?.values}');
  final index = args.length < 2 ? null : CloudNoteMdbSourceIndex.read(File(args[1]).readAsBytesSync(),pageId:'0dafcde3-06cb-4d50-b250-c52fbbac1b01');
  void visit(CloudNoteGraph graph) {
    if (graph.graphEnum == 5) {
      final source = index?.lookup(graph.sourceFileName!,graph.sourceId);
      print(jsonEncode({
        'content': graph.content,
        'matrix': graph.matrix?.values,
        'rect': [graph.outRect?.left,graph.outRect?.top,graph.outRect?.right,graph.outRect?.bottom],
        'fontSize': graph.paint?.textSize,
        'strokeWidth': graph.paint?.width,
        'style': graph.paint?.style,
        'color': graph.paint?.color,
        'sourceFontSize':source is CloudNoteTextSource ? source.textInfo.first.paint?.textSize : null,
        'sourceStyle':source is CloudNoteTextSource ? source.textInfo.first.paint?.style : null,
      }));
    }
    for (final child in graph.childGraph) {visit(child);}
  }
  visit(snapshot.graphSnapshot!);
}
