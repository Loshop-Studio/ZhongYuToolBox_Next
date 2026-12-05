import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../lyric/lyric_languages.dart';
import '../lyric/lyric_layout.dart';
import '../lyric/lyric_parser.dart';
import '../lyric/lyric_templates.dart';
import '../native/scene_board_writer.dart';

/// 1:1 port of `src/utils/lyricBoardRenderer.ts` (SuishendaAssistant).
///
/// Same constants, same layout order, same glyph split, same colour/wipe rules
/// and the same command schedule; only the drawing API differs
/// (Canvas2D → Flutter Canvas).
const double lyricPageWidth = 1280;
const double lyricPageHeight = 720;
const double lyricBoardScale = 2;

/// 歌词列起点（源项目 `282`）。
const double _columnTop = 282;
const double w = lyricPageWidth;
const double h = lyricPageHeight;
const double _scale = lyricBoardScale;

class LyricBoardBuild {
  const LyricBoardBuild({
    required this.board,
    required this.lyrics,
    required this.detection,
    required this.notices,
    required this.spriteCount,
    required this.textureCount,
  });

  final NativeBoardFile board;
  final LyricParseResult? lyrics;
  final LyricLanguageDetection? detection;
  final List<String> notices;
  final int spriteCount;
  final int textureCount;
}

class _BoardFont {
  const _BoardFont({
    required this.family,
    required this.fallback,
    required this.weight,
    required this.variation,
  });

  final String? family;
  final List<String> fallback;
  final int weight;
  final double? variation;
}

class _Glyph {
  const _Glyph(
    this.line,
    this.character, {
    this.translation = false,
    this.inactive = false,
    this.whole = false,
    this.wipeLength,
  });

  final int line;
  final int character;
  final bool translation;
  final bool inactive;
  final bool whole;
  final int? wipeLength;
}

class _Sprite {
  _Sprite({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.text,
    this.textSize,
    this.color,
    this.textStroke,
  });

  double x;
  double y;
  double width;
  double height;
  String? text;
  double? textSize;
  int? color;
  double? textStroke;
  Uint8List? png;
}

class LyricBoardRenderer {
  LyricBoardRenderer({
    required this.audio,
    required this.audioExtension,
    required this.durationMs,
    required this.style,
    this.lyricsText,
    this.cover,
    this.title,
    this.artist,
    this.album,
    this.language = const LyricLanguageSelection(),
    this.onProgress,
    this.isCancelled,
  });

  final Uint8List audio;
  final String audioExtension;
  final int durationMs;
  final LyricStyle style;
  final String? lyricsText;
  final Uint8List? cover;
  final String? title;
  final String? artist;
  final String? album;
  final LyricLanguageSelection language;
  final void Function(String stage, double percent)? onProgress;
  final bool Function()? isCancelled;

  LyricTemplate get template => getLyricTemplate(style.templateId);

  void _check() {
    if (isCancelled?.call() ?? false) throw StateError('已取消生成');
  }

  void _report(String stage, double percent) => onProgress?.call(stage, percent);

  _BoardFont _resolveFont() {
    final choice = template.audioOnly ? 'system' : style.fontChoice;
    final weight = style.fontWeight;
    switch (choice) {
      case 'system':
        return _BoardFont(
          family: null,
          fallback: const <String>[],
          weight: 400,
          variation: null,
        );
      case 'harmony':
        return _BoardFont(
          family: 'HarmonyOS Sans SC',
          fallback: const <String>['HarmonyOS Sans SC'],
          weight: weight,
          variation: null,
        );
      default:
        return _BoardFont(
          family: 'Board Inter',
          fallback: const <String>['Board Noto SC', 'HarmonyOS Sans SC'],
          weight: weight,
          variation: (weight == 700 ? 750 : weight == 400 ? 500 : 650).toDouble(),
        );
    }
  }

  Future<LyricBoardBuild> build() async {
    if (durationMs <= 0) throw StateError('音频时长无效，不能生成画板');
    final scene = await _buildScene();
    _check();
    _report('绘制歌词图层', 45);
    await scene.paintAllTextures(onProgress: _report);
    _check();
    _report('生成画板时间轴', 70);
    final events = await scene.buildEvents(progress: _report);
    _check();
    _report('封装画板资源', 88);
    final screenshot = await scene.renderScreenshot();
    _check();
    final board = buildNativeSceneBoard(
      NativeSceneInput(
        width: (w * _scale).round(),
        height: (h * _scale).round(),
        durationMs: durationMs,
        audio: audio,
        audioExtension: audioExtension,
        sprites: scene.outSprites(),
        events: events,
        initialVisible: scene.initialVisible,
        overlays: scene.overlays,
        fixedSprites: scene.fixedSprites,
        background: scene.backgroundPng,
        screenshot: screenshot,
        fps: scene.fps,
        sourceLyrics: lyricsText,
        displayMetadata: scene.metadata(),
      ),
    );
    _report('画板已生成', 100);
    return LyricBoardBuild(
      board: board,
      lyrics: scene.parsed,
      detection: scene.selection.detection,
      notices: scene.selection.notices,
      spriteCount: scene.sprites.length,
      textureCount: scene.textureCount,
    );
  }

  Future<LyricPreview> preparePreview() async {
    if (durationMs <= 0) throw StateError('音频时长无效');
    final scene = await _buildScene();
    final image = await scene.decode(scene.backgroundPng);
    await scene.paintAllTextures();
    // 预览也要画出渐隐遮罩与署名水印，保证所见即所得。
    final overlayImages = <(SceneSprite, ui.Image)>[];
    for (final overlay in scene.overlays) {
      final png = overlay.png;
      if (png == null || png.isEmpty) continue;
      overlayImages.add((overlay, await scene.decode(png)));
    }
    return LyricPreview._(scene, image, durationMs, overlayImages);
  }

  Future<_Scene> _buildScene() async {
    final parsed = template.audioOnly || (lyricsText?.trim().isEmpty ?? true)
        ? null
        : parseLyrics(lyricsText!, audioDurationMs: durationMs);
    if (parsed != null && !parsed.ok) {
      throw StateError(parsed.errors.map((issue) => issue.message).join('\n'));
    }
    final contentLines = withoutLyricCredits(parsed?.lines ?? const <LyricLine>[]);
    final selection = selectLyricLanguages(contentLines, language);
    final lines = template.audioOnly ? <LyricLine>[] : selection.lines;
    if (contentLines.isNotEmpty && lines.isEmpty && !template.audioOnly) {
      throw StateError('当前歌词没有所选语言，请改为原文、自动双语或已有语言。');
    }
    final scene = _Scene(this, parsed, lines, selection);
    await scene.prepare();
    return scene;
  }
}

class _Scene {
  _Scene(this.renderer, this.parsed, this.lines, this.selection);

  final LyricBoardRenderer renderer;
  final LyricParseResult? parsed;
  final List<LyricLine> lines;
  final LyricLanguageResult selection;

  LyricTemplate get template => renderer.template;
  LyricStyle get style => renderer.style;
  int get durationMs => renderer.durationMs;
  bool get high => style.animationFps == 60;
  int get fps => high ? 60 : 30;

  late final _BoardFont font = renderer._resolveFont();
  late final LyricRasterPolicy quality = lyricRasterPolicy(
    requestedWidth: style.rasterPixelWidth,
    quality: style.rasterQuality,
    background: style.backgroundQuality,
  );
  late final double rasterDensity = quality.textureDensity;
  late final double? gridDensity = quality.gridDensity;

  /// 源项目 `loadBoardFont(...).raster`：只有 `system` 走原生文字精灵，
  /// 内置/自定义字体（apple、harmony）才栅格化为位图。
  late final bool raster = !(template.audioOnly || style.fontChoice == 'system');

  late final List<int> ends;
  late final List<int> presentationEnds;
  late final bool simultaneous;
  late final int fadeDuration;
  late final int scrollDuration;
  late final int highlightRate;
  late final double requestedFont;
  late final double requestedGap;
  late final double requestedTranslation;
  late final double backgroundScale;
  late final double fontScale;
  late final double effectiveGap;
  late final double fontSize;
  late final double translationSize;
  late final List<double> lineFonts;
  late final List<double> subFonts;
  late final List<double> lineGaps;
  late final List<List<String>> wrapped;
  late final List<List<String>> translations;
  late final List<double> positions;
  late final List<double> heights;
  late final List<double> advances;
  late final List<int> displayOrder;
  late final List<int> leadIndices;
  late final Map<int, int> leadRanks;
  late final List<int> leadStarts;
  late final Map<String, int> leadSide;

  final List<_Sprite> sprites = <_Sprite>[];
  final List<List<int>> lineSprites = <List<int>>[];
  final List<List<int>> compactSprites = <List<int>>[];
  final List<_Glyph> glyphs = <_Glyph>[];
  final List<SceneSprite> fixedSprites = <SceneSprite>[];
  final List<SceneSprite> overlays = <SceneSprite>[];
  final List<int> initialVisible = <int>[];

  final Map<String, Uint8List> _textures = <String, Uint8List>{};
  Uint8List backgroundPng = Uint8List(0);

  List<int> _initialMembers = <int>[];
  List<double> _initialOffsets = <double>[];
  double _initialAnchorShift = 0;

  int get textureCount => _textures.length;

  double get _textWidth => template.width;
  double get _x => template.x;

  // -------------------------------------------------------------------------
  // Measurement
  // -------------------------------------------------------------------------

  TextStyle _style(double size, int color, {double stroke = 0}) => TextStyle(
    fontSize: size,
    height: 1.0,
    leadingDistribution: TextLeadingDistribution.even,
    fontFamily: font.family,
    fontFamilyFallback: font.fallback,
    fontWeight: FontWeight.values[((font.weight ~/ 100) - 1).clamp(0, 8)],
    fontVariations: font.variation == null
        ? null
        : <FontVariation>[FontVariation('wght', font.variation!)],
    color: stroke > 0 ? null : Color(color),
    foreground: stroke > 0
        ? (Paint()
            ..color = Color(color)
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeJoin = StrokeJoin.round)
        : null,
  );

  TextPainter painter(String text, double size, {int color = 0xFFFFFFFF, double stroke = 0}) =>
      TextPainter(
        text: TextSpan(text: text, style: _style(size, color, stroke: stroke)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

  double measure(String text, double size) => painter(text, size).width;

  List<String> wrap(String text, double size) =>
      wrapLyricText(text, (value) => measure(value, size), _textWidth);

  static final RegExp _pieceRe = RegExp(
    r"[\p{Script=Latin}\p{M}\p{N}]+(?:['’\-][\p{Script=Latin}\p{M}\p{N}]+)*|[^\p{Script=Latin}\p{M}\p{N}]",
    unicode: true,
  );

  static final RegExp _joiningRe = RegExp(
    r'[\p{Script=Arabic}\p{Script=Devanagari}\p{Script=Hebrew}\p{Script=Thai}]',
    unicode: true,
  );

  /// 源项目 `const dim = raster ? fromHex(accent,100) : fromHex(dim,160)`。
  int dimColor({required bool translation}) => raster
      ? argbFromHex(hexFromArgb(template.accent), alpha: 100)
      : argbFromHex(hexFromArgb(template.dim), alpha: 160);

  int litColor(int line) {
    if (template.align == LyricAlign.duet && line.isOdd) {
      return argbFromHex('#ffd5ea');
    }
    final custom = style.highlightColor.trim();
    if (RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(custom)) return argbFromHex(custom);
    return template.accent;
  }

  // -------------------------------------------------------------------------
  // Layout (createLyricBoard before the canvas work)
  // -------------------------------------------------------------------------

  Future<void> prepare() async {
    ends = lyricLineEnds(lines, durationMs);
    simultaneous =
        hasSimultaneousLyrics(lines, ends) || lines.any((line) => line.isBG);
    fadeDuration = style.lyricFadeDuration;
    presentationEnds = lyricPresentationEnds(lines, ends, durationMs);
    highlightRate = style.highlightRate.clamp(8, high ? 20 : 12);
    scrollDuration = style.scrollDuration ?? template.scrollDuration;
    requestedFont = style.fontSize ?? template.fontSize;
    requestedGap = style.lineGap ?? template.lineGap;
    requestedTranslation = style.translationSize ?? template.translationSize;
    backgroundScale = style.backgroundFontScale.clamp(.5, .85);
    leadIndices = <int>[
      for (var i = 0; i < lines.length; i++)
        if (!lines[i].isBG) i,
    ];
    leadRanks = <int, int>{
      for (var rank = 0; rank < leadIndices.length; rank++) leadIndices[rank]: rank,
    };
    leadStarts = <int>[for (final index in leadIndices) lines[index].time];

    double fontRatio(int index) => lines[index].isBG ? backgroundScale : 1;
    double subRatio(int index) => lines[index].isBG ? .8 : 1;

    var scale = 1.0;
    var gap = requestedGap;
    if (simultaneous) {
      final layoutTimes = <int>{
        0,
        for (final line in lines) line.time,
        for (final end in ends) end,
        for (final end in presentationEnds) end,
        for (final end in presentationEnds) end + fadeDuration,
      }.where((time) => time < durationMs).toList();
      final layoutGroups = <List<int>>[
        for (final time in layoutTimes)
          lyricLayoutMembers(
            lines,
            activeLyricLines(lines, presentationEnds, time),
            <int>[
              for (var index = 0; index < lines.length; index++)
                if (lines[index].time <= time &&
                    presentationEnds[index] <= time &&
                    time < presentationEnds[index] + fadeDuration)
                  index,
            ],
          ),
      ];
      final maxDisplayed = math.max(
        1,
        layoutGroups.fold<int>(0, (best, group) => math.max(best, group.length)),
      );
      gap = math.min(requestedGap, (h - 64 + 26) / maxDisplayed);
      for (var attempt = 0; attempt < 24; attempt++) {
        final sized = <double>[
          for (var index = 0; index < lines.length; index++)
            () {
              final f = requestedFont * scale * fontRatio(index);
              final s = requestedTranslation * scale * subRatio(index);
              final rows = wrap(lines[index].text, f).length;
              final subRows = _translationTexts(index).fold<int>(
                0,
                (total, text) => total + wrap(text, s).length,
              );
              return rows * (f + 10) + subRows * (s + 14) + 12;
            }(),
        ];
        final height = layoutGroups.fold<double>(
          0,
          (best, group) => math.max(
            best,
            group.fold<double>(0, (sum, index) => sum + math.max(gap, sized[index] + 26)) -
                26,
          ),
        );
        if (height <= h - 64) break;
        scale *= math.min(.9, (h - 64) / height);
      }
    }
    fontScale = scale;
    effectiveGap = gap;
    fontSize = requestedFont * scale;
    translationSize = requestedTranslation * scale;
    lineFonts = <double>[for (var i = 0; i < lines.length; i++) fontSize * fontRatio(i)];
    subFonts = <double>[for (var i = 0; i < lines.length; i++) translationSize * subRatio(i)];
    lineGaps = <double>[
      for (var i = 0; i < lines.length; i++)
        lines[i].isBG ? effectiveGap * .6 : effectiveGap,
    ];

    wrapped = <List<String>>[
      for (var i = 0; i < lines.length; i++) wrap(lines[i].text, lineFonts[i]),
    ];
    translations = <List<String>>[
      for (var i = 0; i < lines.length; i++) <String>[
        for (final text in _translationTexts(i)) ...wrap(text, subFonts[i]),
      ],
    ];
    displayOrder = lyricDisplayOrder(lines, <int>[
      for (var i = 0; i < lines.length; i++) i,
    ]);
    positions = List<double>.filled(lines.length, 0);
    heights = List<double>.filled(lines.length, 0);
    advances = List<double>.filled(lines.length, 0);
    final sides = <String, int>{};
    var sideNumber = 0;
    for (final index in displayOrder) {
      final group = lines[index].vocalGroup;
      if (!lines[index].isBG && group != null) sides[group] = sideNumber++;
    }
    leadSide = sides;
    var cursor = 0.0;
    for (final index in displayOrder) {
      positions[index] = cursor;
      final height =
          wrapped[index].length * (lineFonts[index] + 10) +
          translations[index].length * (subFonts[index] + 14) +
          12;
      heights[index] = height;
      if (!lines[index].isBG) {
        cursor += math.max(lineGaps[index], height + 26);
      }
    }
    for (var i = 0; i < lines.length; i++) {
      advances[i] = math.max(lineGaps[i], heights[i] + 26);
    }
    await _paintBackground();
    await _buildDecorations();
    _buildSprites();
  }

  List<String> _translationTexts(int index) {
    if (!style.showTranslations) return const <String>[];
    final line = lines[index];
    if (line.translations != null && line.translations!.isNotEmpty) {
      return line.translations!;
    }
    return line.translation == null ? const <String>[] : <String>[line.translation!];
  }

  int _side(int index) => lines[index].vocalGroup == null
      ? index
      : (leadSide[lines[index].vocalGroup] ?? index);

  double _rowX(String text, double size, int line) {
    final width = measure(text, size);
    final align = template.align == LyricAlign.duet
        ? (_side(line).isEven ? LyricAlign.left : LyricAlign.right)
        : template.align;
    return switch (align) {
      LyricAlign.center => _x + (_textWidth - width) / 2,
      LyricAlign.right => _x + _textWidth - width,
      _ => _x,
    };
  }

  // -------------------------------------------------------------------------
  // Sprites (the glyph loop)
  // -------------------------------------------------------------------------

  void _buildSprites() {
    for (var i = 0; i < lines.length; i++) {
      lineSprites.add(<int>[]);
      compactSprites.add(<int>[]);
    }
    // 文字精灵（system 字体）带描边参数；栅格精灵的描边烘焙进位图。
    final stroke = raster ? null : style.textStroke * _scale;
    _Sprite textSprite({
      required double x,
      required double y,
      required double width,
      required double height,
      required String text,
      required double textSize,
      required int color,
    }) => _Sprite(
      x: x,
      y: y,
      width: width,
      height: height,
      text: text,
      textSize: textSize,
      color: color,
      textStroke: stroke,
    );
    for (var i = 0; i < lines.length; i++) {
      final lineFont = lineFonts[i];
      final subFont = subFonts[i];
      var character = 0;
      for (var row = 0; row < wrapped[i].length; row++) {
        final text = wrapped[i][row];
        final natural = measure(text, lineFont);
        final rowFont = math.min(lineFont, lineFont * _textWidth / math.max(1, natural));
        var x = _rowX(text, rowFont, i);
        final rowY = (_columnTop + positions[i] + row * (lineFont + 10)) * _scale;
        compactSprites[i].add(sprites.length);
        glyphs.add(_Glyph(i, 0, inactive: true));
        sprites.add(
          textSprite(
            x: x * _scale,
            y: rowY,
            width: _textWidth * _scale,
            height: (lineFont + 24) * _scale,
            text: text,
            textSize: rowFont * _scale,
            color: dimColor(translation: false),
          ),
        );
        final hasWords = lines[i].words != null && lines[i].words!.isNotEmpty;
        if (_joiningRe.hasMatch(text) || !style.wordLevel || !hasWords) {
          lineSprites[i].add(sprites.length);
          glyphs.add(_Glyph(i, character, whole: true));
          sprites.add(
            textSprite(
              x: x * _scale,
              y: rowY,
              width: _textWidth * _scale,
              height: (lineFont + 24) * _scale,
              text: text,
              textSize: rowFont * _scale,
              color: dimColor(translation: false),
            ),
          );
          character += text.runes.length;
          continue;
        }
        var prefix = '';
        final startX = x;
        final pieces = raster
            ? _pieceRe.allMatches(text).map((match) => match.group(0)!).toList()
            : <String>[for (final rune in text.runes) String.fromCharCode(rune)];
        for (final piece in pieces) {
          if (RegExp(r'^\s+$', unicode: true).hasMatch(piece)) {
            prefix += piece;
            x = startX + measure(prefix, rowFont);
            character += piece.runes.length;
            continue;
          }
          final width = measure('$prefix$piece', rowFont) - measure(prefix, rowFont);
          lineSprites[i].add(sprites.length);
          glyphs.add(
            _Glyph(
              i,
              character,
              wipeLength: raster ? piece.runes.length : null,
            ),
          );
          sprites.add(
            textSprite(
              x: x * _scale,
              y: rowY,
              width: math.max(width + 4, rowFont * 1.5) * _scale,
              height: (lineFont + 24) * _scale,
              text: piece,
              textSize: rowFont * _scale,
              color: dimColor(translation: false),
            ),
          );
          prefix += piece;
          x = startX + measure(prefix, rowFont);
          character += piece.runes.length;
        }
      }
      for (var t = 0; t < translations[i].length; t++) {
        final text = translations[i][t];
        final natural = measure(text, subFont);
        final rowSize = math.min(subFont, subFont * _textWidth / math.max(1, natural));
        final x = _rowX(text, rowSize, i);
        lineSprites[i].add(sprites.length);
        compactSprites[i].add(sprites.length);
        glyphs.add(_Glyph(i, 0, translation: true, whole: true));
        sprites.add(
          textSprite(
            x: x * _scale,
            y: (_columnTop +
                    positions[i] +
                    wrapped[i].length * (lineFont + 10) +
                    7 +
                    t * (subFont + 14)) *
                _scale,
            width: _textWidth * _scale,
            height: (subFont + 16) * _scale,
            text: text,
            textSize: rowSize * _scale,
            color: dimColor(translation: true),
          ),
        );
      }
    }
  }

  // -------------------------------------------------------------------------
  // Colours and wipe
  // -------------------------------------------------------------------------

  double _quantize(double value, int levels) =>
      (value.clamp(0.0, 1.0) * levels).round() / levels;

  /// 源项目 `quantize`：栅格纹理量化到 8/32 级，文字精灵保留连续值。
  double _quant(double value, int levels) =>
      raster ? _quantize(value, levels) : value.clamp(0.0, 1.0);

  int _finish(int value, double visibility) {
    final alpha = (((value >>> 24) * visibility).round()).clamp(0, 255);
    return ((alpha << 24) | (value & 0xffffff)).toSigned(32);
  }

  double _highlightFraction(int lineIndex, int time, int end) {
    final line = lines[lineIndex];
    final words = line.words;
    if (!style.wordLevel || words == null || words.isEmpty) return 1;
    if (words.any((word) => word.time == null)) return 1;
    var lit = 0.0, total = 0.0;
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      final length = word.text.runes.length;
      final start = word.time!;
      final finish = word.endTime ??
          (i + 1 < words.length ? words[i + 1].time : null) ??
          math.min(end, start + 1600);
      lit += length * ((time - start) / math.max(1, finish - start)).clamp(0.0, 1.0);
      total += length;
    }
    return total == 0 ? 1 : lit / total;
  }

  int glyphColor(int index, int active, int time, Set<int> activeSet, Set<int> fadingSet) {
    final glyph = glyphs[index];
    final line = lines[glyph.line];
    final dim = dimColor(translation: glyph.translation);
    final lit = glyph.translation ? template.accent : litColor(glyph.line);
    final levels = high ? 32 : 8;
    double visibility;
    if (line.isBG) {
      visibility = fadeDuration > 0
          ? _quant(
              math.min(
                (time - line.time) / fadeDuration,
                1 - math.max(0, time - ends[glyph.line]) / fadeDuration,
              ),
              levels,
            )
          : 1;
    } else if (activeSet.contains(glyph.line)) {
      visibility = 1;
    } else if (fadingSet.contains(glyph.line)) {
      visibility = _quant(
        1 - (time - presentationEnds[glyph.line]) / fadeDuration,
        levels,
      );
    } else {
      visibility = _quant(
        lineVisibilityOpacity(
          leadRanks[glyph.line] ?? 0,
          leadStarts,
          time,
          fadeDuration,
        ),
        levels,
      );
    }
    if (!activeSet.contains(glyph.line) || glyph.inactive) {
      final endedAt = presentationEnds[glyph.line];
      final leaving = fadeDuration > 0
          ? _quant(1 - (time - endedAt) / fadeDuration, levels)
          : 0.0;
      return _finish(
        time >= endedAt && time < endedAt + fadeDuration
            ? mixTextColor(dim, lit, leaving)
            : dim,
        visibility,
      );
    }
    final activation = fadeDuration > 0
        ? _quant((time - lines[glyph.line].time) / fadeDuration, levels)
        : 1.0;
    if (glyph.translation) {
      return _finish(mixTextColor(dim, lit, activation), visibility);
    }
    final count = line.text.runes.length;
    final fraction = _highlightFraction(glyph.line, time, ends[glyph.line]);
    final progress = glyph.whole
        ? 1.0
        : (fraction * count - glyph.character).clamp(0.0, 1.0);
    final p = raster ? _quantize(progress, high ? 64 : 16) : progress.clamp(0.0, 1.0);
    final from = template.dim;
    final to = argbFromHex(hexFromArgb(litColor(glyph.line)));
    return _finish(mixTextColor(from, to, p), activation);
  }

  double? wipeProgress(int index, int active, int time, Set<int> activeSet, Set<int> fadingSet) {
    final glyph = glyphs[index];
    final wipeLength = glyph.wipeLength;
    if (wipeLength == null) return null;
    if (!activeSet.contains(glyph.line) && !fadingSet.contains(glyph.line)) {
      return 0;
    }
    final lit = _highlightFraction(glyph.line, time, ends[glyph.line]) *
        lines[glyph.line].text.runes.length;
    final levels = high ? 64 : 16;
    return _quantize((lit - glyph.character) / wipeLength, levels);
  }

  // -------------------------------------------------------------------------
  // Textures
  // -------------------------------------------------------------------------

  Future<Uint8List> texture(int index, int color, double? wipe) {
    final key = '$index|$color|${wipe?.toStringAsFixed(3) ?? 'x'}';
    final cached = _textures[key];
    if (cached != null) return Future<Uint8List>.value(cached);
    return _renderTexture(index, color, wipe, key);
  }

  Future<Uint8List> _renderTexture(int index, int color, double? wipe, String key) async {
    final sprite = sprites[index];
    final density = rasterDensity;
    final width = math.max(1, (sprite.width * density).round());
    final height = math.max(1, (sprite.height * density).round());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
    final size = (sprite.textSize ?? 0) * density;
    const pad = 2.0;
    final painter = this.painter(sprite.text ?? '', size, color: color);
    canvas.save();
    if (wipe != null && wipe > 0 && wipe < 1) {
      canvas.clipRect(
        ui.Rect.fromLTWH(0, 0, pad + (width - pad * 2) * wipe, height.toDouble()),
      );
    }
    painter.paint(canvas, const Offset(pad, pad));
    canvas.restore();
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    final bytes = data!.buffer.asUint8List();
    _textures[key] = bytes;
    return bytes;
  }

  /// Rasterises every layer with its t=0 colour so a later REBUILD always has a
  /// bitmap (the receiver swaps images, it never rasterises text).
  Future<void> paintAllTextures({
    void Function(String stage, double percent)? onProgress,
  }) async {
    // 首帧按“淡入已完成”取色：源项目 t=0 时整屏 alpha=0，播放器里会先空一屏，
    // 暂停/快照状态看起来就像“没有字幕”。这里预热到淡入结束时刻。
    final paintFloor = math.min(fadeDuration, 400);
    if (!raster) {
      // 文字精灵由原生播放器绘制，不生成任何位图。
      final active = activeLyricLines(lines, presentationEnds, paintFloor).toSet();
      for (var i = 0; i < sprites.length; i++) {
        sprites[i].color = glyphColor(i, 0, paintFloor, active, <int>{});
      }
      return;
    }
    final active = activeLyricLines(lines, presentationEnds, paintFloor).toSet();
    final fading = <int>{};
    for (var i = 0; i < sprites.length; i++) {
      final color = glyphColor(i, 0, paintFloor, active, fading);
      sprites[i].color = color;
      sprites[i].png = await texture(i, color, null);
      if (onProgress != null && i % 24 == 0) {
        onProgress('绘制歌词图层', 45 + 25 * i / math.max(1, sprites.length));
      }
    }
  }

  // -------------------------------------------------------------------------
  // Timeline
  // -------------------------------------------------------------------------

  Set<int> _displaySet(Set<int> active, Set<int> fading) =>
      lyricLayoutMembers(lines, active.toList(), fading.toList()).toSet();

  List<int> visibleAt(Set<int> displayed, int latest) {
    final context = lyricContextMembers(lines, displayed, latest);
    return <int>[
      for (final line in context)
        ...(displayed.contains(line) ? lineSprites[line] : compactSprites[line]),
    ];
  }

  Future<List<SceneEvent>> buildEvents({
    void Function(String stage, double percent)? progress,
  }) async {
    var active = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].time <= 0) active = i;
    }
    var activeSet = activeLyricLines(lines, presentationEnds, 0).toSet();
    var fadingSet = <int>{};
    final initialDisplayed = _displaySet(activeSet, fadingSet);
    _initialMembers = lyricDisplayOrder(lines, initialDisplayed.toList());
    final initialLayout = packLyricMembers(
      lines,
      displayOrder,
      positions,
      advances,
      _initialMembers,
    );
    _initialOffsets = initialLayout.offsets;
    _initialAnchorShift = _initialMembers.length > 1
        ? math.max(32.0, (h - initialLayout.height) / 2) - _columnTop
        : 0;
    for (var i = 0; i < sprites.length; i++) {
      sprites[i].y += (_initialAnchorShift + _initialOffsets[glyphs[i].line]) * _scale;
    }
    initialVisible.addAll(visibleAt(initialDisplayed, active));

    final frameTimes = <int>{};
    final textureTimes = <int>{};
    void addTime(int time) {
      if (time >= 0 && time < durationMs) frameTimes.add(time);
    }

    void addTextureTime(num value) {
      final rounded = value.round();
      if (rounded >= 0 && rounded < durationMs) textureTimes.add(rounded);
    }

    addTime(0);
    final bar = _progressBar();
    final progressTimes = <int>{};
    var lastProgressTime = 0;
    if (bar != null) {
      for (var time = 0; time < durationMs; time += 100) {
        addTime(time);
        progressTimes.add(time);
      }
      var frame = (durationMs * fps / 1000).ceil() - 1;
      while (frame > 0 && (frame * 1000 / fps).round() >= durationMs) {
        frame--;
      }
      lastProgressTime = (frame * 1000 / fps).round();
      if (lastProgressTime > 0) {
        addTime(lastProgressTime);
        progressTimes.add(lastProgressTime);
      }
    }

    void addAnimationFrames(int start, int end) {
      for (var frame = (start * fps / 1000).ceil(); frame * 1000 / fps <= end; frame++) {
        addTime((frame * 1000 / fps).round());
      }
    }

    void addTextureFrames(int start, int end) {
      final interval = 1000 / highlightRate;
      for (var tick = (math.max(0, start) / interval).ceil(); tick * interval <= end; tick++) {
        addTextureTime((tick * interval).round());
      }
      addTime(math.max(0, start));
      addTime(end);
      addTextureTime((end / interval).ceil() * interval);
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final end = presentationEnds[i];
      final singingEnd = ends[i];
      addTime(line.time);
      addTime(singingEnd);
      if (raster) {
        addTextureTime((singingEnd * highlightRate / 1000).ceil() * 1000 / highlightRate);
      }
      addTime(end);
      addAnimationFrames(end, math.min(durationMs, end + scrollDuration));
      if (fadeDuration > 0) {
        addTime(end + fadeDuration);
        addAnimationFrames(end + fadeDuration, math.min(durationMs, end + fadeDuration + scrollDuration));
        if (raster) {
          addTextureFrames(end, end + fadeDuration);
        } else {
          addAnimationFrames(end, end + fadeDuration);
        }
      }
      addAnimationFrames(line.time, math.min(end, line.time + scrollDuration));
      addTime(math.min(end, line.time + scrollDuration));
      if (fadeDuration > 0) {
        if (raster) {
          addTextureFrames(line.time, line.time + fadeDuration);
          addTextureFrames(line.time - fadeDuration, line.time);
        } else {
          addAnimationFrames(line.time, math.min(durationMs, line.time + fadeDuration));
          addAnimationFrames(math.max(0, line.time - fadeDuration), line.time);
        }
      }
      if (style.wordLevel) {
        final words = line.words ?? const <LyricWord>[];
        for (var k = 0; k < words.length; k++) {
          final word = words[k];
          if (word.time == null) continue;
          final finish = math.min(
            singingEnd,
            word.endTime ?? (k + 1 < words.length ? words[k + 1].time : null) ?? word.time! + 1600,
          );
          if (raster) {
            final interval = 1000 / highlightRate;
            for (var frame = (word.time! / interval).ceil(); frame * interval <= finish; frame++) {
              addTextureTime((frame * interval).round());
            }
          } else {
            addAnimationFrames(word.time!, finish);
          }
          addTime(word.time!);
          addTime(finish);
          if (raster) {
            addTextureTime((finish * highlightRate / 1000).ceil() * 1000 / highlightRate);
          }
        }
      }
    }
    if (fadeDuration > 0) addTextureFrames(0, fadeDuration);
    if (raster) {
      for (var tick = 0; tick * 1000 / highlightRate < durationMs; tick++) {
        addTextureTime((tick * 1000 / highlightRate).round());
      }
    }

    final schedule = <int>{...frameTimes, ...textureTimes}.toList()..sort();
    final events = <SceneEvent>[];
    final currentColors = <int>[for (final sprite in sprites) sprite.color ?? -1];
    final currentWipes = <double?>[
      for (var i = 0; i < sprites.length; i++)
        wipeProgress(i, active, math.min(fadeDuration, 400), activeSet, fadingSet),
    ];
    var lastScroll = 0.0;
    var motionStart = 0;
    var motionFrom = 0.0;
    var motionTarget = 0.0;
    var progressOffset = 0.0;
    final lineOffsets = List<double>.filled(lines.length, 0);
    final offsetFrom = List<double>.filled(lines.length, 0);
    final offsetTarget = List<double>.filled(lines.length, 0);
    final spriteOffsets = List<double>.filled(sprites.length, 0);
    var previousVisible = <int>[...initialVisible];

    for (var k = 0; k < schedule.length; k++) {
      renderer._check();
      final time = schedule[k];
      final oldSet = activeSet;
      final oldDisplayed = _displaySet(activeSet, fadingSet);
      while (active + 1 < lines.length && lines[active + 1].time <= time) {
        active++;
      }
      activeSet = activeLyricLines(lines, presentationEnds, time).toSet();
      fadingSet = simultaneous && fadeDuration > 0
          ? <int>{
              for (var i = 0; i < lines.length; i++)
                if (lines[i].time <= time &&
                    presentationEnds[i] <= time &&
                    time < presentationEnds[i] + fadeDuration)
                  i,
            }
          : <int>{};
      final displayed = _displaySet(activeSet, fadingSet);
      final changed = displayed.length != oldDisplayed.length ||
          !displayed.containsAll(oldDisplayed);
      final visible = changed ? visibleAt(displayed, active) : previousVisible;
      final offsets = <SceneOffset>[];
      double? scrollY;

      if (active >= 0 && (displayed.isNotEmpty || leadIndices.isNotEmpty)) {
        final members = displayed.isNotEmpty
            ? lyricDisplayOrder(lines, displayed.toList())
            : lyricContextMembers(lines, displayed, active).take(1).toList();
        final layout = packLyricMembers(lines, displayOrder, positions, advances, members);
        for (var line = 0; line < lines.length; line++) {
          offsetTarget[line] = (layout.offsets[line] - _initialOffsets[line]) * _scale;
        }
        final first = layout.first;
        final desired = first < 0
            ? 0.0
            : -((positions[first] +
                      (members.length > 1
                          ? _columnTop - math.max(32.0, (h - layout.height) / 2)
                          : 0) +
                      _initialAnchorShift) *
                  _scale);
        if (changed || desired != motionTarget) {
          motionFrom = lastScroll;
          motionTarget = desired;
          motionStart = time;
          for (var line = 0; line < lines.length; line++) {
            offsetFrom[line] = lineOffsets[line];
            if (activeSet.contains(line) && !oldSet.contains(line)) {
              offsetFrom[line] = offsetTarget[line];
            }
          }
        }
        final raw = scrollDuration <= 0
            ? 1.0
            : ((time - motionStart) / scrollDuration).clamp(0.0, 1.0);
        final eased = 1 - math.pow(1 - raw, 3).toDouble();
        var nextScroll = motionFrom + (motionTarget - motionFrom) * eased;
        if (gridDensity != null) {
          nextScroll = (nextScroll * gridDensity!).round() / gridDensity!;
        }
        if (nextScroll != lastScroll) {
          scrollY = nextScroll;
          lastScroll = nextScroll;
        }
        for (var line = 0; line < lines.length; line++) {
          lineOffsets[line] = offsetFrom[line] + (offsetTarget[line] - offsetFrom[line]) * eased;
        }
        for (final index in visible) {
          final offset = lineOffsets[glyphs[index].line];
          if (offset != spriteOffsets[index]) {
            offsets.add(SceneOffset(index, offset));
            spriteOffsets[index] = offset;
          }
        }
      }

      final changes = <SceneChange>[];
      if (!raster || textureTimes.contains(time)) {
        final colorTime = math.max(time, math.min(fadeDuration, 400));
        final paintActive = activeLyricLines(lines, presentationEnds, colorTime).toSet();
        final paintFading = simultaneous && fadeDuration > 0
            ? <int>{
                for (var i = 0; i < lines.length; i++)
                  if (lines[i].time <= colorTime &&
                      presentationEnds[i] <= colorTime &&
                      colorTime < presentationEnds[i] + fadeDuration)
                    i,
              }
            : <int>{};
        final targets = <int>{...visible, for (final line in oldSet) ...lineSprites[line]};
        for (final index in targets) {
          final color = glyphColor(index, active, colorTime, paintActive, paintFading);
          final wipe = wipeProgress(index, active, colorTime, paintActive, paintFading);
          if (color != currentColors[index] || wipe != currentWipes[index]) {
            currentColors[index] = color;
            currentWipes[index] = wipe;
            changes.add(
              raster
                  ? SceneChange.image(index, await texture(index, color, wipe))
                  : SceneChange.color(index, color),
            );
          }
        }
      }

      final fixed = <SceneFixedOffset>[];
      if (bar != null && progressTimes.contains(time)) {
        final density = gridDensity ?? .5;
        final offset = time == lastProgressTime && time > 0
            ? bar.width * _scale
            : ((bar.width * _scale * time / durationMs) * density).round() / density;
        if (offset != progressOffset) {
          fixed.add(SceneFixedOffset(0, x: offset));
          progressOffset = offset;
        }
      }

      if (changed || scrollY != null || offsets.isNotEmpty || changes.isNotEmpty || fixed.isNotEmpty) {
        events.add(
          SceneEvent(
            timeMs: time,
            visible: changed ? visible : null,
            scrollY: scrollY,
            offsets: offsets,
            fixedOffsets: fixed,
            changes: changes,
          ),
        );
      }
      previousVisible = visible;
      if (k % 30 == 0) {
        progress?.call(
          '生成 ${fps}fps 目标原生文字画板 ${k + 1}/${schedule.length}',
          45 + 40 * (k + 1) / math.max(1, schedule.length),
        );
      }
    }
    return events;
  }

  // -------------------------------------------------------------------------
  // Background and decoration layers
  // -------------------------------------------------------------------------

  ({double x, double y, double width, double height})? _progressBar() {
    if (template.audioOnly) return null;
    final titleX = template.cover.titleX ?? template.cover.x;
    final titleY = template.cover.titleY ?? template.cover.y + template.cover.size + 55;
    final offset = _album.isNotEmpty ? 78 : (_artist.isNotEmpty ? 43 : 0);
    return (
      x: titleX,
      y: math.min(
        h - 22,
        math.max(template.cover.size < 100 ? 132 : 0, titleY + offset + (template.cover.size < 100 ? 18 : 44)),
      ),
      width: math.min(
        template.cover.titleWidth ?? template.cover.size + 20,
        template.cover.size < 100 ? 420 : template.cover.size,
      ),
      height: 4,
    );
  }

  String get _title => renderer.title ?? parsed?.meta['ti'] ?? '';
  String get _artist => renderer.artist ?? parsed?.meta['ar'] ?? '';
  String get _album => renderer.album ?? parsed?.meta['al'] ?? '';

  Future<ui.Image> decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    return (await codec.getNextFrame()).image;
  }

  Future<void> _paintBackground() async {
    final width = (w * _scale).round();
    final height = (h * _scale).round();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
    canvas.scale(_scale);
    final page = ui.Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(page, Paint()..color = Color(template.background));
    ui.Image? coverImage;
    if (!template.audioOnly && renderer.cover != null) {
      coverImage = await decode(renderer.cover!);
      if (!template.paper) {
        final blur = style.backgroundBlur ?? template.backgroundBlur;
        final scale = math.max((w + 80) / coverImage.width, (h + 80) / coverImage.height);
        final cw = coverImage.width * scale, ch = coverImage.height * scale;
        final alpha = template.photoOpacity ?? 1.0;
        if (blur > 0) {
          canvas.saveLayer(
            page,
            Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          );
        }
        canvas.drawImageRect(
          coverImage,
          ui.Rect.fromLTWH(0, 0, coverImage.width.toDouble(), coverImage.height.toDouble()),
          ui.Rect.fromLTWH((w - cw) / 2, (h - ch) / 2, cw, ch),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Color.fromRGBO(255, 255, 255, alpha),
        );
        if (blur > 0) canvas.restore();
        canvas.drawRect(
          page,
          Paint()..color = Color(0xFF080C16).withValues(alpha: style.backgroundShade ?? template.backgroundShade),
        );
      }
      _drawArtwork(canvas, coverImage);
    } else if (!template.audioOnly) {
      canvas.drawRect(
        page,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            const Offset(w, h),
            <Color>[
              Color(template.background),
              Color(template.paper || template.id == 'daylight' ? template.background : 0xFF111D2C),
            ],
          ),
      );
      _drawArtwork(canvas, null);
    }
    if (!template.audioOnly) {
      final titleX = template.cover.titleX ?? template.cover.x;
      final titleY = template.cover.titleY ?? template.cover.y + template.cover.size + 55;
      final titleWidth = template.cover.titleWidth ?? template.cover.size + 20;
      _fillText(canvas, _title, titleX, titleY, 28, template.accent, titleWidth);
      if (_artist.isNotEmpty) {
        _fillText(canvas, _artist, titleX, titleY + 43, 23, template.dim, titleWidth);
      }
      if (_album.isNotEmpty) {
        _fillText(canvas, _album, titleX, titleY + 78, 19, template.dim, titleWidth);
      }
      final bar = _progressBar();
      if (bar != null) {
        canvas.save();
        canvas.translate(bar.x, bar.y);
        _drawBar(canvas, 0, 0, bar.width, bar.height, Color(template.accent).withValues(alpha: .2));
        canvas.restore();
      }
    }
    coverImage?.dispose();
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    backgroundPng = data!.buffer.asUint8List();
  }

  void _fillText(Canvas canvas, String text, double x, double baselineY, double size, int color, double maxWidth) {
    if (text.isEmpty) return;
    final base = painter(text, size, color: color);
    final painterWithWidth = TextPainter(
      text: TextSpan(text: text, style: _style(size, color)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    final baseline = painterWithWidth.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    painterWithWidth.paint(canvas, Offset(x, baselineY - baseline));
    base.dispose();
  }

  void _drawBar(Canvas canvas, double x, double y, double width, double height, Color color) {
    canvas.drawLine(
      Offset(x + height / 2, y + height / 2),
      Offset(x + width - height / 2, y + height / 2),
      Paint()
        ..color = color
        ..strokeWidth = height
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawArtwork(Canvas canvas, ui.Image? image) {
    final box = template.cover;
    if (box.size <= 0) return;
    final rect = ui.Rect.fromLTWH(box.x, box.y, box.size, box.size);
    final radius = box.round ? box.size / 2 : math.max(6.0, box.size * .045);
    final rounded = ui.RRect.fromRectAndRadius(rect, ui.Radius.circular(radius));
    canvas.save();
    canvas.drawShadow(
      ui.Path()..addRRect(rounded),
      Color(template.paper ? 0x38201418 : 0x7A000000),
      box.size * .09,
      true,
    );
    canvas.drawRRect(rounded, Paint()..color = Color(template.paper ? 0xFFD9D5D0 : 0xFF202129));
    canvas.save();
    canvas.clipRRect(rounded);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(box.x, box.y),
          Offset(box.x + box.size, box.y + box.size),
          template.paper
              ? const <Color>[Color(0xFFE6E1DB), Color(0xFFC9C4BF)]
              : const <Color>[Color(0xFF30313A), Color(0xFF12141B)],
        ),
    );
    if (image != null) {
      final scale = math.min(box.size / image.width, box.size / image.height);
      final iw = image.width * scale, ih = image.height * scale;
      canvas.drawImageRect(
        image,
        ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        ui.Rect.fromLTWH(box.x + (box.size - iw) / 2, box.y + (box.size - ih) / 2, iw, ih),
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      final note = painter(
        '♪',
        box.size * .36,
        color: argbFromHex(template.paper ? '#625a64' : '#e1dfe7', alpha: 199),
      );
      note.paint(
        canvas,
        Offset(box.x + (box.size - note.width) / 2, box.y + box.size * .51 - note.height / 2),
      );
      note.dispose();
    }
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(box.x, box.y),
          Offset(box.x + box.size, box.y + box.size),
          const <Color>[Color(0x11FFFFFF), Color(0x00000000), Color(0x0B000000)],
          const <double>[0, .45, 1],
        ),
    );
    canvas.restore();
    canvas.drawRRect(
      rounded.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset(box.x, box.y),
          Offset(box.x, box.y + box.size),
          <Color>[
            const Color(0x52FFFFFF),
            const Color(0x0FFFFFFF),
            template.paper ? const Color(0x1A000000) : const Color(0x3D000000),
          ],
          const <double>[0, .55, 1],
        ),
    );
    canvas.restore();
  }

  Future<void> _buildDecorations() async {
    if (template.audioOnly) return;
    final background = await decode(backgroundPng);
    try {
      final bar = _progressBar();
      if (bar != null) {
        final fillRecorder = ui.PictureRecorder();
        final fillCanvas = Canvas(
          fillRecorder,
          ui.Rect.fromLTWH(0, 0, (bar.width * _scale).ceilToDouble(), (bar.height * _scale).ceilToDouble()),
        );
        fillCanvas.scale(_scale);
        _drawBar(
          fillCanvas,
          0,
          0,
          bar.width,
          bar.height,
          Color(template.accent).withValues(alpha: .86),
        );
        fixedSprites.add(
          SceneSprite(
            x: (bar.x - bar.width) * _scale,
            y: bar.y * _scale,
            width: bar.width * _scale,
            height: bar.height * _scale,
            png: await _picturePng(
              fillRecorder,
              (bar.width * _scale).round(),
              math.max(1, (bar.height * _scale).round()),
            ),
          ),
        );
        // Background mask hiding the still-empty part of the fill.
        final left = math.max(0.0, bar.x - bar.width);
        final maskWidth = bar.x - left;
        if (maskWidth > 0) {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(
            recorder,
            ui.Rect.fromLTWH(0, 0, (maskWidth * _scale).ceilToDouble(), ((bar.height + 2) * _scale).ceilToDouble()),
          );
          canvas.drawImageRect(
            background,
            ui.Rect.fromLTWH(left * _scale, (bar.y - 1) * _scale, maskWidth * _scale, (bar.height + 2) * _scale),
            ui.Rect.fromLTWH(0, 0, maskWidth * _scale, (bar.height + 2) * _scale),
            Paint(),
          );
          fixedSprites.add(
            SceneSprite(
              x: left * _scale,
              y: (bar.y - 1) * _scale,
              width: maskWidth * _scale,
              height: (bar.height + 2) * _scale,
              png: await _picturePng(
                recorder,
                (maskWidth * _scale).round(),
                ((bar.height + 2) * _scale).round(),
              ),
            ),
          );
        }
      }
      // 上下 120px 渐隐，盖在歌词上。
      for (final top in <bool>[true, false]) {
        const fadeHeight = 120.0;
        final y = top ? 0.0 : h - fadeHeight;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(
          recorder,
          ui.Rect.fromLTWH(0, 0, (template.width * _scale).ceilToDouble(), (fadeHeight * _scale).ceilToDouble()),
        );
        canvas.scale(_scale);
        canvas.drawImageRect(
          background,
          ui.Rect.fromLTWH(template.x * _scale, y * _scale, template.width * _scale, fadeHeight * _scale),
          ui.Rect.fromLTWH(0, 0, template.width, fadeHeight),
          Paint(),
        );
        canvas.saveLayer(
          ui.Rect.fromLTWH(0, 0, template.width, fadeHeight),
          Paint()..blendMode = BlendMode.dstIn,
        );
        canvas.drawRect(
          ui.Rect.fromLTWH(0, 0, template.width, fadeHeight),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, top ? 0 : fadeHeight),
              Offset(0, top ? fadeHeight : 0),
              const <Color>[Color(0xFF000000), Color(0x00000000)],
            ),
        );
        canvas.restore();
        overlays.add(
          SceneSprite(
            x: template.x * _scale,
            y: y * _scale,
            width: template.width * _scale,
            height: fadeHeight * _scale,
            png: await _picturePng(
              recorder,
              (template.width * _scale).round(),
              (fadeHeight * _scale).round(),
            ),
          ),
        );
      }
      // 右下角署名：源项目原本是单行 “T0MmY”（92×25、12px、alpha .22），
      // 这里换成两行说明，位置与透明度保持一致（右边缘 W-16、最后一行基线 H-18）。
      const watermarkLines = <String>[
        'SuishendaAssistant Plugin For Toolbox',
        'By T0MmY',
      ];
      const watermarkSize = 11.0;
      const watermarkLineHeight = 14.0;
      final watermarkPainters = <TextPainter>[
        for (final line in watermarkLines)
          painter(
            line,
            watermarkSize,
            color: argbFromHex(hexFromArgb(template.accent), alpha: 56),
          ),
      ];
      final watermarkWidth = watermarkPainters
              .map((item) => item.width)
              .reduce((a, b) => a > b ? a : b) +
          4;
      final watermarkHeight = watermarkLineHeight * watermarkLines.length + 4;
      final watermarkRecorder = ui.PictureRecorder();
      final watermarkCanvas = Canvas(
        watermarkRecorder,
        ui.Rect.fromLTWH(
          0,
          0,
          watermarkWidth * _scale,
          watermarkHeight * _scale,
        ),
      );
      watermarkCanvas.scale(_scale);
      for (var line = 0; line < watermarkPainters.length; line++) {
        final item = watermarkPainters[line];
        final baseline = 2 + watermarkLineHeight * (line + 1) - 3;
        item.paint(
          watermarkCanvas,
          Offset(watermarkWidth - 2 - item.width, baseline - item.height),
        );
        item.dispose();
      }
      overlays.add(
        SceneSprite(
          x: (w - 16) * _scale - watermarkWidth * _scale,
          y: (h - 18) * _scale - watermarkHeight * _scale,
          width: watermarkWidth * _scale,
          height: watermarkHeight * _scale,
          png: await _picturePng(
            watermarkRecorder,
            (watermarkWidth * _scale).round(),
            (watermarkHeight * _scale).round(),
          ),
        ),
      );
    } finally {
      background.dispose();
    }
  }

  Future<Uint8List> _picturePng(ui.PictureRecorder recorder, int width, int height) async {
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }

  Future<Uint8List> renderScreenshot() async {
    final width = (w * _scale).round();
    final height = (h * _scale).round();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
    final background = await decode(backgroundPng);
    canvas.drawImage(background, Offset.zero, Paint());
    background.dispose();
    for (final index in initialVisible) {
      final sprite = sprites[index];
      final png = sprite.png;
      if (png == null || png.isEmpty) {
        // 文字精灵：直接按当前颜色绘制。
        final text = sprite.text;
        if (text == null || text.isEmpty) continue;
        painter(
          text,
          (sprite.textSize ?? 0),
          color: sprite.color ?? 0xFFFFFFFF,
          stroke: sprite.textStroke ?? 0,
        ).paint(canvas, Offset(sprite.x, sprite.y));
        continue;
      }
      final image = await decode(png);
      canvas.drawImageRect(
        image,
        ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        ui.Rect.fromLTWH(sprite.x, sprite.y, sprite.width, sprite.height),
        Paint()..filterQuality = FilterQuality.medium,
      );
      image.dispose();
    }
    for (final layer in overlays) {
      final png = layer.png;
      if (png == null || png.isEmpty) continue;
      final image = await decode(png);
      canvas.drawImageRect(
        image,
        ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        ui.Rect.fromLTWH(layer.x, layer.y, layer.width, layer.height),
        Paint()..filterQuality = FilterQuality.medium,
      );
      image.dispose();
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }

  List<SceneSprite> outSprites() => <SceneSprite>[
    for (final sprite in sprites)
      SceneSprite(
        x: sprite.x,
        y: sprite.y,
        width: sprite.width,
        height: sprite.height,
        text: sprite.text,
        textSize: sprite.textSize,
        color: sprite.color,
        textStroke: sprite.textStroke,
        png: sprite.png,
      ),
  ];

  Map<String, String> metadata() => <String, String>{
    'templateId': template.id,
    'templateName': template.name,
    'fontChoice': style.fontChoice,
    'fontWeight': '${style.fontWeight}',
    'lyricMode': style.wordLevel ? 'word' : 'sentence',
    'lyricLanguage': renderer.language.mode.name,
    'originalLanguage': renderer.language.originalLanguage,
    'selectedLanguage': renderer.language.languageCode,
    'highlightRate': '$highlightRate',
    'simultaneousLyrics': '$simultaneous',
    'animationFps': '$fps',
    'lyricFadeDuration': '$fadeDuration',
    'effectiveFontSize': '$fontSize',
    'effectiveTranslationSize': '$translationSize',
    'effectiveLineGap': '$effectiveGap',
    'concurrentFontScale': '$fontScale',
    'detectedLanguage': selection.detection.label,
    'renderer': 'flutter-lyric-scene-1to1',
  };
}

/// Live preview drawn with the same glyph layout and colour rules.
class LyricPreview {
  LyricPreview._(
    this._scene,
    this.background,
    this.durationMs,
    this._overlays,
  );

  final _Scene _scene;
  final ui.Image background;
  final int durationMs;
  final List<(SceneSprite, ui.Image)> _overlays;

  double get width => lyricPageWidth;
  double get height => lyricPageHeight;

  void paint(Canvas canvas, int timeMs) {
    final time = timeMs.clamp(0, durationMs);
    canvas.drawImageRect(
      background,
      Rect.fromLTWH(0, 0, background.width.toDouble(), background.height.toDouble()),
      Rect.fromLTWH(0, 0, width, height),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final scene = _scene;
    if (scene.lines.isEmpty) return;
    var active = -1;
    for (var i = 0; i < scene.lines.length; i++) {
      if (scene.lines[i].time <= time) active = i;
    }
    final activeSet = activeLyricLines(scene.lines, scene.presentationEnds, time).toSet();
    final fading = <int>{
      for (var i = 0; i < scene.lines.length; i++)
        if (scene.lines[i].time <= time &&
            scene.presentationEnds[i] <= time &&
            time < scene.presentationEnds[i] + scene.fadeDuration)
          i,
    };
    final displayed = scene._displaySet(activeSet, fading);
    final visible = scene.visibleAt(displayed, active);
    canvas.save();
    for (final index in visible) {
      final sprite = scene.sprites[index];
      final color = scene.glyphColor(index, active, time, activeSet, fading);
      final wipe = scene.wipeProgress(index, active, time, activeSet, fading);
      final size = (sprite.textSize ?? 0) / _scale;
      final x = sprite.x / _scale;
      final y = sprite.y / _scale;
      final textPainter = scene.painter(sprite.text ?? '', size, color: color);
      textPainter.paint(canvas, Offset(x, y));
      if (wipe != null && wipe > 0 && wipe < 1) {
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(x, y, (sprite.width / _scale) * wipe, sprite.height / _scale + 2));
        scene
            .painter(sprite.text ?? '', size, color: scene.litColor(scene.glyphs[index].line))
            .paint(canvas, Offset(x, y));
        canvas.restore();
      } else if (wipe != null && wipe >= 1) {
        scene
            .painter(sprite.text ?? '', size, color: scene.litColor(scene.glyphs[index].line))
            .paint(canvas, Offset(x, y));
      }
      textPainter.dispose();
    }
    canvas.restore();
    for (final entry in _overlays) {
      final sprite = entry.$1;
      // 叠加层坐标是画板像素，预览画布是逻辑像素。
      canvas.drawImageRect(
        entry.$2,
        Rect.fromLTWH(0, 0, entry.$2.width.toDouble(), entry.$2.height.toDouble()),
        Rect.fromLTWH(
          sprite.x / _scale,
          sprite.y / _scale,
          sprite.width / _scale,
          sprite.height / _scale,
        ),
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
  }

  void dispose() {
    background.dispose();
    for (final entry in _overlays) {
      entry.$2.dispose();
    }
  }
}

/// Builds the board from a prepared renderer.
Future<LyricBoardBuild> buildLyricBoard(LyricBoardRenderer renderer) =>
    renderer.build();