import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../native/pb_wire.dart';

/// Result of a streamed native video board.
class NativeVideoBoard {
  const NativeVideoBoard({
    required this.zipPath,
    required this.durationMs,
    required this.frameCount,
    required this.byteCount,
  });

  final String zipPath;
  final int durationMs;
  final int frameCount;
  final int byteCount;
}

/// Minimum ZIP with stored (uncompressed) members, written incrementally so a
/// ten-minute segment never has to fit in memory.
class StoreZipWriter {
  StoreZipWriter._(this._file);

  final RandomAccessFile _file;
  final List<_ZipEntry> _entries = <_ZipEntry>[];
  int _offset = 0;
  bool _closed = false;

  static Future<StoreZipWriter> create(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
    await file.parent.create(recursive: true);
    return StoreZipWriter._(await file.open(mode: FileMode.write));
  }

  int get byteCount => _offset;

  Future<void> addBytes(String name, Uint8List bytes) async {
    await _write(name, bytes.length, _crc32(bytes), (sink) async {
      sink.add(bytes);
    });
  }

  Future<void> addFile(
    String name,
    String sourcePath, {
    void Function(int read)? onProgress,
  }) async {
    final source = File(sourcePath);
    final length = await source.length();
    final digest = await source.openRead().fold<({int crc, int count})>(
      (crc: 0, count: 0),
      (state, chunk) => (
        crc: _crc32Update(state.crc, chunk),
        count: state.count + chunk.length,
      ),
    );
    if (digest.count != length) {
      throw StateError('读取 $sourcePath 时文件长度发生变化');
    }
    await _write(name, length, digest.crc, (sink) async {
      var read = 0;
      await for (final chunk in source.openRead()) {
        sink.add(chunk);
        read += chunk.length;
        onProgress?.call(read);
      }
      if (read != length) throw StateError('读取 $sourcePath 时文件长度发生变化');
    });
  }

  Future<void> _write(
    String name,
    int length,
    int crc,
    Future<void> Function(BytesBuilder sink) producer,
  ) async {
    if (_closed) throw StateError('ZIP 已关闭');
    if (_offset + length > 0xFFFFFFFF - 0x10000) {
      throw StateError('画板包超过 4 GiB，请缩短片段或选择 12fps');
    }
    final nameBytes = utf8.encode(name);
    final local = _LocalHeader(
      name: nameBytes,
      crc: crc,
      size: length,
      offset: _offset,
    );
    final header = local.bytes();
    _file.writeFromSync(header);
    _offset += header.length;
    final sink = BytesBuilder(copy: false);
    await producer(sink);
    final data = sink.takeBytes();
    if (data.length != length) {
      throw StateError('$name 写入长度与声明不一致');
    }
    _file.writeFromSync(data);
    _offset += data.length;
    _entries.add(
      _ZipEntry(
        name: nameBytes,
        crc: crc,
        size: length,
        offset: local.offset,
      ),
    );
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final directoryStart = _offset;
    for (final entry in _entries) {
      final bytes = entry.centralDirectoryBytes();
      _file.writeFromSync(bytes);
      _offset += bytes.length;
    }
    final size = _offset - directoryStart;
    final end = ByteData(22)
      ..setUint32(0, 0x06054b50, Endian.little)
      ..setUint16(4, 0, Endian.little)
      ..setUint16(6, 0, Endian.little)
      ..setUint16(8, _entries.length, Endian.little)
      ..setUint16(10, _entries.length, Endian.little)
      ..setUint32(12, size, Endian.little)
      ..setUint32(16, directoryStart, Endian.little)
      ..setUint16(20, 0, Endian.little);
    _file.writeFromSync(end.buffer.asUint8List());
    _offset += 22;
    await _file.flush();
    await _file.close();
  }
}

class _LocalHeader {
  _LocalHeader({
    required this.name,
    required this.crc,
    required this.size,
    required this.offset,
  });

  final List<int> name;
  final int crc;
  final int size;
  final int offset;

  int get dataOffset => offset + 30 + name.length;

  Uint8List bytes() {
    final data = ByteData(30 + name.length)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 0, Endian.little)
      ..setUint16(8, 0, Endian.little)
      ..setUint16(10, 0, Endian.little)
      ..setUint16(12, 0, Endian.little)
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, size, Endian.little)
      ..setUint32(22, size, Endian.little)
      ..setUint16(26, name.length, Endian.little)
      ..setUint16(28, 0, Endian.little);
    final out = data.buffer.asUint8List();
    out.setRange(30, 30 + name.length, name);
    return out;
  }
}

class _ZipEntry {
  const _ZipEntry({
    required this.name,
    required this.crc,
    required this.size,
    required this.offset,
  });

  final List<int> name;
  final int crc;
  final int size;
  final int offset;

  Uint8List centralDirectoryBytes() {
    final data = ByteData(46 + name.length)
      ..setUint32(0, 0x02014b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(8, 0, Endian.little)
      ..setUint16(10, 0, Endian.little)
      ..setUint16(12, 0, Endian.little)
      ..setUint16(14, 0, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, size, Endian.little)
      ..setUint32(24, size, Endian.little)
      ..setUint16(28, name.length, Endian.little)
      ..setUint16(30, 0, Endian.little)
      ..setUint16(32, 0, Endian.little)
      ..setUint16(34, 0, Endian.little)
      ..setUint16(36, 0, Endian.little)
      ..setUint32(38, 0, Endian.little)
      ..setUint32(42, offset, Endian.little);
    final out = data.buffer.asUint8List();
    out.setRange(46, 46 + name.length, name);
    return out;
  }
}

final List<int> _crcTable = List<int>.generate(256, (index) {
  var value = index;
  for (var bit = 0; bit < 8; bit++) {
    value = value & 1 == 1 ? 0xEDB88320 ^ (value >> 1) : value >> 1;
  }
  return value;
});

int _crc32Update(int crc, List<int> bytes) {
  var value = crc ^ 0xFFFFFFFF;
  for (final byte in bytes) {
    value = _crcTable[(value ^ byte) & 0xFF] ^ (value >> 8);
  }
  return value ^ 0xFFFFFFFF;
}

int _crc32(List<int> bytes) => _crc32Update(0, bytes);

String _uuid() {
  final random = math.Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String _sha256File(String path) {
  final digest = sha256.convert(File(path).readAsBytesSync());
  return digest.toString();
}

/// Builds the `native-v6-images` video board: one image graph whose bitmap is
/// swapped by CHANGE commands, plus a single MP3 timeline.
///
/// The frame list is streamed from disk because a ten-minute 15 fps segment is
/// thousands of JPEGs.
Future<NativeVideoBoard> buildNativeVideoBoard({
  required int width,
  required int height,
  required int fps,
  required int durationMs,
  required List<String> framePaths,
  required String audioPath,
  required String outputZipPath,
  required Uint8List screenshotPng,
  void Function(double percent)? onProgress,
  bool Function()? isCancelled,
}) async {
  if (durationMs <= 0) throw StateError('片段时长无效');
  if (framePaths.isEmpty) throw StateError('没有可用画面');
  final writer = await StoreZipWriter.create(outputZipPath);
  final pageId = _uuid();
  final graphId = _uuid();
  final rootId = _uuid();
  final fileName = '${_uuid()}_file.bin';
  final commandName = '${_uuid()}_command.bin';
  final audioBinName = '${_uuid()}_audio.bin';
  final audioName = '${_uuid()}.mp3';
  final names = <String>[];
  final hashes = <String>[];
  final times = <int>[];
  try {
    for (var i = 0; i < framePaths.length; i++) {
      if (isCancelled?.call() ?? false) throw StateError('已取消生成');
      names.add('${_uuid()}.jpg');
      hashes.add(_sha256File(framePaths[i]));
      times.add(math.min(durationMs - 1, (i * 1000 / fps).round()));
      if (i % 200 == 0 && onProgress != null) {
        onProgress(0.05 + 0.25 * i / math.max(1, framePaths.length));
      }
    }
    final audioHash = _sha256File(audioPath);

    final fileFields = <Uint8List>[
      for (var i = 0; i < names.length; i++)
        m(
          1,
          pbSer([
            s(1, names[i]),
            v(2, width),
            v(3, height),
            s(4, hashes[i]),
          ]),
        ),
    ];
    final fileBytes = pbSer(fileFields);

    final image = m(
      5,
      pbSer([
        s(1, graphId),
        v(2, 2),
        m(3, pbSer([f(3, width.toDouble()), f(4, height.toDouble())])),
        m(4, pbSer([f(2, 1), f(6, 1), f(10, 1)])),
        s(6, fileName),
        s(12, names.first),
      ]),
    );
    const limit = 3.4028234663852886e38;
    final root = pbSer([
      s(1, rootId),
      m(
        3,
        pbSer([f(1, -limit), f(2, -limit), f(3, limit), f(4, limit)]),
      ),
      m(4, pbSer([f(2, 1), f(6, 1), f(10, 1)])),
      image,
    ]);
    final snapshot = pbSer([
      m(1, pbSer([f(2, 1), f(6, 1), f(10, 1)])),
      m(2, root),
    ]);

    final commands = <Uint8List>[
      m(
        1,
        pbSer([
          v(1, 0),
          v(3, 0),
          v(4, 12),
          m(5, pbSer([m(1, root), v(2, -16777216)])),
        ]),
      ),
    ];
    var previous = 0;
    for (var i = 1; i < names.length; i++) {
      final delay = times[i] - previous;
      previous = times[i];
      commands.add(
        m(
          1,
          pbSer([
            v(1, delay),
            v(3, 1),
            v(4, 4),
            m(5, pbSer([s(1, graphId), v(2, 2), s(8, names[i])])),
          ]),
        ),
      );
    }
    commands.add(
      m(
        1,
        pbSer([v(1, durationMs - previous), v(3, 1), v(4, 10)]),
      ),
    );
    final commandBytes = pbSer(commands);
    final audioBytes = pbSer([
      m(
        1,
        pbSer([
          v(1, 0),
          v(2, durationMs),
          v(3, 1),
          v(4, 6),
          m(5, pbSer([s(1, audioName), v(2, durationMs), s(3, audioHash)])),
        ]),
      ),
    ]);
    Uint8List record(int number, String name, Uint8List data) =>
        m(number, pbSer([s(1, name), s(2, sha256.convert(data).toString())]));
    final routerBytes = pbSer([
      record(1, commandName, commandBytes),
      record(2, audioBinName, audioBytes),
      record(5, fileName, fileBytes),
    ]);
    final now = DateTime.now().millisecondsSinceEpoch;
    final headerBytes = pbSer([
      v(1, 6),
      v(2, width),
      v(3, height),
      v(4, now),
      v(5, now),
      v(6, durationMs),
      v(10, -16777216),
      v(11, -16777216),
    ]);

    await writer.addBytes('page_router.bin', pbSer([m(1, pbSer([s(1, pageId)]))]));
    await writer.addBytes(
      'toolbox/native-board.json',
      Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, Object?>{
            'format': 1,
            'renderer': 'native-v6-images',
            'fps': fps,
            'durationMs': durationMs,
            'frameCount': framePaths.length,
            'width': width,
            'height': height,
          }),
        ),
      ),
    );
    await writer.addBytes('$pageId/header.bin', headerBytes);
    await writer.addBytes('$pageId/snapshot.bin', snapshot);
    await writer.addBytes('$pageId/$commandName', commandBytes);
    await writer.addBytes('$pageId/$audioBinName', audioBytes);
    await writer.addBytes('$pageId/$fileName', fileBytes);
    await writer.addBytes('$pageId/router.bin', routerBytes);
    await writer.addBytes('$pageId/screenshot.png', screenshotPng);
    await writer.addFile('res/audio/$audioName', audioPath);
    for (var i = 0; i < framePaths.length; i++) {
      if (isCancelled?.call() ?? false) throw StateError('已取消生成');
      await writer.addFile('res/image/${names[i]}', framePaths[i]);
      if (i % 100 == 0 && onProgress != null) {
        onProgress(0.3 + 0.6 * i / math.max(1, framePaths.length));
      }
    }
    await writer.close();
    onProgress?.call(1);
    return NativeVideoBoard(
      zipPath: outputZipPath,
      durationMs: durationMs,
      frameCount: framePaths.length,
      byteCount: writer.byteCount,
    );
  } catch (error) {
    try {
      await writer.close();
    } catch (_) {}
    rethrow;
  }
}
