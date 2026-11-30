import 'dart:convert';
import 'dart:typed_data';

/// Minimal protobuf wire-format writer used by the native board archive.
///
/// The 中育 board containers are protobuf messages whose field numbers differ
/// from the generated `zy_board_renderer` models in a few places (command
/// payloads are opaque byte blobs on the receiving side). Writing the exact
/// wire bytes keeps a single source of truth for the archive layout instead of
/// re-mapping generated classes that only partially cover the protocol.
Uint8List _varint(int value) {
  final out = <int>[];
  var v = value;
  // Dart ints are 64-bit two's complement; negative values must be encoded as
  // their unsigned 64-bit form, exactly like protobuf int32/int64 do.
  while (true) {
    final byte = v & 0x7f;
    v = v >>> 7;
    if (v == 0) {
      out.add(byte);
      return Uint8List.fromList(out);
    }
    out.add(byte | 0x80);
  }
}

Uint8List _tag(int field, int wire) => _varint((field << 3) | wire);

/// Varint field (wire type 0).
Uint8List v(int field, int value) => _concat([_tag(field, 0), _varint(value)]);

/// Length-delimited field (wire type 2).
Uint8List bytesField(int field, List<int> value) {
  final data = value is Uint8List ? value : Uint8List.fromList(value);
  return _concat([_tag(field, 2), _varint(data.length), data]);
}

/// UTF-8 string field (wire type 2).
Uint8List s(int field, String value) => bytesField(field, utf8.encode(value));

/// Embedded message field (wire type 2).
Uint8List m(int field, Uint8List value) => bytesField(field, value);

/// 32-bit float field (wire type 5).
Uint8List f(int field, double value) {
  final tag = _tag(field, 5);
  final out = Uint8List(tag.length + 4);
  out.setRange(0, tag.length, tag);
  ByteData.view(out.buffer).setFloat32(tag.length, value, Endian.little);
  return out;
}

Uint8List _concat(List<Uint8List> parts) {
  var length = 0;
  for (final part in parts) {
    length += part.length;
  }
  final out = Uint8List(length);
  var offset = 0;
  for (final part in parts) {
    out.setRange(offset, offset + part.length, part);
    offset += part.length;
  }
  return out;
}

Uint8List pbSer(List<Uint8List> fields) => _concat(fields);
