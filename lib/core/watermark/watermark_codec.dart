import 'dart:math' as math;
import 'dart:typed_data';

import 'watermark_payload.dart';

/// 一次成功提取的结果。
class WatermarkExtraction {
  const WatermarkExtraction({
    required this.payload,
    required this.margin,
    required this.phaseRow,
    required this.phaseCol,
    required this.residualX,
    required this.residualY,
    required this.blocks,
  });

  final WatermarkPayload payload;

  /// 每位相关值绝对值的最小值（按样本数归一），越大越可靠。
  final double margin;

  /// 命中的同步相位，便于排查。
  final int phaseRow;
  final int phaseCol;
  final int residualX;
  final int residualY;

  /// 参与计算的 8x8 块数量。
  final int blocks;
}

/// 8x8 DCT 中频扩频水印。
///
/// 嵌入：把 [payload] 的 112 位按 `(行%8)*16 + 列%16` 映射到 16x16 块的瓦片上，
/// 用 ±1 伪随机码调制亮度通道的 (2,1) 与 (1,2) 两个中频系数。
///
/// 提取：按同样的映射做相关求和取符号，先搜同步相位再校验 CRC。
/// 任意 8 行 × 16 列的块窗口都包含全部 112 位，因此裁剪后仍可解。
class WatermarkCodec {
  WatermarkCodec._();

  /// 嵌入强度（亮度域）。1MP 图约 40 dB PSNR。
  static const double alpha = 10.0;

  /// 每比特在瓦片内占 8 行 × 16 列的位置，行方向重复 2 次作为两个样本。
  static const int tileRows = 16;
  static const int tileCols = 16;
  static const int bitRows = 8;
  static const int bitCols = 16;

  /// 每比特最少样本数：低于该值就不打水印（图太小，解不回来）。
  static const int minBlocksPerBit = 8;

  static final Float64List _dct = _buildDct();
  static final Float64List _pattern = _buildPattern();
  static final Float64List _chipTable = _buildChipTable();

  static Float64List _buildDct() {
    final m = Float64List(64);
    for (var u = 0; u < 8; u++) {
      for (var r = 0; r < 8; r++) {
        m[u * 8 + r] = u == 0
            ? math.sqrt(1 / 8)
            : math.sqrt(2 / 8) * math.cos((2 * r + 1) * u * math.pi / 16);
      }
    }
    return m;
  }

  /// 修改 C[2][1] 或 C[1][2] 时对应的空间域增量基。
  static Float64List _buildPattern() {
    final p = Float64List(64);
    for (var r = 0; r < 8; r++) {
      for (var c = 0; c < 8; c++) {
        p[r * 8 + c] =
            _dct[2 * 8 + r] * _dct[1 * 8 + c] +
            _dct[1 * 8 + r] * _dct[2 * 8 + c];
      }
    }
    return p;
  }

  static Float64List _buildChipTable() {
    final table = Float64List(WatermarkLayout.totalBits * 2);
    for (var bit = 0; bit < WatermarkLayout.totalBits; bit++) {
      for (var sample = 0; sample < 2; sample++) {
        table[bit * 2 + sample] = _chip(bit, sample);
      }
    }
    return table;
  }

  /// ±1 扩频码。必须与油猴脚本里的实现逐位一致。
  static double _chip(int bit, int sample) {
    var h = (bit * 2654435761 + sample * 40503 + 20261128 * 97) & 0xFFFFFFFF;
    h ^= h >> 13;
    h = (h * 1274126177) & 0xFFFFFFFF;
    h ^= h >> 16;
    return (h & 1) == 1 ? 1.0 : -1.0;
  }

  static int _bitIndex(int row, int col) =>
      ((row % bitRows) * bitCols + (col % bitCols)) % WatermarkLayout.totalBits;

  static int _sampleIndex(int row) => (row % tileRows) ~/ 8;

  /// 能否嵌入：块数要够，否则每比特样本太少。
  static bool canEmbed(int width, int height) {
    final blocks = (width ~/ 8) * (height ~/ 8);
    return blocks >= WatermarkLayout.totalBits * minBlocksPerBit;
  }

  /// 返回带水印的 RGBA 副本（不修改入参）。
  static Uint8List embedRgba(
    Uint8List rgba,
    int width,
    int height,
    List<int> bits,
  ) {
    if (bits.length != WatermarkLayout.totalBits) {
      throw ArgumentError('水印载荷必须是 ${WatermarkLayout.totalBits} 位');
    }
    final out = Uint8List.fromList(rgba);
    final w8 = width ~/ 8;
    final h8 = height ~/ 8;
    for (var by = 0; by < h8; by++) {
      final sample = _sampleIndex(by);
      for (var bx = 0; bx < w8; bx++) {
        final bit = _bitIndex(by, bx);
        final sign = bits[bit] == 1 ? 1.0 : -1.0;
        final gain = alpha * sign * _chipTable[bit * 2 + sample];
        for (var r = 0; r < 8; r++) {
          final rowOffset = ((by * 8 + r) * width + bx * 8) * 4;
          for (var c = 0; c < 8; c++) {
            final delta = gain * _pattern[r * 8 + c];
            final i = rowOffset + c * 4;
            out[i] = _clampByte(out[i] + delta);
            out[i + 1] = _clampByte(out[i + 1] + delta);
            out[i + 2] = _clampByte(out[i + 2] + delta);
          }
        }
      }
    }
    return out;
  }

  static int _clampByte(double value) {
    if (value <= 0) return 0;
    if (value >= 255) return 255;
    return (value + 0.5).floor();
  }

  /// 提取水印。[deep] 为 true 时会遍历 8x8 像素相位（慢，但能救回裁到非 8 倍数的图）。
  static WatermarkExtraction? extract(
    Uint8List rgba,
    int width,
    int height, {
    bool deep = false,
  }) {
    WatermarkExtraction? best;
    for (var ry = 0; ry < (deep ? 8 : 1); ry++) {
      for (var rx = 0; rx < (deep ? 8 : 1); rx++) {
        final found = _extractAt(rgba, width, height, rx, ry);
        if (found != null) {
          if (!deep) return found;
          if (best == null || found.margin > best.margin) best = found;
        }
      }
    }
    return best;
  }

  static WatermarkExtraction? _extractAt(
    Uint8List rgba,
    int width,
    int height,
    int rx,
    int ry,
  ) {
    final w8 = (width - rx) ~/ 8;
    final h8 = (height - ry) ~/ 8;
    if (w8 <= 0 || h8 <= 0) return null;
    if (w8 * h8 < WatermarkLayout.totalBits) return null;

    final values = _blockValues(rgba, width, height, rx, ry, w8, h8);
    final scores = Float64List(WatermarkLayout.totalBits);
    final counts = Int32List(WatermarkLayout.totalBits);

    WatermarkExtraction? best;
    for (var a = 0; a < tileRows; a++) {
      for (var b = 0; b < tileCols; b++) {
        scores.fillRange(0, scores.length, 0);
        counts.fillRange(0, counts.length, 0);
        for (var by = 0; by < h8; by++) {
          final rowBase = by * w8;
          final bitBase = ((by + a) % bitRows) * bitCols;
          final sample = ((by + a) % tileRows) ~/ 8;
          for (var bx = 0; bx < w8; bx++) {
            final bit =
                (bitBase + (bx + b) % bitCols) % WatermarkLayout.totalBits;
            scores[bit] += values[rowBase + bx] * _chipTable[bit * 2 + sample];
            counts[bit]++;
          }
        }
        var margin = double.infinity;
        for (var i = 0; i < counts.length; i++) {
          if (counts[i] == 0) {
            margin = 0;
            break;
          }
          final normalized = (scores[i] / counts[i]).abs();
          if (normalized < margin) margin = normalized;
        }
        if (margin <= 0) continue;

        final bits = List<int>.generate(
          WatermarkLayout.totalBits,
          (i) => scores[i] > 0 ? 1 : 0,
        );
        final payload = WatermarkPayload.tryParse(bits);
        if (payload == null) continue;
        final extraction = WatermarkExtraction(
          payload: payload,
          margin: margin,
          phaseRow: a,
          phaseCol: b,
          residualX: rx,
          residualY: ry,
          blocks: w8 * h8,
        );
        if (best == null || extraction.margin > best.margin) best = extraction;
      }
    }
    return best;
  }

  /// 每个 8x8 块的载波值：(C[2][1] + C[1][2]) / 2，只算这两个系数。
  static Float64List _blockValues(
    Uint8List rgba,
    int width,
    int height,
    int rx,
    int ry,
    int w8,
    int h8,
  ) {
    final values = Float64List(w8 * h8);
    for (var by = 0; by < h8; by++) {
      final y0 = ry + by * 8;
      for (var bx = 0; bx < w8; bx++) {
        final x0 = rx + bx * 8;
        var s1 = 0.0;
        var s2 = 0.0;
        for (var r = 0; r < 8; r++) {
          final rowOffset = ((y0 + r) * width + x0) * 4;
          var h1 = 0.0;
          var h2 = 0.0;
          for (var c = 0; c < 8; c++) {
            final i = rowOffset + c * 4;
            final luma =
                0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2];
            h1 += luma * _dct[1 * 8 + c];
            h2 += luma * _dct[2 * 8 + c];
          }
          s1 += h1 * _dct[2 * 8 + r];
          s2 += h2 * _dct[1 * 8 + r];
        }
        values[by * w8 + bx] = 0.5 * (s1 + s2);
      }
    }
    return values;
  }
}
