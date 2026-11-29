import 'dart:typed_data';

/// 水印载荷的位级布局（112 位 = 14 字节，MSB 在前）。
///
/// | 位区间 | 长度 | 字段 |
/// |--------|------|------|
/// | 0-3    | 4    | 版本 |
/// | 4-7    | 4    | 学校索引（0-15，15 表示不在对照表） |
/// | 8-31   | 24   | 用户 ID |
/// | 32-63  | 32   | Unix 秒（UTC） |
/// | 64-71  | 8    | 序号（同一秒多次导出时区分） |
/// | 72-75  | 4    | 对照表版本 |
/// | 76-79  | 4    | 保留，置 0 |
/// | 80-111 | 32   | CRC-32（覆盖 0-79 位） |
class WatermarkLayout {
  WatermarkLayout._();

  static const int totalBits = 112;
  static const int totalBytes = totalBits ~/ 8;

  static const int versionBits = 4;
  static const int schoolBits = 4;
  static const int uidBits = 24;
  static const int timeBits = 32;
  static const int seqBits = 8;
  static const int tableVersionBits = 4;
  static const int reservedBits = 4;
  static const int crcBits = 32;

  static const int versionOffset = 0;
  static const int schoolOffset = versionOffset + versionBits;
  static const int uidOffset = schoolOffset + schoolBits;
  static const int timeOffset = uidOffset + uidBits;
  static const int seqOffset = timeOffset + timeBits;
  static const int tableVersionOffset = seqOffset + seqBits;
  static const int reservedOffset = tableVersionOffset + tableVersionBits;
  static const int crcOffset = reservedOffset + reservedBits;

  static const int currentVersion = 2;

  /// 学校索引上限（4 位）。
  static const int maxSchoolIndex = 15;

  /// 不在对照表中的学校统一使用该索引。
  static const int unknownSchoolIndex = 15;

  /// 当前对照表版本，学校表增改时递增。
  static const int currentTableVersion = 1;

  static const int maxUid = 0xFFFFFF;
}

/// CRC-32（IEEE 802.3，多项式 0xEDB88320，初值/异或均为 0xFFFFFFFF）。
class WatermarkCrc32 {
  WatermarkCrc32._();

  static int of(List<int> bytes) {
    var crc = 0xFFFFFFFF;
    for (final byte in bytes) {
      crc ^= byte & 0xFF;
      for (var i = 0; i < 8; i++) {
        crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
      }
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }
}

class WatermarkPayload {
  const WatermarkPayload({
    required this.schoolIndex,
    required this.uid,
    required this.timestampSeconds,
    this.seq = 0,
    this.tableVersion = WatermarkLayout.currentTableVersion,
    this.version = WatermarkLayout.currentVersion,
  });

  final int version;
  final int schoolIndex;
  final int uid;
  final int timestampSeconds;
  final int seq;
  final int tableVersion;

  DateTime get time =>
      DateTime.fromMillisecondsSinceEpoch(timestampSeconds * 1000, isUtc: true);

  bool get isKnownSchool => schoolIndex != WatermarkLayout.unknownSchoolIndex;

  /// 112 位，MSB 在前。
  List<int> toBits() {
    final bits = List<int>.filled(WatermarkLayout.totalBits, 0);
    void put(int offset, int value, int width) {
      for (var i = 0; i < width; i++) {
        bits[offset + i] = (value >> (width - 1 - i)) & 1;
      }
    }

    put(WatermarkLayout.versionOffset, version, WatermarkLayout.versionBits);
    put(WatermarkLayout.schoolOffset, schoolIndex, WatermarkLayout.schoolBits);
    put(WatermarkLayout.uidOffset, uid, WatermarkLayout.uidBits);
    put(WatermarkLayout.timeOffset, timestampSeconds, WatermarkLayout.timeBits);
    put(WatermarkLayout.seqOffset, seq, WatermarkLayout.seqBits);
    put(
      WatermarkLayout.tableVersionOffset,
      tableVersion,
      WatermarkLayout.tableVersionBits,
    );
    final crc = WatermarkCrc32.of(
      packBits(bits.sublist(0, WatermarkLayout.crcOffset)),
    );
    put(WatermarkLayout.crcOffset, crc, WatermarkLayout.crcBits);
    return bits;
  }

  Uint8List toBytes() => packBits(toBits());

  /// 对前 80 位（版本 ~ 保留位）计算的 CRC-32。
  int get crc32 => WatermarkCrc32.of(
    packBits(toBits().sublist(0, WatermarkLayout.crcOffset)),
  );

  /// 解析 112 位并校验 CRC，失败返回 null。
  static WatermarkPayload? tryParse(List<int> bits, {bool verifyCrc = true}) {
    if (bits.length != WatermarkLayout.totalBits) return null;
    int take(int offset, int width) {
      var value = 0;
      for (var i = 0; i < width; i++) {
        value = (value << 1) | (bits[offset + i] & 1);
      }
      return value;
    }

    final version = take(
      WatermarkLayout.versionOffset,
      WatermarkLayout.versionBits,
    );
    if (version != WatermarkLayout.currentVersion) return null;

    final payload = WatermarkPayload(
      version: version,
      schoolIndex: take(
        WatermarkLayout.schoolOffset,
        WatermarkLayout.schoolBits,
      ),
      uid: take(WatermarkLayout.uidOffset, WatermarkLayout.uidBits),
      timestampSeconds: take(
        WatermarkLayout.timeOffset,
        WatermarkLayout.timeBits,
      ),
      seq: take(WatermarkLayout.seqOffset, WatermarkLayout.seqBits),
      tableVersion: take(
        WatermarkLayout.tableVersionOffset,
        WatermarkLayout.tableVersionBits,
      ),
    );
    if (verifyCrc) {
      final expected = take(WatermarkLayout.crcOffset, WatermarkLayout.crcBits);
      if (expected != payload.crc32) return null;
    }
    return payload;
  }

  static WatermarkPayload? tryParseBytes(
    Uint8List bytes, {
    bool verifyCrc = true,
  }) {
    if (bytes.length < WatermarkLayout.totalBytes) return null;
    return tryParse(unpackBits(bytes), verifyCrc: verifyCrc);
  }

  /// 24 位用户 ID：数字且在范围内直接用，否则退化为稳定的 24 位 FNV-1a 摘要。
  static int normalizeUid(String raw) {
    final value = int.tryParse(raw.trim());
    if (value != null && value >= 0 && value <= WatermarkLayout.maxUid) {
      return value;
    }
    var hash = 0x811C9DC5;
    for (final unit in raw.trim().codeUnits) {
      hash ^= unit & 0xFF;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return (hash ^ (hash >> 16)) & WatermarkLayout.maxUid;
  }

  /// 把 112 位打包成 14 字节（MSB 在前）。
  static Uint8List packBits(List<int> bits) {
    final bytes = Uint8List(bits.length ~/ 8);
    for (var i = 0; i < bytes.length; i++) {
      var value = 0;
      for (var j = 0; j < 8; j++) {
        value = (value << 1) | (bits[i * 8 + j] & 1);
      }
      bytes[i] = value;
    }
    return bytes;
  }

  static List<int> unpackBits(Uint8List bytes) {
    final bits = <int>[];
    for (final byte in bytes) {
      for (var j = 7; j >= 0; j--) {
        bits.add((byte >> j) & 1);
      }
    }
    return bits;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': version,
    'schoolIndex': schoolIndex,
    'uid': uid,
    'timestampSeconds': timestampSeconds,
    'timeUtc': time.toIso8601String(),
    'seq': seq,
    'tableVersion': tableVersion,
    'hex': _hex(toBytes()),
  };

  @override
  String toString() =>
      'WatermarkPayload(school=$schoolIndex uid=$uid '
      'time=${time.toIso8601String()} seq=$seq v$version t$tableVersion)';

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
