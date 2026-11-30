import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:pointycastle/export.dart' as pc;

/// One search request, mirroring the source project's contract.
class MusicSearchRequest {
  const MusicSearchRequest({
    this.title = '',
    this.artist = '',
    this.album = '',
    this.durationMs = 0,
    this.query = '',
    this.limit = 24,
    this.providers = const <String>['netease', 'lrclib', 'kugou', 'qq'],
  });

  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String query;
  final int limit;
  final List<String> providers;

  String get keyword => query.trim().isNotEmpty
      ? query.trim()
      : '$title $artist'.trim();
}

class MusicCandidate {
  const MusicCandidate({
    required this.provider,
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    this.score = 0,
    this.coverUrl,
    this.sourceUrl,
    this.year,
    this.hasLyrics,
    this.hasWordTiming,
  });

  final String provider;
  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final double score;
  final String? coverUrl;
  final String? sourceUrl;
  final String? year;
  final bool? hasLyrics;
  final bool? hasWordTiming;

  String get key => '$provider:$id';

  MusicCandidate withScore(double value) => MusicCandidate(
    provider: provider,
    id: id,
    title: title,
    artist: artist,
    album: album,
    durationMs: durationMs,
    score: value,
    coverUrl: coverUrl,
    sourceUrl: sourceUrl,
    year: year,
    hasLyrics: hasLyrics,
    hasWordTiming: hasWordTiming,
  );
}

class MusicDetails {
  const MusicDetails({
    required this.candidate,
    this.lyrics = '',
    this.originalLyrics = '',
    this.translationLyrics = '',
    this.romanizationLyrics = '',
    this.plainLyrics = '',
    this.wordLevel = false,
    this.lyricsSource = '',
    this.warnings = const <String>[],
  });

  final MusicCandidate candidate;
  final String lyrics;
  final String originalLyrics;
  final String translationLyrics;
  final String romanizationLyrics;
  final String plainLyrics;
  final bool wordLevel;
  final String lyricsSource;
  final List<String> warnings;

  bool get hasLyrics => lyrics.trim().isNotEmpty;
}

class MusicSearchResult {
  const MusicSearchResult({
    required this.candidates,
    required this.warnings,
    this.bestCandidateId,
    this.autoMatch = false,
  });

  final List<MusicCandidate> candidates;
  final List<String> warnings;
  final String? bestCandidateId;
  final bool autoMatch;
}

const Map<String, String> musicProviderLabels = <String, String>{
  'netease': '网易云音乐',
  'lrclib': 'LRCLIB',
  'kugou': '酷狗音乐',
  'qq': 'QQ 音乐',
  'itunes': 'Apple iTunes',
  'musicbrainz': 'MusicBrainz',
};

bool isExtraMusicSource(String provider) =>
    provider == 'kugou' ||
    provider == 'qq' ||
    provider == 'itunes' ||
    provider == 'musicbrainz';

String musicErrorText(Object? error) {
  if (error == null) return '未知错误';
  if (error is DioException) {
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return '网络错误';
    }
    final status = error.response?.statusCode;
    if (status != null && status >= 500) return '网络错误';
    if (status == 404) return '此来源暂不可用';
    if (status == 429) return '请求过于频繁，请稍后重试';
    return '网络错误';
  }
  if (error is FormatException) return '音乐来源返回的数据无效';
  final text = error.toString().replaceFirst('Exception: ', '').trim();
  if (text.length > 160) return text.substring(0, 160);
  return text.isEmpty ? '此来源暂不可用' : text;
}

String _cleanText(String? value) =>
    (value ?? '').replaceAll(RegExp(r'[\r\n\x00-\x1f]'), ' ').trim();

String _normalize(String text) => text
    .runes
    .map((rune) => String.fromCharCode(rune))
    .join()
    .toLowerCase()
    .replaceAll(RegExp(r'[\p{P}\p{S}\s]', unicode: true), '');

double musicSimilarity(String a, String b) {
  final left = _normalize(a), right = _normalize(b);
  if (left.isEmpty || right.isEmpty) return 0;
  if (left == right) return 1;
  var previous = List<int>.generate(right.length + 1, (index) => index);
  for (var i = 1; i <= left.length; i++) {
    final current = List<int>.filled(right.length + 1, 0)..[0] = i;
    for (var j = 1; j <= right.length; j++) {
      current[j] = math.min(
        math.min(current[j - 1] + 1, previous[j] + 1),
        previous[j - 1] + (left[i - 1] == right[j - 1] ? 0 : 1),
      );
    }
    previous = current;
  }
  return 1 - previous[right.length] / math.max(left.length, right.length);
}

double artistSimilarity(String a, String b) {
  final parts = b.split(RegExp(r'[;/、]'));
  var best = musicSimilarity(a, b);
  for (final part in parts) {
    best = math.max(best, musicSimilarity(a, part));
  }
  return best;
}

double matchScore(MusicSearchRequest request, MusicCandidate candidate) {
  final title = request.title.isEmpty
      ? musicSimilarity(request.query, '${candidate.title} ${candidate.artist}')
      : musicSimilarity(request.title, candidate.title);
  var score = title * 60, total = 60.0;
  if (request.artist.isNotEmpty) {
    score += artistSimilarity(request.artist, candidate.artist) * 25;
    total += 25;
  }
  if (request.album.isNotEmpty) {
    score += musicSimilarity(request.album, candidate.album) * 10;
    total += 10;
  }
  if (request.durationMs > 0 && candidate.durationMs > 0) {
    score +=
        math.max(
          0,
          1 - (request.durationMs - candidate.durationMs).abs() / 12000,
        ) *
        5;
    total += 5;
  }
  return (score / total * 1000).round() / 10;
}

/// Searches every provider ported from the source project.
class MusicLookupService {
  MusicLookupService({Dio? client})
    : _client =
          client ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 22),
              headers: const <String, String>{
                'User-Agent': 'SuishendaAssistant/1.0 (music-match)',
                'Accept': 'application/json',
              },
            ),
          );

  final Dio _client;

  Future<MusicSearchResult> search(MusicSearchRequest input) async {
    final request = _validate(input);
    final chosen = <String>{
      for (final provider in request.providers)
        if (musicProviderLabels.containsKey(provider)) provider,
    };
    final native = <String>[
      for (final provider in chosen)
        if (provider == 'netease' || provider == 'lrclib') provider,
    ];
    final extras = <String>[
      for (final provider in chosen)
        if (isExtraMusicSource(provider)) provider,
    ];
    final warnings = <String>[];
    final candidates = <MusicCandidate>[];
    await Future.wait(<Future<void>>[
      if (native.isNotEmpty)
        () async {
          try {
            candidates.addAll(await _searchNative(request, native));
          } catch (error) {
            warnings.add('网易云 / LRCLIB 查询失败：${musicErrorText(error)}');
          }
        }(),
      if (extras.isNotEmpty)
        () async {
          try {
            final result = await _searchExtra(request, extras);
            candidates.addAll(result.$1);
            warnings.addAll(result.$2);
          } catch (error) {
            warnings.add('其他音乐来源查询失败：${musicErrorText(error)}');
          }
        }(),
    ]);
    final sorted = candidates.where((item) => chosen.contains(item.provider)).toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) return byScore;
        return (a.provider == 'netease' ? 0 : 1)
            .compareTo(b.provider == 'netease' ? 0 : 1);
      });
    final limited = sorted.take(request.limit.clamp(1, 24)).toList();
    if (limited.isEmpty) {
      return MusicSearchResult(candidates: limited, warnings: warnings);
    }
    final best = limited.first;
    final ambiguous = request.artist.isEmpty &&
        limited.any(
          (candidate) =>
              candidate.score >= best.score - 4 &&
              musicSimilarity(best.title, candidate.title) >= .93 &&
              musicSimilarity(best.artist, candidate.artist) < .8 &&
              (request.durationMs <= 0 ||
                  candidate.durationMs <= 0 ||
                  (request.durationMs - candidate.durationMs).abs() <= 3500),
        );
    final autoMatch = !ambiguous &&
        best.score >= 88 &&
        musicSimilarity(request.title, best.title) >= .93 &&
        (request.artist.isEmpty ||
            artistSimilarity(request.artist, best.artist) >= .8) &&
        (request.durationMs <= 0 ||
            best.durationMs <= 0 ||
            (request.durationMs - best.durationMs).abs() <= 3500) &&
        (request.artist.isNotEmpty || request.durationMs > 0);
    if (ambiguous) {
      warnings.add('找到同名歌曲的多个演唱版本，请填写歌手或自行选择，暂不自动套用。');
    }
    return MusicSearchResult(
      candidates: limited,
      warnings: warnings,
      bestCandidateId: best.key,
      autoMatch: autoMatch,
    );
  }

  MusicSearchRequest _validate(MusicSearchRequest request) {
    final title = _cleanText(request.title);
    final artist = _cleanText(request.artist);
    final album = _cleanText(request.album);
    final query = _cleanText(request.query);
    if (title.isEmpty && query.isEmpty) {
      throw StateError('请输入歌曲名或搜索关键词');
    }
    if (title.length > 300 ||
        artist.length > 300 ||
        album.length > 300 ||
        query.length > 600) {
      throw StateError('搜索文字过长');
    }
    if (request.durationMs < 0 || request.durationMs > 86400000) {
      throw StateError('歌曲时长无效');
    }
    return MusicSearchRequest(
      title: title,
      artist: artist,
      album: album,
      durationMs: request.durationMs,
      query: query,
      limit: request.limit.clamp(1, 24),
      providers: request.providers,
    );
  }

  // -------------------------------------------------------------------------
  // Native providers (netease / lrclib)
  // -------------------------------------------------------------------------

  Future<List<MusicCandidate>> _searchNative(
    MusicSearchRequest request,
    List<String> providers,
  ) async {
    final results = <MusicCandidate>[];
    await Future.wait(<Future<void>>[
      if (providers.contains('netease'))
        () async {
          try {
            results.addAll(await _searchNetease(request));
          } catch (_) {}
        }(),
      if (providers.contains('lrclib'))
        () async {
          try {
            results.addAll(await _searchLrclib(request));
          } catch (_) {}
        }(),
    ]);
    return <MusicCandidate>[
      for (final candidate in results)
        if (RegExp(r'^[1-9]\d{0,17}$').hasMatch(candidate.id) &&
            candidate.title.isNotEmpty)
          candidate.withScore(matchScore(request, candidate)),
    ]..sort((a, b) => b.score.compareTo(a.score));
  }

  Future<List<MusicCandidate>> _searchNetease(MusicSearchRequest request) async {
    final keyword = request.query.isNotEmpty
        ? request.query
        : '${request.title} ${request.artist}'.trim();
    final response = await _client.get<dynamic>(
      'https://music.163.com/api/search/get/web',
      queryParameters: <String, dynamic>{
        's': keyword,
        'type': 1,
        'limit': 24,
        'offset': 0,
      },
      options: Options(headers: <String, String>{
        'Referer': 'https://music.163.com/',
      }),
    );
    final body = _asMap(response.data);
    _ensureNetease(body);
    final songs = _asMap(body['result'])['songs'];
    if (songs is! List) return const <MusicCandidate>[];
    return <MusicCandidate>[
      for (final song in songs.whereType<Map>())
        _neteaseCandidate(Map<String, dynamic>.from(song)),
    ];
  }

  MusicCandidate _neteaseCandidate(Map<String, dynamic> song) {
    final album = _asMap(song['album'] ?? song['al']);
    final artists = song['artists'] ?? song['ar'];
    final artist = artists is List
        ? artists
              .whereType<Map>()
              .map((item) => '${item['name'] ?? ''}')
              .where((name) => name.isNotEmpty)
              .join(' / ')
        : '';
    final duration = _number(song['duration'] ?? song['dt']);
    return MusicCandidate(
      provider: 'netease',
      id: _numberString(song['id']),
      title: '${song['name'] ?? ''}',
      artist: artist,
      album: '${album['name'] ?? ''}',
      durationMs: duration,
      coverUrl: _coverUrl('${album['picUrl'] ?? ''}'),
      sourceUrl:
          'https://music.163.com/#/song?id=${_numberString(song['id'])}',
      year: _yearFrom(album['publishTime']),
    );
  }

  Future<List<MusicCandidate>> _searchLrclib(MusicSearchRequest request) async {
    final query = request.query.isEmpty && request.title.isNotEmpty
        ? 'track_name=${Uri.encodeQueryComponent(request.title)}'
              '&artist_name=${Uri.encodeQueryComponent(request.artist)}'
        : 'q=${Uri.encodeQueryComponent(request.query.isNotEmpty ? request.query : request.title)}';
    final response = await _client.get<dynamic>(
      'https://lrclib.net/api/search?$query',
      options: Options(headers: <String, String>{
        'Accept': 'application/json',
      }),
    );
    final data = response.data;
    if (data is! List) return const <MusicCandidate>[];
    return <MusicCandidate>[
      for (final item in data.take(40).whereType<Map>())
        MusicCandidate(
          provider: 'lrclib',
          id: _numberString(item['id']),
          title: '${item['trackName'] ?? ''}',
          artist: '${item['artistName'] ?? ''}',
          album: '${item['albumName'] ?? ''}',
          durationMs: (_number(item['duration']) * 1000).round(),
          sourceUrl: 'https://lrclib.net/api/get/${item['id']}',
          hasLyrics: '${item['syncedLyrics'] ?? ''}'.isNotEmpty ||
              '${item['plainLyrics'] ?? ''}'.isNotEmpty,
          hasWordTiming: item['hasWordSync'] == true,
        ),
    ];
  }

  // -------------------------------------------------------------------------
  // Extra providers
  // -------------------------------------------------------------------------

  Future<(List<MusicCandidate>, List<String>)> _searchExtra(
    MusicSearchRequest request,
    List<String> providers,
  ) async {
    final term = request.query.isNotEmpty
        ? request.query
        : '${request.title} ${request.artist}'.trim();
    if (term.isEmpty) return (const <MusicCandidate>[], const <String>[]);
    final warnings = <String>[];
    final lists = await Future.wait(<Future<List<MusicCandidate>>>[
      for (final provider in providers)
        () async {
          try {
            final out = await _searchExtraProvider(provider, request, term);
            return <MusicCandidate>[
              for (final candidate in out) candidate.withScore(matchScore(request, candidate)),
            ];
          } catch (error) {
            warnings.add('${musicProviderLabels[provider]}暂不可用：${musicErrorText(error)}');
            return const <MusicCandidate>[];
          }
        }(),
    ]);
    return (lists.expand((list) => list).toList(), warnings);
  }

  Future<List<MusicCandidate>> _searchExtraProvider(
    String provider,
    MusicSearchRequest request,
    String term,
  ) async {
    final query = Uri.encodeQueryComponent(term);
    switch (provider) {
      case 'qq':
        final data = _asMap(
          (
            await _client.get<dynamic>(
              'https://c.y.qq.com/soso/fcgi-bin/client_search_cp',
              queryParameters: <String, dynamic>{
                'format': 'json',
                'w': term,
                'p': 1,
                'n': 12,
              },
              options: Options(headers: <String, String>{
                'Referer': 'https://y.qq.com/',
              }),
            )
          ).data,
        );
        if (data['code'] != 0) throw StateError('QQ 音乐没有返回有效结果');
        final songs = _asMap(_asMap(data['data'])['song'])['list'];
        if (songs is! List) return const <MusicCandidate>[];
        return <MusicCandidate>[
          for (final item in songs.whereType<Map>())
            if (RegExp(r'^\d+$').hasMatch('${item['songid']}') &&
                RegExp(r'^[a-zA-Z0-9]{8,20}$').hasMatch('${item['songmid'] ?? ''}'))
              MusicCandidate(
                provider: 'qq',
                id: '${item['songid']}',
                title: '${item['songname'] ?? ''}',
                artist: (item['singer'] is List)
                    ? (item['singer'] as List)
                          .whereType<Map>()
                          .map((singer) => '${singer['name'] ?? ''}')
                          .join(' / ')
                    : '',
                album: '${item['albumname'] ?? ''}',
                durationMs: (_number(item['interval']) * 1000).round(),
                sourceUrl:
                    'https://y.qq.com/n/ryqq/songDetail/${item['songmid']}',
                coverUrl: RegExp(r'^[a-zA-Z0-9]{8,20}$')
                        .hasMatch('${item['albummid'] ?? ''}')
                    ? 'https://y.gtimg.cn/music/photo_new/T002R800x800M000'
                          '${item['albummid']}.jpg'
                    : null,
                hasLyrics: false,
                hasWordTiming: false,
              ),
        ];
      case 'kugou':
        final data = _asMap(
          (
            await _client.get<dynamic>(
              'http://msearchcdn.kugou.com/api/v3/search/song',
              queryParameters: <String, dynamic>{
                'keyword': term,
                'page': 1,
                'pagesize': 12,
                'showtype': 14,
                'version': 9108,
              },
            )
          ).data,
        );
        if (data['status'] != 1) throw StateError('酷狗音乐没有返回有效结果');
        final info = _asMap(data['data'])['info'];
        if (info is! List) return const <MusicCandidate>[];
        return <MusicCandidate>[
          for (final item in info.whereType<Map>())
            if (RegExp(r'^[a-fA-F0-9]{32}$').hasMatch('${item['hash'] ?? ''}'))
              MusicCandidate(
                provider: 'kugou',
                id: '${item['hash']}'.toUpperCase(),
                title: '${item['songname_original'] ?? item['songname'] ?? ''}',
                artist: '${item['singername'] ?? ''}',
                album: '${item['album_name'] ?? ''}',
                durationMs: (_number(item['duration']) * 1000).round(),
                sourceUrl: 'https://www.kugou.com/song/#hash=${item['hash']}',
                hasLyrics: true,
              ),
        ];
      case 'itunes':
        final data = _asMap(
          (
            await _client.get<dynamic>(
              'https://itunes.apple.com/search?term=$query&entity=song&limit=12',
            )
          ).data,
        );
        final results = data['results'];
        if (results is! List) return const <MusicCandidate>[];
        return <MusicCandidate>[
          for (final item in results.whereType<Map>())
            if (item['kind'] == 'song' && RegExp(r'^\d+$').hasMatch('${item['trackId']}'))
              MusicCandidate(
                provider: 'itunes',
                id: '${item['trackId']}',
                title: '${item['trackName'] ?? ''}',
                artist: '${item['artistName'] ?? ''}',
                album: '${item['collectionName'] ?? ''}',
                durationMs: _number(item['trackTimeMillis']),
                coverUrl: '${item['artworkUrl100'] ?? ''}'.isEmpty
                    ? null
                    : '${item['artworkUrl100']}'
,
                sourceUrl: '${item['trackViewUrl'] ?? ''}',
                year: '${item['releaseDate'] ?? ''}'.length >= 4
                    ? '${item['releaseDate']}'.substring(0, 4)
                    : null,
                hasLyrics: false,
                hasWordTiming: false,
              ),
        ];
      case 'musicbrainz':
        final mbQuery = request.title.isEmpty
            ? Uri.encodeQueryComponent(term)
            : 'recording:"${request.title.replaceAll(RegExp(r'["\\]'), ' ')}"'
                  '${request.artist.isEmpty ? '' : ' AND artist:"${request.artist.replaceAll(RegExp(r'["\\]'), ' ')}"'}';
        final data = _asMap(
          (
            await _client.get<dynamic>(
              'https://musicbrainz.org/ws/2/recording/?query=${Uri.encodeQueryComponent(mbQuery)}&fmt=json&limit=12',
            )
          ).data,
        );
        final recordings = data['recordings'];
        if (recordings is! List) return const <MusicCandidate>[];
        return <MusicCandidate>[
          for (final item in recordings.whereType<Map>())
            if (RegExp(r'^[a-f0-9-]{36}$', caseSensitive: false)
                .hasMatch('${item['id'] ?? ''}'))
              MusicCandidate(
                provider: 'musicbrainz',
                id: '${item['id']}',
                title: '${item['title'] ?? ''}',
                artist: (item['artist-credit'] is List)
                    ? (item['artist-credit'] as List)
                          .whereType<Map>()
                          .map(
                            (credit) =>
                                '${credit['name'] ?? _asMap(credit['artist'])['name'] ?? ''}${credit['joinphrase'] ?? ''}',
                          )
                          .join()
                    : '',
                album: '${(item['releases'] is List && (item['releases'] as List).isNotEmpty) ? _asMap((item['releases'] as List).first)['title'] ?? '' : ''}',
                durationMs: _number(item['length']),
                sourceUrl: 'https://musicbrainz.org/recording/${item['id']}',
                hasLyrics: false,
                hasWordTiming: false,
              ),
        ];
    }
    return const <MusicCandidate>[];
  }

  // -------------------------------------------------------------------------
  // Details
  // -------------------------------------------------------------------------

  Future<MusicDetails> details(
    MusicCandidate candidate, {
    bool includeLyrics = true,
  }) async {
    if (candidate.provider == 'netease' || candidate.provider == 'lrclib') {
      if (!RegExp(r'^[1-9]\d{0,17}$').hasMatch(candidate.id)) {
        throw StateError('歌曲编号无效');
      }
      return candidate.provider == 'lrclib'
          ? _lrclibDetails(candidate)
          : _neteaseDetails(candidate, includeLyrics: includeLyrics);
    }
    if (!isExtraMusicSource(candidate.provider)) {
      throw StateError('音乐来源无效');
    }
    return _extraDetails(candidate, includeLyrics: includeLyrics);
  }

  Future<MusicDetails> _lrclibDetails(MusicCandidate candidate) async {
    final data = _asMap(
      (await _client.get<dynamic>('https://lrclib.net/api/get/${candidate.id}')).data,
    );
    var lyrics = '${data['syncedLyrics'] ?? ''}';
    final warnings = <String>[];
    if (data['hasWordSync'] == true) {
      final enhanced = convertLyricsfileWords('${data['lyricsfile'] ?? ''}');
      if (enhanced.isNotEmpty) {
        lyrics = enhanced;
      } else {
        warnings.add('此 LRCLIB 记录包含逐字数据，但其格式未能安全转换；已保留逐行歌词。');
      }
    }
    if (lyrics.isEmpty && data['instrumental'] != true) {
      warnings.add('该候选只有未同步歌词或尚未提供歌词，可手动选择其他来源。');
    }
    return MusicDetails(
      candidate: candidate,
      lyrics: lyrics,
      originalLyrics: lyrics,
      plainLyrics: '${data['plainLyrics'] ?? ''}',
      wordLevel: lyrics.contains('<'),
      lyricsSource: 'LRCLIB',
      warnings: warnings,
    );
  }

  Future<MusicDetails> _neteaseDetails(
    MusicCandidate candidate, {
    required bool includeLyrics,
  }) async {
    final songData = _asMap(
      (
        await _client.get<dynamic>(
          'https://music.163.com/api/song/detail/',
          queryParameters: <String, dynamic>{
            'id': candidate.id,
            'ids': '[${candidate.id}]',
          },
          options: Options(headers: <String, String>{
            'Referer': 'https://music.163.com/',
          }),
        )
      ).data,
    );
    _ensureNetease(songData);
    final songs = songData['songs'];
    if (songs is! List || songs.isEmpty) throw StateError('该歌曲已不可用');
    final resolved = _neteaseCandidate(Map<String, dynamic>.from(songs.first as Map));
    if (!includeLyrics) {
      return MusicDetails(candidate: resolved, lyricsSource: '网易云音乐');
    }
    final warnings = <String>[];
    Map<String, dynamic> lyricData;
    try {
      final payload = jsonEncode(<String, Object?>{
        'id': int.parse(candidate.id),
        'lv': -1,
        'kv': -1,
        'tv': -1,
        'rv': -1,
        'yv': -1,
        'ytv': -1,
        'yrv': -1,
        'cp': false,
        'e_r': false,
      });
      final response = await _client.post<dynamic>(
        'https://interface.music.163.com/eapi/song/lyric/v1',
        data: 'params=${encryptNeteaseRequest('/api/song/lyric/v1', payload)}',
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: <String, String>{'Referer': 'https://music.163.com/'},
        ),
      );
      lyricData = _asMap(response.data);
      _ensureNetease(lyricData);
    } catch (_) {
      warnings.add('逐字歌词接口暂不可用，已尝试逐行歌词接口。');
      lyricData = _asMap(
        (
          await _client.get<dynamic>(
            'https://music.163.com/api/song/lyric',
            queryParameters: <String, dynamic>{
              'id': candidate.id,
              'lv': -1,
              'kv': -1,
              'tv': -1,
              'rv': -1,
            },
            options: Options(headers: <String, String>{
              'Referer': 'https://music.163.com/',
            }),
          )
        ).data,
      );
      _ensureNetease(lyricData);
    }
    final lrc = cleanLrc('${_asMap(lyricData['lrc'])['lyric'] ?? ''}');
    final enhanced = convertYrc('${_asMap(lyricData['yrc'])['lyric'] ?? ''}');
    final original = enhanced.isNotEmpty ? enhanced : lrc;
    final translation = cleanLrc('${_asMap(lyricData['tlyric'])['lyric'] ?? ''}');
    final romanization = cleanLrc('${_asMap(lyricData['romalrc'])['lyric'] ?? ''}');
    final lyrics = mergeTranslation(original, translation, lrc, warnings);
    if (lyrics.isEmpty && lyricData['nolyric'] != true) {
      warnings.add('该来源没有提供可同步歌词，可选择其他候选或上传歌词。');
    }
    return MusicDetails(
      candidate: resolved,
      lyrics: lyrics,
      originalLyrics: original,
      translationLyrics: translation,
      romanizationLyrics: romanization,
      plainLyrics: original.replaceAll(RegExp(r'\[[^\]]*\]|<[^>]*>'), ''),
      wordLevel: enhanced.isNotEmpty,
      lyricsSource: '网易云音乐',
      warnings: warnings,
    );
  }

  Future<MusicDetails> _extraDetails(
    MusicCandidate candidate, {
    required bool includeLyrics,
  }) async {
    final warnings = <String>[];
    var original = '', translation = '', romanization = '';
    var wordLevel = false;
    if (candidate.provider == 'kugou' && includeLyrics) {
      final search = _asMap(
        (
          await _client.get<dynamic>(
            'https://lyrics.kugou.com/search',
            queryParameters: <String, dynamic>{
              'ver': 1,
              'client': 'pc',
              'man': 'yes',
              'keyword': candidate.title,
              'duration': candidate.durationMs,
              'hash': candidate.id,
            },
          )
        ).data,
      );
      final candidates = (search['candidates'] is List)
          ? (search['candidates'] as List).whereType<Map>().toList()
          : const <Map>[];
      Map? selected;
      for (final item in candidates) {
        if (!RegExp(r'^\d+$').hasMatch('${item['id']}')) continue;
        if (!RegExp(r'^[a-zA-Z0-9_-]{1,256}$').hasMatch('${item['accesskey'] ?? ''}')) {
          continue;
        }
        final duration = _number(item['duration']);
        if ((duration - candidate.durationMs).abs() > 3500) continue;
        if (musicSimilarity('${item['song'] ?? ''}', candidate.title) < .93) continue;
        if (candidate.artist.isNotEmpty &&
            musicSimilarity('${item['singer'] ?? ''}', candidate.artist) < .8) {
          continue;
        }
        selected = item;
        break;
      }
      if (selected != null) {
        final download = _asMap(
          (
            await _client.get<dynamic>(
              'https://lyrics.kugou.com/download',
              queryParameters: <String, dynamic>{
                'ver': 1,
                'client': 'pc',
                'id': selected['id'],
                'accesskey': selected['accesskey'],
                'fmt': 'krc',
                'charset': 'utf8',
              },
            )
          ).data,
        );
        try {
          final parsed = convertKrc(decodeKrc('${download['content'] ?? ''}'));
          original = parsed.original;
          translation = parsed.translation;
          romanization = parsed.romanization;
          wordLevel = parsed.wordLevel;
        } catch (error) {
          warnings.add(musicErrorText(error));
        }
      }
      if (original.isEmpty) {
        warnings.add('此酷狗候选没有可用逐字歌词，可改选其他来源或导入本地 LRC。');
      }
    } else {
      warnings.add('此来源提供歌曲资料与封面；歌词请在歌词来源中另选，已有歌词保留。');
    }
    final rows = <String, List<String>>{};
    for (final text in <String>[original, translation]) {
      for (final row in text.split('\n')) {
        final match = RegExp(r'^\[[^\]]+\]').firstMatch(row);
        if (match == null) continue;
        (rows[match.group(0)!] ??= <String>[]).add(row);
      }
    }
    return MusicDetails(
      candidate: candidate,
      lyrics: rows.values.expand((value) => value).join('\n'),
      originalLyrics: original,
      translationLyrics: translation,
      romanizationLyrics: romanization,
      wordLevel: wordLevel,
      lyricsSource: musicProviderLabels[candidate.provider] ?? candidate.provider,
      warnings: warnings,
    );
  }

  /// Downloads one cover (netease CDN / iTunes artwork / QQ album).
  Future<Uint8List?> fetchCover(String url) async {
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || !uri.host.contains('.')) return null;
    if (!_allowedCoverHost(uri.host)) return null;
    final response = await _client.get<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = response.data;
    if (bytes == null || bytes.isEmpty || bytes.length > 12 * 1024 * 1024) {
      return null;
    }
    return Uint8List.fromList(bytes);
  }

  static bool _allowedCoverHost(String host) {
    return host.endsWith('music.126.net') ||
        host.endsWith('mzstatic.com') ||
        host.endsWith('gtimg.cn') ||
        host.endsWith('kugou.com') ||
        host.endsWith('qq.com');
  }

  void _ensureNetease(Map<String, dynamic> data) {
    if (_number(data['code']) != 200) {
      throw StateError('网易云音乐返回错误代码 ${data['code']}');
    }
  }
}

// ---------------------------------------------------------------------------
// Lyrics helpers (ported from the source project)
// ---------------------------------------------------------------------------

String _stamp(int milliseconds) {
  final minutes = milliseconds ~/ 60000;
  final seconds = (milliseconds ~/ 1000) % 60;
  final millis = milliseconds % 1000;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}.'
      '${millis.toString().padLeft(3, '0')}';
}

List<({int time, String body})> _lrcLines(String text) {
  final result = <({int time, String body})>[];
  for (final raw in text.replaceAll('\r', '').split('\n')) {
    final match = RegExp(r'^\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\](.*)$')
        .firstMatch(raw.trim());
    if (match == null) continue;
    final fraction = match.group(3);
    final millis = fraction == null
        ? 0
        : int.parse('${fraction}000'.substring(0, 3));
    result.add((
      time: int.parse(match.group(1)!) * 60000 +
          int.parse(match.group(2)!) * 1000 +
          millis,
      body: match.group(4)!,
    ));
  }
  return result;
}

/// Normalises line timestamps and keeps the original ordering.
String cleanLrc(String text) {
  final lines = _lrcLines(text);
  return lines.map((line) => '[${_stamp(line.time)}]${line.body}').join('\n');
}

/// Converts netease YRC (`[start,duration](time,duration,0)text`) to enhanced LRC.
String convertYrc(String yrc) {
  final output = <String>[];
  for (final raw in yrc.replaceAll('\r', '').split('\n')) {
    final line = RegExp(r'^\[(\d+),(\d+)\](.*)$').firstMatch(raw);
    if (line == null) continue;
    final start = int.parse(line.group(1)!);
    final body = line.group(3)!;
    final words = RegExp(r'\((\d+),(\d+),\d+\)').allMatches(body).toList();
    if (words.isEmpty) continue;
    final buffer = StringBuffer('[${_stamp(start)}]');
    var last = -1, end = start;
    var valid = true;
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      final time = int.parse(word.group(1)!);
      final duration = int.parse(word.group(2)!);
      if (time < last || time < 0 || duration < 0 || time > 86400000) {
        valid = false;
        break;
      }
      final text = body.substring(
        word.end,
        i + 1 < words.length ? words[i + 1].start : body.length,
      );
      buffer.write('<${_stamp(time)}>$text');
      last = time;
      end = time + duration;
    }
    if (valid) {
      buffer.write('<${_stamp(end)}>');
      output.add(buffer.toString());
    }
  }
  return output.join('\n');
}

/// Merges a translated LRC into the original by nearest timestamp.
String mergeTranslation(
  String original,
  String translated,
  String timingReference, [
  List<String>? warnings,
]) {
  final lines = _lrcLines(original);
  final translations = _lrcLines(translated)
      .where((line) => line.body.isNotEmpty)
      .toList();
  if (translations.isEmpty) return original;
  final reference = _lrcLines(timingReference);
  final used = <int>{};
  final output = <String>[];
  for (final line in lines) {
    output.add('[${_stamp(line.time)}]${line.body}');
    if (line.body.isEmpty) continue;
    final plain = line.body.replaceAll(RegExp(r'<[^>]*>'), '');
    var target = line.time;
    var bestDistance = 1 << 40;
    for (final entry in reference) {
      if (_normalize(entry.body) != _normalize(plain)) continue;
      final distance = (entry.time - line.time).abs();
      if (distance < bestDistance) {
        bestDistance = distance;
        target = entry.time;
      }
    }
    var foundIndex = -1, foundDistance = 1 << 40;
    for (var index = 0; index < translations.length; index++) {
      if (used.contains(index)) continue;
      final distance = (translations[index].time - target).abs();
      if (distance <= 550 && distance < foundDistance) {
        foundDistance = distance;
        foundIndex = index;
      }
    }
    if (foundIndex >= 0 &&
        _normalize(translations[foundIndex].body) != _normalize(plain)) {
      output.add('[${_stamp(line.time)}]${translations[foundIndex].body}');
      used.add(foundIndex);
    }
  }
  if (used.length != translations.length) {
    warnings?.add('部分译文时间未能与原文对应；保留了独立译文，可查看或手动调整。');
  }
  return output.join('\n');
}

/// Decodes a KRC payload (base64 + XOR + zlib).
String decodeKrc(String encoded) {
  if (encoded.length > 2 * 1024 * 1024) throw StateError('歌词数据过大');
  final raw = base64.decode(encoded);
  if (raw.length < 5 || String.fromCharCodes(raw.take(4)) != 'krc1') {
    throw StateError('此来源没有返回 KRC 逐字歌词');
  }
  const key = <int>[
    64, 71, 97, 119, 94, 50, 116, 71, 81, 54, 49, 45, 206, 210, 110, 105,
  ];
  final bytes = Uint8List.fromList(raw.sublist(4));
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] ^= key[i % key.length];
  }
  final text = utf8.decode(ZLibDecoder().decodeBytes(bytes), allowMalformed: true);
  if (text.length > 1024 * 1024) throw StateError('解压歌词过大');
  return text;
}

/// Converts KRC into enhanced LRC plus optional translation/romanization rows.
({String original, String translation, String romanization, bool wordLevel})
convertKrc(String text) {
  final original = <String>[], started = <int>[], spoken = <String>[];
  for (final raw in text.replaceAll('\r', '').split('\n')) {
    final line = RegExp(r'^\[(\d+),(\d+)\](.*)$').firstMatch(raw);
    if (line == null) continue;
    final start = int.parse(line.group(1)!);
    final duration = int.parse(line.group(2)!);
    final body = line.group(3)!;
    final matches = RegExp(r'<(\d+),(\d+),\d+>').allMatches(body).toList();
    if (start > 86400000 || duration > 86400000) throw StateError('逐字歌词时间无效');
    if (matches.isEmpty) continue;
    final buffer = StringBuffer('[${_stamp(start)}]');
    final plain = StringBuffer();
    var last = start;
    for (var i = 0; i < matches.length; i++) {
      final marker = matches[i];
      final time = start + int.parse(marker.group(1)!);
      final end = time + int.parse(marker.group(2)!);
      final word = body.substring(
        marker.end,
        i + 1 < matches.length ? matches[i + 1].start : body.length,
      );
      if (time < last || end < time || end > 86400000) {
        throw StateError('逐字时间顺序无效');
      }
      buffer.write('<${_stamp(time)}>$word');
      plain.write(word);
      last = end;
    }
    original.add('$buffer<${_stamp(math.max(start + duration, last))}>');
    started.add(start);
    spoken.add(plain.toString());
  }
  final translated = <String>[], roman = <String>[];
  final language = RegExp(r'^\[language:([^\]]+)\]', multiLine: true).firstMatch(text);
  if (language != null) {
    try {
      final data = jsonDecode(
        utf8.decode(base64.decode(language.group(1)!)),
      );
      final content = data is Map ? data['content'] : null;
      for (final track in (content is List ? content : const <Object?>[])
          .whereType<Map>()) {
        final rows = track['lyricContent'];
        if (rows is! List || rows.length != started.length) continue;
        final target = track['type'] == 1
            ? translated
            : track['type'] == 0
            ? roman
            : null;
        if (target == null) continue;
        for (var i = 0; i < started.length; i++) {
          final parts = rows[i];
          if (parts is! List) continue;
          target.add(
            '[${_stamp(started[i])}]${parts.join(track['type'] == 0 ? ' ' : '')}',
          );
        }
      }
    } catch (_) {
      // Malformed translations never invent an alignment.
    }
  }
  return (
    original: original.join('\n'),
    translation: translated.join('\n'),
    romanization: roman.join('\n'),
    wordLevel: original.isNotEmpty,
  );
}

/// Parses the canonical block YAML used by LRCLIB's `lyricsfile` field.
String convertLyricsfileWords(String yaml) {
  if (yaml.isEmpty || yaml.length > 1000000 || yaml.contains('\t')) return '';
  final output = <String>[];
  String? lineText;
  int? lineStart;
  final words = <({String text, int start, int end})>[];
  var wordText = '';
  int? wordStart, wordEnd;
  var inLines = false;

  void finishWord() {
    if (wordText.isEmpty) return;
    final start = wordStart, end = wordEnd;
    if (start == null || end == null || end < start) {
      wordText = '';
      wordStart = wordEnd = null;
      return;
    }
    words.add((text: wordText, start: start, end: end));
    wordText = '';
    wordStart = wordEnd = null;
  }

  void finishLine() {
    finishWord();
    if (lineText != null && lineStart != null) {
      if (words.isEmpty) {
        output.add('[${_stamp(lineStart!)}]$lineText');
      } else if (words.map((word) => word.text).join() == lineText) {
        final buffer = StringBuffer('[${_stamp(lineStart!)}]');
        for (final word in words) {
          buffer.write('<${_stamp(word.start)}>${word.text}');
        }
        buffer.write('<${_stamp(words.last.end)}>');
        output.add(buffer.toString());
      }
    }
    lineText = null;
    lineStart = null;
    words.clear();
  }

  for (final raw in yaml.replaceAll('\r', '').split('\n')) {
    final row = raw.trim();
    if (row == 'lines:') {
      inLines = true;
      continue;
    }
    if (!inLines || row.isEmpty || row.startsWith('#')) continue;
    final textMatch = RegExp(r'^text:\s*"?(.*?)"?$').firstMatch(row);
    if (textMatch != null) {
      lineText = textMatch.group(1);
      continue;
    }
    final startMatch = RegExp(r'^start:\s*(\d+(?:\.\d+)?)').firstMatch(row);
    if (startMatch != null && row.startsWith('start:')) {
      final value = (double.parse(startMatch.group(1)!) * 1000).round();
      if (wordText.isEmpty && words.isEmpty) {
        lineStart = value;
      } else {
        wordStart = value;
      }
      continue;
    }
    final endMatch = RegExp(r'^end:\s*(\d+(?:\.\d+)?)').firstMatch(row);
    if (endMatch != null) {
      wordEnd = (double.parse(endMatch.group(1)!) * 1000).round();
      continue;
    }
    final wordMatch = RegExp(r'^-?\s*word:\s*"?(.*?)"?$').firstMatch(row);
    if (wordMatch != null) {
      finishWord();
      wordText = wordMatch.group(1) ?? '';
      continue;
    }
    if (row.startsWith('- ')) finishWord();
  }
  finishLine();
  return output.join('\n');
}

/// netease eapi request payload encryption (AES-128-ECB + MD5 digest).
String encryptNeteaseRequest(String path, String json) {
  final digest = md5
      .convert(utf8.encode('nobody${path}use${json}md5forencrypt'))
      .toString();
  final data = utf8.encode('$path-36cd479b6b5-$json-36cd479b6b5-$digest');
  final padding = 16 - data.length % 16;
  final padded = <int>[...data, ...List<int>.filled(padding, padding)];
  final engine = pc.AESEngine()
    ..init(true, pc.KeyParameter(utf8.encode('e82ckenh8dichen8')));
  final out = Uint8List(padded.length);
  for (var offset = 0; offset < padded.length; offset += 16) {
    engine.processBlock(Uint8List.fromList(padded), offset, out, offset);
  }
  return out.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
}
Map<String, dynamic> _asMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

int _number(Object? value) {
  if (value is num) return value.round();
  return int.tryParse('${value ?? ''}') ?? 0;
}

String _numberString(Object? value) {
  if (value is num) return value.toInt().toString();
  return '${value ?? ''}'.trim();
}

String? _coverUrl(String raw) {
  if (raw.isEmpty) return null;
  var url = raw;
  if (url.startsWith('http://')) url = 'https://${url.substring(7)}';
  if (!url.startsWith('https://')) return null;
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final parts = uri.query
      .split('&')
      .where((part) => part.isNotEmpty && !part.startsWith('param='))
      .toList()
    ..add('param=1000y1000');
  return uri.replace(query: parts.join('&')).toString();
}

String? _yearFrom(Object? value) {
  final millis = _number(value);
  if (millis <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(millis).year.toString();
}