import 'dart:ui';

/// Cover artwork box of a template. Coordinates are board units (1280×720).
class LyricCoverBox {
  const LyricCoverBox({
    required this.x,
    required this.y,
    required this.size,
    this.round = false,
    this.titleX,
    this.titleY,
    this.titleWidth,
  });

  final double x;
  final double y;
  final double size;
  final bool round;
  final double? titleX;
  final double? titleY;
  final double? titleWidth;
}

enum LyricAlign { left, center, right, duet }

/// One of the twelve built-in lyric layouts.
class LyricTemplate {
  const LyricTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.background,
    required this.accent,
    required this.dim,
    required this.x,
    required this.width,
    required this.align,
    required this.cover,
    required this.fontSize,
    required this.translationSize,
    required this.lineGap,
    required this.backgroundBlur,
    required this.backgroundShade,
    required this.scrollDuration,
    this.photoOpacity,
    this.audioOnly = false,
    this.paper = false,
  });

  final String id;
  final String name;
  final String description;
  final int background;
  final int accent;
  final int dim;
  final double x;
  final double width;
  final LyricAlign align;
  final LyricCoverBox cover;
  final double fontSize;
  final double translationSize;
  final double lineGap;
  final double backgroundBlur;
  final double backgroundShade;
  final int scrollDuration;
  final double? photoOpacity;
  final bool audioOnly;
  final bool paper;
}

const List<LyricTemplate> lyricTemplates = <LyricTemplate>[
  LyricTemplate(
    id: 'classic',
    name: '01 经典流光',
    description: '完整封面 · 右侧歌词 · 柔和过渡',
    background: 0xFF342B41,
    accent: 0xFFFFFFFF,
    dim: 0xFFA6ADBC,
    x: 445,
    width: 735,
    align: LyricAlign.left,
    cover: LyricCoverBox(x: 75, y: 100, size: 290),
    fontSize: 48,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 28,
    backgroundShade: .62,
    scrollDuration: 600,
  ),
  LyricTemplate(
    id: 'cinema',
    name: '02 沉浸影院',
    description: '居中大字 · 小封面 · 景深背景',
    background: 0xFF342B41,
    accent: 0xFFFFFFFF,
    dim: 0xFFA6ADBC,
    x: 140,
    width: 1000,
    align: LyricAlign.center,
    cover: LyricCoverBox(
      x: 64,
      y: 32,
      size: 84,
      titleX: 172,
      titleY: 53,
      titleWidth: 700,
    ),
    fontSize: 60,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 28,
    backgroundShade: .68,
    scrollDuration: 600,
  ),
  LyricTemplate(
    id: 'midnight',
    name: '03 午夜深蓝',
    description: '圆形唱片 · 右对齐 · 深蓝氛围',
    background: 0xFF142438,
    accent: 0xFFE3EFFF,
    dim: 0xFFA6ADBC,
    x: 555,
    width: 650,
    align: LyricAlign.right,
    cover: LyricCoverBox(x: 85, y: 110, size: 290, round: true),
    fontSize: 48,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 28,
    backgroundShade: .62,
    scrollDuration: 600,
    photoOpacity: .15,
  ),
  LyricTemplate(
    id: 'daylight',
    name: '04 晨雾白昼',
    description: '浅色背景 · 深色歌词 · 清透留白',
    background: 0xFFEEEDF0,
    accent: 0xFF36303C,
    dim: 0xFF8B8792,
    x: 445,
    width: 735,
    align: LyricAlign.left,
    cover: LyricCoverBox(x: 75, y: 100, size: 290),
    fontSize: 48,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 50,
    backgroundShade: 0,
    scrollDuration: 600,
    photoOpacity: .10,
  ),
  LyricTemplate(
    id: 'rose',
    name: '05 玫瑰唱片',
    description: '歌词在左 · 封面在右 · 玫瑰色调',
    background: 0xFF8D4269,
    accent: 0xFFFFF5F7,
    dim: 0xFFA6ADBC,
    x: 90,
    width: 655,
    align: LyricAlign.left,
    cover: LyricCoverBox(x: 865, y: 130, size: 290),
    fontSize: 48,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 28,
    backgroundShade: .42,
    scrollDuration: 600,
  ),
  LyricTemplate(
    id: 'duet',
    name: '06 双人对唱',
    description: '左右交替 · 双色高亮 · 对唱布局',
    background: 0xFF343E60,
    accent: 0xFFD4EAFF,
    dim: 0xFFA6ADBC,
    x: 310,
    width: 850,
    align: LyricAlign.duet,
    cover: LyricCoverBox(x: 60, y: 48, size: 155, titleY: 245, titleWidth: 190),
    fontSize: 46,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 28,
    backgroundShade: .62,
    scrollDuration: 600,
  ),
  LyricTemplate(
    id: 'editorial',
    name: '07 杂志留白',
    description: '暖纸背景 · 深色文字 · 干净排版',
    background: 0xFFEEEADE,
    accent: 0xFF28242A,
    dim: 0xFF969084,
    x: 495,
    width: 700,
    align: LyricAlign.left,
    cover: LyricCoverBox(x: 80, y: 95, size: 275),
    fontSize: 48,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 0,
    backgroundShade: 0,
    scrollDuration: 600,
    paper: true,
  ),
  LyricTemplate(
    id: 'poster',
    name: '08 封面海报',
    description: '大幅封面 · 右侧歌词 · 照片背景',
    background: 0xFF342B41,
    accent: 0xFFFFFFFF,
    dim: 0xFFA6ADBC,
    x: 650,
    width: 560,
    align: LyricAlign.left,
    cover: LyricCoverBox(x: 55, y: 65, size: 490, titleY: 600, titleWidth: 500),
    fontSize: 46,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 18,
    backgroundShade: .72,
    scrollDuration: 600,
  ),
  LyricTemplate(
    id: 'stage',
    name: '09 舞台追光',
    description: '居中歌词 · 金色高亮 · 暗色舞台',
    background: 0xFF161419,
    accent: 0xFFFFEACA,
    dim: 0xFFA6ADBC,
    x: 120,
    width: 1040,
    align: LyricAlign.center,
    cover: LyricCoverBox(
      x: 64,
      y: 32,
      size: 76,
      titleX: 165,
      titleY: 52,
      titleWidth: 750,
    ),
    fontSize: 58,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 28,
    backgroundShade: .25,
    scrollDuration: 600,
    photoOpacity: 0,
  ),
  LyricTemplate(
    id: 'polyglot',
    name: '10 多语书页',
    description: '多语翻译 · 清楚分层 · 宽松行距',
    background: 0xFF283D4A,
    accent: 0xFFFFFFFF,
    dim: 0xFFA6ADBC,
    x: 495,
    width: 710,
    align: LyricAlign.left,
    cover: LyricCoverBox(x: 70, y: 90, size: 295),
    fontSize: 44,
    translationSize: 24,
    lineGap: 135,
    backgroundBlur: 28,
    backgroundShade: .62,
    scrollDuration: 600,
    photoOpacity: .25,
  ),
  LyricTemplate(
    id: 'white',
    name: '11 纯白 · 仅音频',
    description: '没有歌词、封面、标题或标志',
    background: 0xFFFFFFFF,
    accent: 0xFFFFFFFF,
    dim: 0xFFA6ADBC,
    x: 445,
    width: 735,
    align: LyricAlign.left,
    cover: LyricCoverBox(x: 75, y: 100, size: 290),
    fontSize: 48,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 28,
    backgroundShade: .62,
    scrollDuration: 600,
    audioOnly: true,
  ),
  LyricTemplate(
    id: 'black',
    name: '12 纯黑 · 仅音频',
    description: '没有歌词、封面、标题或标志',
    background: 0xFF000000,
    accent: 0xFFFFFFFF,
    dim: 0xFFA6ADBC,
    x: 445,
    width: 735,
    align: LyricAlign.left,
    cover: LyricCoverBox(x: 75, y: 100, size: 290),
    fontSize: 48,
    translationSize: 26,
    lineGap: 104,
    backgroundBlur: 28,
    backgroundShade: .62,
    scrollDuration: 600,
    audioOnly: true,
  ),
];

LyricTemplate getLyricTemplate(String? id) => lyricTemplates.firstWhere(
  (template) => template.id == id,
  orElse: () => lyricTemplates.first,
);

enum LyricRasterQuality { balanced, native, matched, compact }

enum BackgroundQuality { native, compact }

/// How the text textures are sized relative to the receiving device.
class LyricRasterPolicy {
  const LyricRasterPolicy({
    required this.receiverWidth,
    required this.textureWidth,
    required this.textureDensity,
    required this.gridDensity,
    required this.backgroundWidth,
    required this.backgroundDensity,
    required this.quality,
    required this.background,
  });

  final int receiverWidth;
  final int textureWidth;
  final double textureDensity;
  final double? gridDensity;
  final int backgroundWidth;
  final double backgroundDensity;
  final LyricRasterQuality quality;
  final BackgroundQuality background;
}

LyricRasterPolicy lyricRasterPolicy({
  int requestedWidth = 0,
  LyricRasterQuality quality = LyricRasterQuality.balanced,
  BackgroundQuality background = BackgroundQuality.native,
}) {
  final receiverWidth = requestedWidth >= 320 && requestedWidth <= 3840
      ? requestedWidth
      : 0;
  final textureWidth = switch (quality) {
    LyricRasterQuality.native => 2560,
    LyricRasterQuality.matched ||
    LyricRasterQuality.compact => receiverWidth == 0 ? 1280 : receiverWidth,
    LyricRasterQuality.balanced => (receiverWidth == 0 ? 1600 : receiverWidth)
        .clamp(1600, 2560),
  };
  return LyricRasterPolicy(
    receiverWidth: receiverWidth,
    textureWidth: textureWidth,
    textureDensity: textureWidth / 2560,
    gridDensity: receiverWidth == 0 ? null : receiverWidth / 2560,
    backgroundWidth: background == BackgroundQuality.compact ? 1280 : 2560,
    backgroundDensity: background == BackgroundQuality.compact ? .5 : 1,
    quality: quality,
    background: background,
  );
}

/// Subpixel coverage fringe only for large textures; pixel-matched textures
/// must not receive a second blur.
double rasterPrefilterRadius(
  int textureWidth, {
  bool smooth = true,
  bool pixelMatched = false,
}) => smooth && !pixelMatched && textureWidth >= 1600 ? .65 : 0;

/// Hex helper shared by the lyric renderer and the UI.
int argbFromHex(String hex, {int alpha = 255}) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16) ?? 0xFFFFFF;
  return ((alpha << 24) |
          ((value >> 16 & 0xff) << 16) |
          ((value >> 8 & 0xff) << 8) |
          (value & 0xff))
      .toSigned(32);
}

String hexFromArgb(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// User-facing appearance options shared by the panel and the renderer.
class LyricStyle {
  LyricStyle({
    this.templateId = 'classic',
    this.fontSize,
    this.translationSize,
    this.lineGap,
    this.backgroundBlur,
    this.backgroundShade,
    this.scrollDuration,
    this.showTranslations = true,
    this.highlightColor = '',
    this.textStroke = .9,
    this.lyricFadeDuration = 300,
    this.smoothTextEdges = true,
    this.rasterPixelWidth = 1920,
    this.rasterQuality = LyricRasterQuality.matched,
    this.backgroundQuality = BackgroundQuality.native,
    this.highlightRate = 20,
    this.backgroundFontScale = .65,
    this.animationFps = 60,
    this.wordLevel = true,
    this.fontChoice = 'system',
    this.fontWeight = 500,
  });

  final String templateId;
  final double? fontSize;
  final double? translationSize;
  final double? lineGap;
  final double? backgroundBlur;
  final double? backgroundShade;
  final int? scrollDuration;
  final bool showTranslations;
  final String highlightColor;
  final double textStroke;
  final int lyricFadeDuration;
  final bool smoothTextEdges;
  final int rasterPixelWidth;
  final LyricRasterQuality rasterQuality;
  final BackgroundQuality backgroundQuality;
  final int highlightRate;
  final double backgroundFontScale;
  final int animationFps;

  /// True = per-word karaoke sweep, false = whole-sentence highlight.
  final bool wordLevel;

  /// `apple`   — Inter + Noto Sans SC（仿 Apple，源项目默认）
  /// `harmony` — HarmonyOS Sans SC（内置三档字重）
  /// `system`  — 系统字体
  final String fontChoice;
  final int fontWeight;
  String? fontFamily;

  LyricStyle copyWith({
    String? templateId,
    double? fontSize,
    double? translationSize,
    double? lineGap,
    double? backgroundBlur,
    double? backgroundShade,
    int? scrollDuration,
    bool? showTranslations,
    String? highlightColor,
    double? textStroke,
    int? lyricFadeDuration,
    bool? smoothTextEdges,
    int? rasterPixelWidth,
    LyricRasterQuality? rasterQuality,
    BackgroundQuality? backgroundQuality,
    int? highlightRate,
    double? backgroundFontScale,
    int? animationFps,
    bool? wordLevel,
    String? fontChoice,
    int? fontWeight,
    String? fontFamily,
  }) {
    return LyricStyle(
      templateId: templateId ?? this.templateId,
      fontSize: fontSize ?? this.fontSize,
      translationSize: translationSize ?? this.translationSize,
      lineGap: lineGap ?? this.lineGap,
      backgroundBlur: backgroundBlur ?? this.backgroundBlur,
      backgroundShade: backgroundShade ?? this.backgroundShade,
      scrollDuration: scrollDuration ?? this.scrollDuration,
      showTranslations: showTranslations ?? this.showTranslations,
      highlightColor: highlightColor ?? this.highlightColor,
      textStroke: textStroke ?? this.textStroke,
      lyricFadeDuration: lyricFadeDuration ?? this.lyricFadeDuration,
      smoothTextEdges: smoothTextEdges ?? this.smoothTextEdges,
      rasterPixelWidth: rasterPixelWidth ?? this.rasterPixelWidth,
      rasterQuality: rasterQuality ?? this.rasterQuality,
      backgroundQuality: backgroundQuality ?? this.backgroundQuality,
      highlightRate: highlightRate ?? this.highlightRate,
      backgroundFontScale: backgroundFontScale ?? this.backgroundFontScale,
      animationFps: animationFps ?? this.animationFps,
      wordLevel: wordLevel ?? this.wordLevel,
      fontChoice: fontChoice ?? this.fontChoice,
      fontWeight: fontWeight ?? this.fontWeight,
    )..fontFamily = fontFamily ?? this.fontFamily;
  }
}

/// Parses `#RRGGBB` into a Flutter colour, falling back to [fallback].
Color colorFromHex(String hex, {Color fallback = const Color(0xFFFFFFFF)}) {
  final match = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(hex.trim());
  if (match == null) return fallback;
  return Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
}
