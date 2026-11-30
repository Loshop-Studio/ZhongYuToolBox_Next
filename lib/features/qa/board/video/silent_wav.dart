import 'dart:io';
import 'dart:typed_data';

/// Builds a silent mono 16-bit WAV for sources without an audio track.
///
/// The native board accepts `wav` resources, so a video without sound still
/// gets a playable timeline of the exact requested length.
Uint8List buildSilentWav(int durationMs, {int sampleRate = 22050}) {
  final samples = (durationMs * sampleRate / 1000).round().clamp(1, 1 << 28);
  final dataBytes = samples * 2;
  final out = Uint8List(44 + dataBytes);
  final view = ByteData.view(out.buffer);
  void ascii(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      out[offset + i] = value.codeUnitAt(i);
    }
  }

  ascii(0, 'RIFF');
  view.setUint32(4, 36 + dataBytes, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  view.setUint32(16, 16, Endian.little);
  view.setUint16(20, 1, Endian.little);
  view.setUint16(22, 1, Endian.little);
  view.setUint32(24, sampleRate, Endian.little);
  view.setUint32(28, sampleRate * 2, Endian.little);
  view.setUint16(32, 2, Endian.little);
  view.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  view.setUint32(40, dataBytes, Endian.little);
  return out;
}

/// Writes the silent track next to the other artifacts.
Future<String> writeSilentWav(String directory, int durationMs) async {
  final file = File('$directory${Platform.pathSeparator}silence.wav');
  await file.writeAsBytes(buildSilentWav(durationMs), flush: true);
  return file.path;
}
