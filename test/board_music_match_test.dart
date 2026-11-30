import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhongyu_toolbox/features/qa/board/music/music_lookup.dart';

String _encodeKrc(String text) {
  const key = <int>[
    64, 71, 97, 119, 94, 50, 116, 71, 81, 54, 49, 45, 206, 210, 110, 105,
  ];
  // KRC stores deflate(plaintext) XOR key, prefixed by "krc1".
  final compressed = Uint8List.fromList(ZLibEncoder().encode(utf8.encode(text)));
  for (var i = 0; i < compressed.length; i++) {
    compressed[i] ^= key[i % key.length];
  }
  final payload = <int>[...ascii.encode('krc1'), ...compressed];
  return base64.encode(payload);
}

void main() {
  test('similarity and match score mirror the source project', () {
    expect(musicSimilarity('晴天', '晴天'), 1);
    expect(musicSimilarity('晴天', '晴天 (Live)'), lessThan(1));
    expect(musicSimilarity('', 'x'), 0);
    const request = MusicSearchRequest(
      title: '晴天',
      artist: '周杰伦',
      album: '叶惠美',
      durationMs: 269000,
    );
    const candidate = MusicCandidate(
      provider: 'netease',
      id: '1',
      title: '晴天',
      artist: '周杰伦',
      album: '叶惠美',
      durationMs: 269000,
    );
    expect(matchScore(request, candidate), 100);
  });

  test('cleanLrc normalises timestamps and keeps order', () {
    final cleaned = cleanLrc('[00:12]第一句\r\n[00:15.50]第二句');
    expect(cleaned.split('\n'), <String>['[00:12.000]第一句', '[00:15.500]第二句']);
  });

  test('convertYrc turns netease word timing into enhanced LRC', () {
    const yrc = '[12000,3000](12000,500,0)你(12500,700,0)好';
    final converted = convertYrc(yrc);
    expect(converted, startsWith('[00:12.000]'));
    expect(converted, contains('<00:12.000>你'));
    expect(converted, contains('<00:12.500>好'));
    expect(converted, endsWith('<00:13.200>'));
  });

  test('mergeTranslation pairs translations by nearest timestamp', () {
    const original = '[00:10.000]Hello\n[00:20.000]World';
    const translated = '[00:10.200]你好\n[00:20.100]世界';
    final merged = mergeTranslation(original, translated, original);
    expect(merged, contains('[00:10.000]你好'));
    expect(merged, contains('[00:20.000]世界'));
  });

  test('krc payload round-trips and converts to enhanced LRC', () {
    const source = '[1000,2000]<0,500,0>你<500,600,0>好\n';
    final encoded = _encodeKrc(source);
    expect(decodeKrc(encoded), source);
    final converted = convertKrc(source);
    expect(converted.wordLevel, isTrue);
    expect(converted.original, startsWith('[00:01.000]'));
    expect(converted.original, contains('<00:01.000>你'));
  });

  test('netease request encryption is stable hex', () {
    final encrypted = encryptNeteaseRequest('/api/song/lyric/v1', '{"id":1}');
    expect(RegExp(r'^[0-9A-F]+$').hasMatch(encrypted), isTrue);
    expect(encrypted.length % 32, 0);
    expect(
      encrypted,
      encryptNeteaseRequest('/api/song/lyric/v1', '{"id":1}'),
    );
  });
}
