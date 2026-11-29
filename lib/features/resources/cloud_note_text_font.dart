import 'dart:io';

import 'package:flutter/services.dart';

/// Text font used to rasterize cloud-note text graphs.
///
/// The Android client draws text with `Paint.getTextPath` using the device's
/// default typeface, and computes baselines from that typeface's metrics. The
/// notes in this repository were created on a HarmonyOS device, whose default
/// typeface is "HarmonyOS Sans SC": its OS/2 typographic metrics (ascent
/// 1.056 em, line height 1.327 em) and Latin advances reproduce the native
/// screenshots, while the previously bundled Roboto Flex is about 4% narrower.
///
/// The regular SC weight ships with `zy_board_renderer` (see
/// `assets/fonts/HarmonyOS-Sans/`, which also keeps the other weights and
/// scripts for reference), so note text no longer depends on the host machine.
/// A different device typeface can still be supplied with
/// `CLOUD_NOTE_TEXT_FONT_PATH` or [CloudNoteTextFonts.overridePath].
class CloudNoteTextFont {
  const CloudNoteTextFont({
    required this.family,
    required this.measureScale,
    required this.drawScale,
    required this.offsetX,
    this.package,
    this.description = '',
  });

  /// Family name registered with Flutter's font loader.
  final String family;

  /// Package that owns [family], for `packages/<package>/` asset families.
  final String? package;

  /// Correction applied when measuring wrapped line widths.
  final double measureScale;

  /// Correction applied when drawing the glyph run.
  final double drawScale;

  /// Horizontal origin correction of the glyph run.
  final double offsetX;

  final String description;

  /// Device typeface family declared by `zy_board_renderer/pubspec.yaml`.
  ///
  /// This is the default before [CloudNoteTextFonts.ensureLoaded] registers the
  /// same font bytes under a runtime family, which keeps widget tests working.
  static const declaredDevice = CloudNoteTextFont(
    family: cloudNoteDeclaredFontFamily,
    measureScale: 1,
    drawScale: 1,
    offsetX: 0,
    package: 'zy_board_renderer',
    description: 'bundled HarmonyOS Sans SC (declared family)',
  );

  /// Device typeface registered from the bundled asset bytes at start-up.
  static const loadedDevice = CloudNoteTextFont(
    family: cloudNoteLoadedFontFamily,
    measureScale: 1,
    drawScale: 1,
    offsetX: 0,
    description: 'bundled HarmonyOS Sans SC (loaded)',
  );

  /// Last-resort font for builds without the bundled device typeface.
  ///
  /// Roboto Flex is about 4% narrower than the device typeface, so it keeps
  /// the empirically tuned measure/draw correction.
  static const fallback = CloudNoteTextFont(
    family: cloudNoteFallbackFontFamily,
    measureScale: 1.04,
    drawScale: 1.04,
    offsetX: -0.35,
    description: 'bundled Roboto Flex',
  );
}

/// Family declared in `zy_board_renderer/pubspec.yaml` for the device typeface.
const cloudNoteDeclaredFontFamily = 'HarmonyOS Sans SC';

/// Runtime family registered from the bundled device font bytes.
const cloudNoteLoadedFontFamily = 'Cloud Note Text';

/// Family of the bundled Roboto Flex fallback asset.
const cloudNoteFallbackFontFamily = 'Board Cloud Note';

/// Asset path of the bundled device typeface.
const cloudNoteDeviceFontAsset =
    'packages/zy_board_renderer/assets/fonts/HarmonyOS-Sans/'
    'HarmonyOS_Sans_SC/HarmonyOS_Sans_SC_Regular.ttf';

/// Asset path of the bundled fallback typeface.
const cloudNoteFallbackFontAsset =
    'packages/zy_board_renderer/assets/fonts/BoardCloudNote.ttf';

/// Resolves and caches the font used for cloud-note text.
///
/// Painting widgets read [current] synchronously; [ensureLoaded] registers the
/// bundled device typeface (or an externally supplied one) at start-up.
abstract final class CloudNoteTextFonts {
  static CloudNoteTextFont _current = CloudNoteTextFont.declaredDevice;
  static bool _loaded = false;
  static String? _overridePath;
  static ByteData? _externalBytes;

  /// Font used by the painter.
  static CloudNoteTextFont get current => _current;

  /// Overrides the device font path, for example from a CLI flag.
  static set overridePath(String? path) => _overridePath = path;

  /// Registers the note text font.
  ///
  /// An externally configured font file wins over the bundled device typeface;
  /// [useBundled] selects between the bundled HarmonyOS Sans SC and the Roboto
  /// Flex fallback. Failures keep the declared-family default so a missing font
  /// can never break note rendering.
  static Future<CloudNoteTextFont> ensureLoaded({
    Iterable<File>? candidates,
    bool useBundled = true,
  }) async {
    final explicit = candidates != null;
    if (_loaded && !explicit) return _current;
    _loaded = true;
    for (final file in candidates ?? _configuredCandidates()) {
      final font = await _loadFile(file);
      if (font != null) {
        _current = font;
        return _current;
      }
    }
    if (useBundled) {
      final loaded = await _loadAsset(
        cloudNoteDeviceFontAsset,
        CloudNoteTextFont.loadedDevice,
      );
      if (loaded) {
        _current = CloudNoteTextFont.loadedDevice;
        return _current;
      }
    }
    final loaded = await _loadAsset(
      cloudNoteFallbackFontAsset,
      CloudNoteTextFont.fallback,
    );
    _current = loaded ? CloudNoteTextFont.fallback : _current;
    return _current;
  }

  /// Font bytes matching [font], for embedding the typeface in a PDF.
  static Future<ByteData?> fontBytesFor(CloudNoteTextFont font) async {
    if (font.family == cloudNoteFallbackFontFamily) {
      return rootBundle.load(cloudNoteFallbackFontAsset);
    }
    if (font.family == cloudNoteLoadedFontFamily) {
      return _externalBytes ?? rootBundle.load(cloudNoteDeviceFontAsset);
    }
    return rootBundle.load(cloudNoteDeviceFontAsset);
  }

  static Future<CloudNoteTextFont?> _loadFile(File file) async {
    try {
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.length < 1024) return null;
      final data = ByteData.sublistView(bytes);
      await _register(cloudNoteLoadedFontFamily, data);
      _externalBytes = data;
      return CloudNoteTextFont(
        family: cloudNoteLoadedFontFamily,
        measureScale: 1,
        drawScale: 1,
        offsetX: 0,
        description: file.path,
      );
    } on FileSystemException {
      return null;
    } on Object {
      // A corrupt or unsupported font must not hide note content.
      return null;
    }
  }

  static Future<bool> _loadAsset(String asset, CloudNoteTextFont font) async {
    try {
      final data = await rootBundle.load(asset);
      await _register(font.family, data);
      return true;
    } on Object {
      return false;
    }
  }

  static Future<void> _register(String family, ByteData data) async {
    await (FontLoader(family)..addFont(Future<ByteData>.value(data))).load();
  }

  static Iterable<File> _configuredCandidates() sync* {
    final override = _overridePath;
    if (override != null && override.isNotEmpty) yield File(override);
    final fromEnvironment = Platform.environment['CLOUD_NOTE_TEXT_FONT_PATH'];
    if (fromEnvironment != null && fromEnvironment.isNotEmpty) {
      yield File(fromEnvironment);
    }
  }
}
