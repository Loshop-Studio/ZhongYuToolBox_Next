import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import 'pb_wire.dart';

/// One drawable layer of a native scene board.
///
/// A layer is either a PNG bitmap ([png]) or a text run ([text] with
/// [textSize]/[color]); the receiving player draws text layers with its own
/// board font and recolours them through commands without new bitmaps.
class SceneSprite {
  SceneSprite({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.png,
    this.text,
    this.color,
    this.textSize,
    this.textStroke,
  });

  final double x;
  final double y;
  final double width;
  final double height;
  final Uint8List? png;
  final String? text;

  /// Signed ARGB value as stored in the board protocol.
  final int? color;
  final double? textSize;
  final double? textStroke;

  bool get isText => text != null;
}

/// A movement or repaint applied to one layer of a scene board.
class SceneEvent {
  SceneEvent({
    required this.timeMs,
    this.scrollY,
    List<SceneOffset>? offsets,
    List<SceneFixedOffset>? fixedOffsets,
    this.visible,
    List<SceneChange>? changes,
  }) : offsets = offsets ?? const <SceneOffset>[],
       fixedOffsets = fixedOffsets ?? const <SceneFixedOffset>[],
       changes = changes ?? const <SceneChange>[];

  final int timeMs;
  final double? scrollY;
  final List<SceneOffset> offsets;
  final List<SceneFixedOffset> fixedOffsets;
  final List<int>? visible;
  final List<SceneChange> changes;
}

class SceneOffset {
  const SceneOffset(this.sprite, this.y);
  final int sprite;
  final double y;
}

class SceneFixedOffset {
  const SceneFixedOffset(this.sprite, {this.x, this.y});
  final int sprite;
  final double? x;
  final double? y;
}

class SceneChange {
  const SceneChange.image(this.sprite, this.png) : color = null;
  const SceneChange.color(this.sprite, this.color) : png = null;
  final int sprite;
  final Uint8List? png;
  final int? color;
}

/// Result of writing a native board archive.
class NativeBoardFile {
  const NativeBoardFile({
    required this.zip,
    required this.snapshot,
    required this.durationMs,
    required this.frameCount,
  });

  final Uint8List zip;
  final Uint8List snapshot;
  final int durationMs;
  final int frameCount;
}

/// Input for a sprite/event board (music and lyric boards).
class NativeSceneInput {
  const NativeSceneInput({
    required this.width,
    required this.height,
    required this.durationMs,
    required this.audio,
    required this.audioExtension,
    required this.sprites,
    required this.events,
    required this.background,
    required this.screenshot,
    this.initialVisible,
    this.overlays = const <SceneSprite>[],
    this.fixedSprites = const <SceneSprite>[],
    this.fps,
    this.sourceLyrics,
    this.lyricSources,
    this.displayMetadata,
  });

  final int width;
  final int height;
  final int durationMs;
  final Uint8List audio;
  final String audioExtension;
  final List<SceneSprite> sprites;
  final List<SceneEvent> events;
  final List<int>? initialVisible;
  final List<SceneSprite> overlays;
  final List<SceneSprite> fixedSprites;
  final Uint8List background;
  final Uint8List screenshot;
  final int? fps;
  final String? sourceLyrics;
  final Map<String, String>? lyricSources;
  final Map<String, String>? displayMetadata;
}

const double _rootLimit = 3.4028234663852886e38;

String _uuid() {
  final random = math.Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String _sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

Uint8List _matrix() => pbSer([f(2, 1), f(6, 1), f(10, 1)]);

Uint8List _rect(double width, double height) =>
    pbSer([f(3, width), f(4, height)]);

Uint8List _translated(double x, double y) =>
    pbSer([v(1, 0), f(2, 1), f(6, 1), f(10, 1), f(4, x), f(7, y)]);

Uint8List _paint(int color, double size, double stroke) {
  final fields = <Uint8List>[v(2, color), f(6, size)];
  if (stroke > 0) {
    fields
      ..add(f(1, stroke))
      ..add(v(5, 2));
  }
  return pbSer(fields);
}

ArchiveFile _entry(String name, Uint8List bytes) {
  final file = ArchiveFile(name, bytes.length, bytes);
  // Image/JPEG payloads do not benefit from deflate and the receiving player
  // expects direct offsets, so every member is stored uncompressed.
  file.compress = false;
  return file;
}

/// Builds the `native-v6-sprites` board used by lyric/audio panels.
///
/// The layout mirrors the verified desktop pipeline: a background layer, fixed
/// layers, the currently visible lyric layers, static overlays and four black
/// border layers that hide overflow in the player's letterbox. Movement uses
/// native matrix commands, recolours use paint commands and only genuinely new
/// bitmaps are added as resources.
NativeBoardFile buildNativeSceneBoard(NativeSceneInput input) {
  if (input.durationMs <= 0) {
    throw const FormatException('音频时长无效，不能生成画板');
  }
  if (input.audio.isEmpty) throw const FormatException('音频内容为空');
  if (input.audioExtension.isEmpty ||
      !RegExp(r'^[a-z0-9]+$').hasMatch(input.audioExtension)) {
    throw const FormatException('音频扩展名无效');
  }
  for (var i = 0; i < input.sprites.length; i++) {
    final sprite = input.sprites[i];
    // 文字精灵由接收端绘制；只有位图精灵必须带资源。
    if (sprite.isText) continue;
    if (sprite.png == null || sprite.png!.isEmpty) {
      throw FormatException('第 $i 个图层缺少位图，画板会退化成静态图');
    }
  }
  final archive = Archive();
  final pageId = _uuid(), rootId = _uuid();
  // JSZip 会写入目录项，接收端按 ZipInputStream 遍历时依赖它们的存在。
  for (final folder in <String>[
    'res/',
    'res/audio/',
    'res/image/',
    'toolbox/',
    '$pageId/',
  ]) {
    final entry = ArchiveFile(folder, 0, <int>[]);
    entry.isFile = false;
    entry.compress = false;
    archive.addFile(entry);
  }
  final fileName = '${_uuid()}_file.bin';
  final commandName = '${_uuid()}_command.bin';
  final matrixName = '${_uuid()}_matrix.bin';
  final audioBinName = '${_uuid()}_audio.bin';
  final audioName = '${_uuid()}.${input.audioExtension}';

  final assets = <String, ({String name, int index})>{};
  final fileFields = <Uint8List>[];
  final resourceCache = <Uint8List, ({String name, int index})>{};

  ({String name, int index}) resource(
    Uint8List png,
    double width,
    double height,
  ) {
    final cached = resourceCache[png];
    if (cached != null) return cached;
    final digest = _sha256Hex(png);
    final hit = assets[digest];
    if (hit != null) {
      resourceCache[png] = hit;
      return hit;
    }
    final asset = (name: '${_uuid()}.png', index: fileFields.length);
    assets[digest] = asset;
    resourceCache[png] = asset;
    fileFields.add(
      m(
        1,
        pbSer([
          s(1, asset.name),
          v(2, width.round()),
          v(3, height.round()),
          s(4, digest),
        ]),
      ),
    );
    archive.addFile(_entry('res/image/${asset.name}', png));
    return asset;
  }

  Uint8List image(
    String id,
    SceneSprite sprite,
    ({String name, int index}) asset,
  ) {
    return m(
      5,
      pbSer([
        s(1, id),
        v(2, 2),
        m(3, _rect(sprite.width, sprite.height)),
        m(4, _translated(sprite.x, sprite.y)),
        s(6, fileName),
        v(7, asset.index),
        s(12, asset.name),
      ]),
    );
  }

  Uint8List textGraph(
    String id,
    SceneSprite sprite,
    double x,
    double y, {
    int? color,
    double? stroke,
  }) {
    return m(
      5,
      pbSer([
        s(1, id),
        v(2, 5),
        m(3, _rect(sprite.width, sprite.height)),
        m(4, _translated(x, y)),
        m(
          9,
          _paint(
            color ?? sprite.color ?? -1,
            sprite.textSize ?? 96,
            stroke ?? sprite.textStroke ?? 0,
          ),
        ),
        s(10, sprite.text!),
      ]),
    );
  }

  final background = resource(
    input.background,
    input.width.toDouble(),
    input.height.toDouble(),
  );
  final ids = <String>[
    for (var i = 0; i < input.sprites.length; i++)
      _uuid().replaceAll('-', '').substring(0, 16),
  ];
  final backgroundId = _uuid();
  final colors = <int>[
    for (final sprite in input.sprites) sprite.color ?? -1,
  ];
  final currentImages = <Uint8List?>[
    for (final sprite in input.sprites) sprite.png,
  ];
  final spriteOffsets = <double>[for (var i = 0; i < input.sprites.length; i++) 0];

  final fixed = <_FixedSprite>[];
  for (final sprite in input.fixedSprites) {
    fixed.add(
      _FixedSprite(
        sprite,
        uuid: _uuid(),
        asset: sprite.png == null
            ? null
            : resource(sprite.png!, sprite.width, sprite.height),
      ),
    );
  }
  final overlayLayers = <_FixedSprite>[];
  for (final sprite in input.overlays) {
    overlayLayers.add(
      _FixedSprite(
        sprite,
        uuid: _uuid(),
        asset: resource(sprite.png!, sprite.width, sprite.height),
      ),
    );
  }

  // A 1×1 black bitmap covers the letterbox around the board; the native
  // BOUNDED_CONTAINER_GRAPH does not clip, so fixed black rectangles hide any
  // sprite or scroll extent outside the page.
  const blackPixel = <int>[
    137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, //
    0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84,
    120, 156, 99, 96, 96, 96, 248, 15, 0, 1, 4, 1, 0, 95, 229, 195, 75, 0, 0,
    0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
  ];
  final blackPng = Uint8List.fromList(blackPixel);
  var extent = math.max(input.width, input.height).toDouble();
  for (final sprite in [...input.sprites, ...input.fixedSprites]) {
    extent = math.max(
      extent,
      math.max(sprite.x.abs() + sprite.width, sprite.y.abs() + sprite.height),
    );
  }
  var scrollExtent = 0.0;
  for (final event in input.events) {
    scrollExtent = math.max(scrollExtent, (event.scrollY ?? 0).abs());
    for (final offset in event.offsets) {
      scrollExtent = math.max(scrollExtent, offset.y.abs());
    }
    for (final offset in event.fixedOffsets) {
      scrollExtent = math.max(
        scrollExtent,
        math.max((offset.x ?? 0).abs(), (offset.y ?? 0).abs()),
      );
    }
  }
  final side = (2 *
          (extent +
              scrollExtent +
              math.max(input.width, input.height).toDouble()))
      .ceilToDouble();
  final borderAsset = resource(blackPng, 1, 1);
  final borders = <_FixedSprite>[
    for (final position in <(double, double)>[
      (-side / 2, -side),
      (-side / 2, input.height.toDouble()),
      (-side, -side / 2),
      (input.width.toDouble(), -side / 2),
    ])
      _FixedSprite(
        SceneSprite(
          x: position.$1,
          y: position.$2,
          width: side,
          height: side,
          png: blackPng,
        ),
        uuid: _uuid(),
        asset: borderAsset,
      ),
  ];

  var visible = input.initialVisible ?? <int>[
    for (var i = 0; i < input.sprites.length; i++) i,
  ];
  var scrollY = 0.0;

  Uint8List makeRoot() {
    final children = <Uint8List>[
      image(backgroundId, SceneSprite(
        x: 0,
        y: 0,
        width: input.width.toDouble(),
        height: input.height.toDouble(),
        png: input.background,
      ), background),
      for (final layer in fixed)
        if (layer.sprite.isText)
          textGraph(
            layer.uuid,
            layer.sprite,
            layer.sprite.x + layer.x,
            layer.sprite.y + layer.y,
          )
        else
          image(layer.uuid, _moved(layer.sprite, layer.x, layer.y), layer.asset!),
      for (final index in visible)
        if (input.sprites[index].isText)
          textGraph(
            ids[index],
            input.sprites[index],
            input.sprites[index].x,
            input.sprites[index].y + scrollY + spriteOffsets[index],
            color: colors[index],
            stroke: input.sprites[index].textStroke,
          )
        else
          image(
            ids[index],
            _moved(
              input.sprites[index],
              0,
              scrollY + spriteOffsets[index],
            ),
            resource(
              currentImages[index]!,
              input.sprites[index].width,
              input.sprites[index].height,
            ),
          ),
      for (final layer in overlayLayers)
        image(layer.uuid, layer.sprite, layer.asset!),
      for (final layer in borders) image(layer.uuid, layer.sprite, layer.asset!),
    ];
    return pbSer([
      s(1, rootId),
      m(
        3,
        pbSer([f(1, -_rootLimit), f(2, -_rootLimit), f(3, _rootLimit), f(4, _rootLimit)]),
      ),
      m(4, _matrix()),
      ...children,
    ]);
  }

  // Freeze the initial page before any event mutates offsets or colours: the
  // snapshot and the first REBUILD command must describe the same state.
  final initialRoot = makeRoot();
  final commands = <Uint8List>[
    _command(0, 12, pbSer([m(1, initialRoot), v(2, -16777216)]), false),
    _command(0, 10),
  ];
  final matrices = <Uint8List>[];

  var previousTime = 0;
  for (final event in input.events) {
    if (event.timeMs < previousTime || event.timeMs >= input.durationMs) {
      throw const FormatException('歌词图层事件时间无效');
    }
    var delay = event.timeMs - previousTime;
    final offsetSprites = <int>{};
    for (final offset in event.offsets) {
      if (!offsetSprites.add(offset.sprite)) {
        throw const FormatException('歌词分行位移重复');
      }
    }
    final fixedTargets = <int>{};
    final fixedMoves = <_FixedMove>[];
    for (final offset in event.fixedOffsets) {
      if (offset.sprite < 0 || offset.sprite >= fixed.length) {
        throw const FormatException('固定图层位移索引无效');
      }
      if (!fixedTargets.add(offset.sprite)) {
        throw const FormatException('固定图层位移索引重复');
      }
      final layer = fixed[offset.sprite];
      final x = offset.x ?? layer.x, y = offset.y ?? layer.y;
      final dx = x - layer.x, dy = y - layer.y;
      layer
        ..x = x
        ..y = y;
      if (dx != 0 || dy != 0) {
        fixedMoves.add(_FixedMove(layer.uuid, layer.sprite.isText ? 5 : 2, dx, dy));
      }
    }
    if (delay > 0) commands.add(_command(delay, 10));
    delay = 0;
    if (event.visible != null) {
      for (final offset in event.offsets) {
        spriteOffsets[offset.sprite] = offset.y;
      }
      visible = event.visible!;
      commands.add(
        _command(0, 12, pbSer([m(1, makeRoot()), v(2, -16777216)]), false),
      );
    }
    if (event.scrollY != null && event.scrollY != scrollY) {
      final delta = event.scrollY! - scrollY;
      final index = matrices.length;
      matrices.add(m(1, pbSer([m(1, _translated(0, delta))])));
      commands.add(
        _command(
          0,
          3,
          pbSer([
            for (final spriteIndex in visible)
              m(1, pbSer([
                v(1, input.sprites[spriteIndex].isText ? 5 : 2),
                s(2, ids[spriteIndex]),
              ])),
            s(4, matrixName),
            v(5, index),
          ]),
          false,
            ),
      );
      scrollY = event.scrollY!;
    }
    if (event.visible == null && event.offsets.isNotEmpty) {
      final groups = <double, List<int>>{};
      for (final offset in event.offsets) {
        final delta = offset.y - spriteOffsets[offset.sprite];
        spriteOffsets[offset.sprite] = offset.y;
        if (delta != 0 && visible.contains(offset.sprite)) {
          (groups[delta] ??= <int>[]).add(offset.sprite);
        }
      }
      for (final entry in groups.entries) {
        final index = matrices.length;
        matrices.add(m(1, pbSer([m(1, _translated(0, entry.key))])));
        commands.add(
          _command(
            0,
            3,
            pbSer([
              for (final spriteIndex in entry.value)
                m(1, pbSer([
                  v(1, input.sprites[spriteIndex].isText ? 5 : 2),
                  s(2, ids[spriteIndex]),
                ])),
              s(4, matrixName),
              v(5, index),
            ]),
            false,
            ),
        );
      }
    }
    if (event.visible == null) {
      for (final move in fixedMoves) {
        final index = matrices.length;
        matrices.add(m(1, pbSer([m(1, _translated(move.dx, move.dy))])));
        commands.add(
          _command(
            0,
            3,
            pbSer([
              m(1, pbSer([v(1, move.type), s(2, move.id)])),
              s(4, matrixName),
              v(5, index),
            ]),
            false,
            ),
        );
      }
    }
    for (final change in event.changes) {
      final sprite = input.sprites[change.sprite];
      if (change.color != null) colors[change.sprite] = change.color!;
      if (change.png != null) currentImages[change.sprite] = change.png;
      if (!visible.contains(change.sprite)) continue;
      if (sprite.isText && change.color != null) {
        commands.add(
          _command(
            delay,
            4,
            pbSer([
              s(1, ids[change.sprite]),
              v(2, 5),
              m(5, _paint(change.color!, sprite.textSize ?? 96, sprite.textStroke ?? 0)),
            ]),
            false,
            ),
        );
      } else if (change.png != null) {
        final asset = resource(
          change.png!,
          sprite.width,
          sprite.height,
        );
        commands.add(
          _command(
            delay,
            4,
            pbSer([s(1, ids[change.sprite]), v(2, 2), s(8, asset.name)]),
            false,
            ),
        );
      } else {
        throw const FormatException('图层更新数据无效');
      }
      delay = 0;
    }
    commands.add(_command(0, 10));
    previousTime = event.timeMs;
  }
  commands.add(_command(input.durationMs - previousTime, 10));

  final commandBytes = pbSer(commands);
  final fileBytes = pbSer(fileFields);
  final matrixBytes = pbSer(matrices);
  final audioBytes = pbSer([
    m(1, pbSer([
      v(2, input.durationMs),
      v(3, 1),
      v(4, 6),
      m(5, pbSer([
        s(1, audioName),
        v(2, input.durationMs),
        s(3, _sha256Hex(input.audio)),
      ])),
    ])),
  ]);

  Uint8List record(int number, String name, Uint8List data) => m(
    number,
    pbSer([s(1, name), s(2, _sha256Hex(data))]),
  );

  void put(String name, Uint8List data) =>
      archive.addFile(_entry('$pageId/$name', data));

  archive.addFile(_entry('page_router.bin', pbSer([m(1, pbSer([s(1, pageId)]))])));
  archive.addFile(_entry('res/audio/$audioName', input.audio));
  final metadata = <String, Object?>{
    'format': 2,
    'renderer': 'native-v6-sprites',
    if (input.fps != null) 'fps': input.fps,
    'durationMs': input.durationMs,
    if (input.displayMetadata != null) 'displayMetadata': input.displayMetadata,
  };
  archive.addFile(
    _entry(
      'toolbox/native-board.json',
      Uint8List.fromList(utf8.encode(jsonEncode(metadata))),
    ),
  );
  final sourceLyrics = input.sourceLyrics?.trim();
  if (sourceLyrics != null && sourceLyrics.isNotEmpty) {
    final format = sourceLyrics.startsWith('<')
        ? 'ttml'
        : RegExp(r'^\[[0-8]\].*\(\d+,\d+\)', multiLine: true).hasMatch(sourceLyrics)
        ? 'lys'
        : 'lrc';
    archive.addFile(
      _entry(
        'toolbox/lyrics-original.$format',
        Uint8List.fromList(utf8.encode(sourceLyrics)),
      ),
    );
  }
  if (input.lyricSources != null) {
    archive.addFile(
      _entry(
        'toolbox/lyrics-online-sources.json',
        Uint8List.fromList(
          utf8.encode(const JsonEncoder.withIndent('  ').convert(input.lyricSources)),
        ),
      ),
    );
  }
  final now = DateTime.now().millisecondsSinceEpoch;
  put(
    'header.bin',
    pbSer([
      v(1, 6),
      v(2, input.width),
      v(3, input.height),
      v(4, now),
      v(5, now),
      v(6, input.durationMs),
      v(10, -16777216),
      v(11, -16777216),
    ]),
  );
  put('snapshot.bin', pbSer([m(1, _matrix()), m(2, initialRoot)]));
  put('screenshot.png', input.screenshot);
  put(commandName, commandBytes);
  put(fileName, fileBytes);
  put(audioBinName, audioBytes);
  if (matrices.isNotEmpty) put(matrixName, matrixBytes);
  put(
    'router.bin',
    pbSer([
      record(1, commandName, commandBytes),
      record(2, audioBinName, audioBytes),
      if (matrices.isNotEmpty) record(4, matrixName, matrixBytes),
      record(5, fileName, fileBytes),
    ]),
  );

  return NativeBoardFile(
    zip: Uint8List.fromList(ZipEncoder().encode(archive)!),
    snapshot: input.screenshot,
    durationMs: input.durationMs,
    frameCount: input.events.length,
  );
}

class _FixedSprite {
  _FixedSprite(this.sprite, {required this.uuid, this.asset});
  final SceneSprite sprite;
  final String uuid;
  final ({String name, int index})? asset;
  double x = 0;
  double y = 0;
}

class _FixedMove {
  const _FixedMove(this.id, this.type, this.dx, this.dy);
  final String id;
  final int type;
  final double dx;
  final double dy;
}

SceneSprite _moved(SceneSprite sprite, double dx, double dy) => SceneSprite(
  x: sprite.x + dx,
  y: sprite.y + dy,
  width: sprite.width,
  height: sprite.height,
  png: sprite.png,
  text: sprite.text,
  color: sprite.color,
  textSize: sprite.textSize,
  textStroke: sprite.textStroke,
);

Uint8List _command(int delay, int type, [Uint8List? data, bool play = true]) {
  return m(
    1,
    pbSer([
      v(1, delay),
      v(3, play ? 1 : 0),
      v(4, type),
      if (data != null) m(5, data),
    ]),
  );
}
