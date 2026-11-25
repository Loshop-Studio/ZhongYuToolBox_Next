import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_local_document.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_renderer.dart';
import 'package:zhongyu_toolbox/features/resources/cloud_note_text_font.dart';

/// Renders every page of every note under CLOUD_NOTE_NOTES_ROOT and compares
/// the vector output with the screenshot the Android client stored.
///
/// The test is skipped unless the environment variable is set, because it
/// reads the notes from the local 中育云笔记 cache:
///
/// ```text
/// $env:CLOUD_NOTE_NOTES_ROOT='C:\...\userNote\30875\note'
/// flutter test --no-pub test/cloud_note_notes_sample_comparison_test.dart
/// ```
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final notesRoot = Platform.environment['CLOUD_NOTE_NOTES_ROOT'];
  final noteFilter = Platform.environment['CLOUD_NOTE_NOTE'];
  final pageFilter = int.tryParse(
    Platform.environment['CLOUD_NOTE_PAGE_INDEX'] ?? '',
  );
  final fontPathOverride = Platform.environment['CLOUD_NOTE_TEXT_FONT_PATH'];
  final textMeasureScaleX = double.tryParse(
    Platform.environment['CLOUD_NOTE_TEXT_MEASURE_SCALE_X'] ?? '',
  );
  final textDrawScaleX = double.tryParse(
    Platform.environment['CLOUD_NOTE_TEXT_DRAW_SCALE_X'] ?? '',
  );
  final textOffsetX = double.tryParse(
    Platform.environment['CLOUD_NOTE_TEXT_OFFSET_X'] ?? '',
  );
  final disableTextKerning =
      Platform.environment['CLOUD_NOTE_DISABLE_TEXT_KERNING'] == 'true';
  final textFontFamily = Platform.environment['CLOUD_NOTE_TEXT_FONT_FAMILY'];
  final diagnosticFont = switch (textFontFamily) {
    'RobotoAndroid36Probe' => 'Roboto-Android36.ttf',
    'RobotoFlexAndroid36Probe' => 'RobotoFlex-Android36.ttf',
    'RobotoStaticAndroid36Probe' => 'Roboto-System.ttf',
    _ => null,
  };

  test(
    'renders every page of every note like the native screenshot',
    () async {
      if (fontPathOverride != null) {
        CloudNoteTextFonts.overridePath = fontPathOverride;
      }
      final useBundledDeviceFont =
          Platform.environment['CLOUD_NOTE_TEXT_BUNDLED'] != 'false';
      await CloudNoteTextFonts.ensureLoaded(
        candidates: const <File>[],
        useBundled: useBundledDeviceFont,
      );
      await _loadFonts(diagnosticFont: diagnosticFont, family: textFontFamily);
      final resolvedFont = textFontFamily == null
          ? CloudNoteTextFonts.current
          : CloudNoteTextFont(
              family: textFontFamily,
              package:
                  const {
                    cloudNoteDefaultFontFamily,
                    'Board Android',
                    'Board Sans',
                    'Board Document',
                  }.contains(textFontFamily)
                  ? 'zy_board_renderer'
                  : null,
              measureScale: textMeasureScaleX ?? 1.04,
              drawScale: textDrawScaleX ?? 1.04,
              offsetX: textOffsetX ?? -0.35,
            );
      final root = Directory(notesRoot!);
      final output = Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'cloud_note_notes_compare',
      );
      await output.create(recursive: true);
      final notes =
          root
              .listSync(followLinks: false)
              .whereType<Directory>()
              .where(
                (note) => noteFilter == null || note.path.endsWith(noteFilter),
              )
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      final failures = <String>[];
      final lines = <String>[];

      for (final note in notes) {
        final noteName = _basename(note.path);
        final document = await CloudNoteLocalDocument.open(note.path);
        debugPrint('note=$noteName pages=${document.pages.length}');
        var pageNumber = 0;
        for (final page in document.pages) {
          pageNumber++;
          if (pageFilter != null && pageNumber - 1 != pageFilter) continue;
          final content = await loadCloudNoteLocalPageContent(page);
          final screenshotBytes = content.screenshot;
          final graph = content.graph;
          if (graph == null || screenshotBytes == null) {
            failures.add(
              '$noteName page $pageNumber: '
              '${graph == null ? 'no snapshot graph' : 'no screenshot'}',
            );
            continue;
          }
          if (!content.canRenderVector) {
            failures.add('$noteName page $pageNumber: vector sources missing');
            continue;
          }
          final images = await loadCloudNotePageImages(
            snapshot: content.snapshot!,
            page: page,
            sourceResolver: content.sourceResolver,
          );
          final original = await _decode(screenshotBytes);
          final rasterizer = CloudNoteSnapshotRasterizer(
            snapshot: content.snapshot!,
            images: images,
            sourceResolver: content.sourceResolver,
            metadata: content.metadata,
            textFont: resolvedFont,
            textMeasureScaleX: textMeasureScaleX,
            textDrawScaleX: textDrawScaleX,
            textOffsetX: textOffsetX,
            disableTextKerning: disableTextKerning,
          );
          final targetSize = ui.Size(
            original.width.toDouble(),
            original.height.toDouble(),
          );
          final intrinsicSize = rasterizer.intrinsicSize;
          final rendered = await rasterizer.render(size: targetSize);
          final originalPixels = await _pixels(original);
          final renderedPixels = await _pixels(rendered);
          final difference = _difference(originalPixels, renderedPixels);
          final foreground = _foregroundMatch(
            originalPixels,
            renderedPixels,
            width: original.width,
            height: original.height,
            backgroundColor:
                content.metadata?.lastBackgroundColorArgb ?? 0xffffffff,
          );
          final label = 'page_${pageNumber.toString().padLeft(2, '0')}';
          final noteOutput = Directory(
            '${output.path}${Platform.pathSeparator}$noteName',
          );
          await noteOutput.create(recursive: true);
          await File(
            '${noteOutput.path}${Platform.pathSeparator}${label}_original.png',
          ).writeAsBytes(screenshotBytes);
          await File(
            '${noteOutput.path}${Platform.pathSeparator}${label}_rendered.png',
          ).writeAsBytes(
            (await rendered.toByteData(
              format: ui.ImageByteFormat.png,
            ))!.buffer.asUint8List(),
          );
          final line =
              '$noteName $label '
              'size=${original.width}x${original.height} '
              'intrinsic=${intrinsicSize.width.toInt()}x${intrinsicSize.height.toInt()} '
              'meanAbsDiff=${difference.meanAbs.toStringAsFixed(2)} '
              'changed=${(difference.changedRatio * 100).toStringAsFixed(2)}% '
              'near=${(difference.nearRatio * 100).toStringAsFixed(2)}% '
              'foreground=${(foreground * 100).toStringAsFixed(2)}%';
          lines.add(line);
          debugPrint(line);
          // Acceptance standard: a page counts as rendered correctly when it
          // paints vector content at the recorded page size, its foreground
          // almost completely overlaps the native screenshot, nearly every
          // pixel stays within eight levels per channel, and only a tiny
          // fraction differs by more than sixteen levels (text antialiasing).
          if (foreground < 0.97) {
            failures.add(
              '$noteName page $pageNumber: foreground '
              '${(foreground * 100).toStringAsFixed(2)}% < 97%',
            );
          }
          if (difference.nearRatio < 0.98) {
            failures.add(
              '$noteName page $pageNumber: near-pixel '
              '${(difference.nearRatio * 100).toStringAsFixed(2)}% < 98%',
            );
          }
          if (difference.changedRatio > 0.01) {
            failures.add(
              '$noteName page $pageNumber: changed pixels '
              '${(difference.changedRatio * 100).toStringAsFixed(2)}% > 1%',
            );
          }
          if (intrinsicSize.width.round() != original.width ||
              intrinsicSize.height.round() != original.height) {
            failures.add(
              '$noteName page $pageNumber: layout '
              '${intrinsicSize.width.toInt()}x${intrinsicSize.height.toInt()} '
              '!= screenshot ${original.width}x${original.height}',
            );
          }
          for (final image in images.values) {
            image.dispose();
          }
          original.dispose();
          rendered.dispose();
        }
      }
      File(
        '${output.path}${Platform.pathSeparator}summary.txt',
      ).writeAsStringSync(lines.join('\n'));
      debugPrint('comparisonImages=${output.path}');
      expect(failures, isEmpty, reason: failures.join('\n'));
    },
    skip: notesRoot == null,
    timeout: const Timeout(Duration(minutes: 20)),
  );
}

Future<void> _loadFonts({String? diagnosticFont, String? family}) async {
  for (final font in {
    cloudNoteDefaultFontFamily: 'BoardCloudNote.ttf',
    'Board Android': 'BoardRoboto.ttf',
    'Board Sans': 'BoardSans.otf',
    'Board Document': 'BoardDocument.otf',
  }.entries) {
    await (FontLoader('packages/zy_board_renderer/${font.key}')..addFont(
          rootBundle.load(
            'packages/zy_board_renderer/assets/fonts/${font.value}',
          ),
        ))
        .load();
  }
  if (diagnosticFont != null && family != null) {
    final fontBytes = await File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'cloud_note_font_probe${Platform.pathSeparator}$diagnosticFont',
    ).readAsBytes();
    await (FontLoader(
      family,
    )..addFont(Future<ByteData>.value(ByteData.sublistView(fontBytes)))).load();
  }
}

String _basename(String path) {
  final normalized = path.replaceAll('\\', '/');
  return normalized.substring(normalized.lastIndexOf('/') + 1);
}

double _foregroundMatch(
  Uint8List expected,
  Uint8List actual, {
  required int width,
  required int height,
  required int backgroundColor,
}) {
  var expectedCount = 0;
  var actualCount = 0;
  var expectedMatched = 0;
  var actualMatched = 0;
  final background = (
    red: (backgroundColor >> 16) & 0xff,
    green: (backgroundColor >> 8) & 0xff,
    blue: backgroundColor & 0xff,
  );

  bool isForeground(Uint8List pixels, int pixel) {
    final offset = pixel * 4;
    return (pixels[offset] - background.red).abs() >= 40 ||
        (pixels[offset + 1] - background.green).abs() >= 40 ||
        (pixels[offset + 2] - background.blue).abs() >= 40;
  }

  bool matchesNearby(Uint8List source, int sourcePixel, Uint8List target) {
    final x = sourcePixel % width;
    final y = sourcePixel ~/ width;
    final sourceOffset = sourcePixel * 4;
    for (var dy = -2; dy <= 2; dy++) {
      final targetY = y + dy;
      if (targetY < 0 || targetY >= height) continue;
      for (var dx = -2; dx <= 2; dx++) {
        final targetX = x + dx;
        if (targetX < 0 || targetX >= width) continue;
        final targetPixel = targetY * width + targetX;
        if (!isForeground(target, targetPixel)) continue;
        final targetOffset = targetPixel * 4;
        if ((source[sourceOffset] - target[targetOffset]).abs() <= 32 &&
            (source[sourceOffset + 1] - target[targetOffset + 1]).abs() <= 32 &&
            (source[sourceOffset + 2] - target[targetOffset + 2]).abs() <= 32) {
          return true;
        }
      }
    }
    return false;
  }

  final pixelCount = width * height;
  for (var pixel = 0; pixel < pixelCount; pixel++) {
    if (isForeground(expected, pixel)) {
      expectedCount++;
      if (matchesNearby(expected, pixel, actual)) expectedMatched++;
    }
    if (isForeground(actual, pixel)) {
      actualCount++;
      if (matchesNearby(actual, pixel, expected)) actualMatched++;
    }
  }
  if (expectedCount == 0 && actualCount == 0) return 1;
  final recall = expectedCount == 0 ? 0.0 : expectedMatched / expectedCount;
  final precision = actualCount == 0 ? 0.0 : actualMatched / actualCount;
  return math.min(recall, precision);
}

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<Uint8List> _pixels(ui.Image image) async => (await image.toByteData(
  format: ui.ImageByteFormat.rawRgba,
))!.buffer.asUint8List();

({double meanAbs, double changedRatio, double nearRatio}) _difference(
  Uint8List expected,
  Uint8List actual,
) {
  var total = 0;
  var changedPixels = 0;
  var nearPixels = 0;
  final pixelCount = expected.length ~/ 4;
  for (var offset = 0; offset < expected.length; offset += 4) {
    var pixelDifference = 0;
    var maxChannel = 0;
    for (var channel = 0; channel < 3; channel++) {
      final difference = (expected[offset + channel] - actual[offset + channel])
          .abs();
      total += difference;
      if (difference > 16) pixelDifference++;
      if (difference > maxChannel) maxChannel = difference;
    }
    if (pixelDifference > 0) changedPixels++;
    if (maxChannel <= 8) nearPixels++;
  }
  return (
    meanAbs: total / (pixelCount * 3),
    changedRatio: changedPixels / pixelCount,
    nearRatio: nearPixels / pixelCount,
  );
}
