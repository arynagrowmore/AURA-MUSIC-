import 'dart:convert';
import 'package:dart_des/dart_des.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/song.dart';

class SyncedLyricLine {
  final Duration timestamp;
  final String text;

  const SyncedLyricLine({required this.timestamp, required this.text});
}

class LyricsData {
  final List<SyncedLyricLine> syncedLines;
  final String plainText;

  const LyricsData({required this.syncedLines, required this.plainText});

  bool get hasSynced => syncedLines.isNotEmpty;
}

class MusicApi {
  static const _baseUrl = 'https://www.jiosaavn.com/api.php';

  static Future<http.Response> _safeGet(Uri uri) async {
    if (!kIsWeb) {
      return http.get(uri, headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
      }).timeout(const Duration(seconds: 15));
    }
    try {
      final sameOrigin = Uri.base.resolve('/api/saavn').replace(queryParameters: uri.queryParameters);
      final localRes = await http.get(sameOrigin).timeout(const Duration(seconds: 10));
      if (localRes.statusCode == 200 && localRes.body.trimLeft().startsWith('{')) {
        return localRes;
      }
    } catch (_) {}
    try {
      final corsProxy = Uri.parse('https://corsproxy.io/?${Uri.encodeComponent(uri.toString())}');
      final res = await http.get(corsProxy).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) return res;
    } catch (_) {}
    final proxied = Uri.parse('https://api.allorigins.win/raw?url=${Uri.encodeComponent(uri.toString())}');
    return http.get(proxied).timeout(const Duration(seconds: 15));
  }

  static String ensure320KbpsUrl(String url) {
    if (url.isEmpty) return '';
    var hq = url.trim().replaceFirst('http://', 'https://');
    hq = hq
        .replaceAllMapped(RegExp(r'_\d+(_p)?\.(mp4|m4a|mp3)'), (m) => '_320.${m.group(2)}')
        .replaceAll(RegExp(r'_\d+(_p)?$'), '_320');
    if (!hq.contains('_320')) {
      hq = hq
          .replaceAll('.mp4', '_320.mp4')
          .replaceAll('.m4a', '_320.m4a')
          .replaceAll('.mp3', '_320.mp3');
    }
    return hq;
  }

  static String decryptMediaUrl(String? encryptedUrl) {
    if (encryptedUrl == null || encryptedUrl.isEmpty) return '';
    try {
      final des = DES(
        key: utf8.encode('38346591'),
        mode: DESMode.ECB,
        paddingType: DESPaddingType.PKCS5,
      );
      final decoded = base64Decode(encryptedUrl.trim());
      final decrypted = utf8.decode(des.decrypt(decoded));
      return ensure320KbpsUrl(decrypted);
    } catch (_) {
      return '';
    }
  }

  static String _cleanText(String? raw) {
    if (raw == null) return '';
    return raw
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }

  static Future<List<Song>> searchSongs(String query, {int page = 1, int limit = 50}) async {
    final uri = Uri.parse(_baseUrl).replace(queryParameters: {
      'q': query,
      '__call': 'search.getResults',
      '_format': 'json',
      'n': '$limit',
      'p': '$page',
      'cc': 'in',
    });

    final response = await _safeGet(uri);

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final results = data['results'] as List<dynamic>? ?? [];
    return _parseSongList(results);
  }

  static List<Song> _parseSongList(List<dynamic> list) {
    final songs = <Song>[];
    for (final item in list) {
      if (item is! Map<String, dynamic>) continue;
      final id = item['id']?.toString() ?? '';
      final moreInfo = item['more_info'] is Map<String, dynamic>
          ? item['more_info'] as Map<String, dynamic>
          : null;
      var stream = decryptMediaUrl(
        (item['encrypted_media_url'] ?? moreInfo?['encrypted_media_url'])?.toString(),
      );
      if (stream.isEmpty) {
        final preview = item['media_preview_url']?.toString() ?? '';
        if (preview.isNotEmpty) {
          stream = ensure320KbpsUrl(
            preview.replaceFirst('preview.saavncdn.com', 'aac.saavncdn.com'),
          );
        }
      }
      if (id.isEmpty || stream.isEmpty) continue;
      final rawImage = (item['image']?.toString() ?? '')
          .replaceFirst('http://', 'https://')
          .replaceAll('150x150', '500x500')
          .replaceAll('50x50', '500x500');
      final title = _cleanText((item['song'] ?? item['title'])?.toString()).ifEmpty('Unknown Track');
      final artist = _cleanText(
        (item['singers'] ?? item['primary_artists'] ?? moreInfo?['singers'])?.toString(),
      ).ifEmpty('Unknown Artist');
      songs.add(
        Song(
          trackId: id,
          trackName: title,
          artistName: artist,
          artworkUrl: rawImage,
          streamUrl: stream,
        ),
      );
    }
    return songs;
  }

  static Future<List<SearchCollection>> searchAlbums(String query, {int limit = 15}) async {
    try {
      final uri = Uri.parse(_baseUrl).replace(queryParameters: {
        'q': query,
        '__call': 'search.getAlbumResults',
        '_format': 'json',
        'n': '$limit',
        'p': '1',
        'cc': 'in',
      });
      final res = await _safeGet(uri);
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final results = data['results'] as List<dynamic>? ?? [];
      return results.whereType<Map<String, dynamic>>().map((item) {
        final id = (item['albumid'] ?? item['id'])?.toString() ?? '';
        final title = _cleanText(item['title']?.toString()).ifEmpty('Movie / Album');
        final subtitle = _cleanText(item['music']?.toString()).ifEmpty(item['year']?.toString() ?? 'Album');
        final img = (item['image']?.toString() ?? '')
            .replaceFirst('http://', 'https://')
            .replaceAll('150x150', '500x500');
        return SearchCollection(id: id, title: title, subtitle: subtitle, imageUrl: img, isPlaylist: false);
      }).where((c) => c.id.isNotEmpty).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<SearchCollection>> searchPublicPlaylists(String query, {int limit = 15}) async {
    try {
      final uri = Uri.parse(_baseUrl).replace(queryParameters: {
        'q': query,
        '__call': 'search.getPlaylistResults',
        '_format': 'json',
        'n': '$limit',
        'p': '1',
        'cc': 'in',
      });
      final res = await _safeGet(uri);
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final results = data['results'] as List<dynamic>? ?? [];
      return results.whereType<Map<String, dynamic>>().map((item) {
        final id = item['listid']?.toString() ?? '';
        final title = _cleanText(item['listname']?.toString()).ifEmpty('Playlist');
        final creator = _cleanText(item['firstname']?.toString());
        final count = item['count']?.toString() ?? '';
        final subtitle = creator.isNotEmpty
            ? 'By $creator${count.isNotEmpty ? ' • $count songs' : ''}'
            : (count.isNotEmpty ? '$count songs' : 'Playlist');
        final img = (item['image']?.toString() ?? '')
            .replaceFirst('http://', 'https://')
            .replaceAll('150x150', '500x500');
        return SearchCollection(id: id, title: title, subtitle: subtitle, imageUrl: img, isPlaylist: true);
      }).where((c) => c.id.isNotEmpty).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<Song>> getCollectionSongs(SearchCollection col) async {
    try {
      final uri = Uri.parse(_baseUrl).replace(
        queryParameters: col.isPlaylist
            ? {
                'listid': col.id,
                '__call': 'playlist.getDetails',
                '_format': 'json',
                'n': '100',
                'p': '1',
                'cc': 'in',
              }
            : {
                'albumid': col.id,
                '__call': 'content.getAlbumDetails',
                '_format': 'json',
                'cc': 'in',
              },
      );
      final res = await _safeGet(uri);
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final songs = data['songs'] as List<dynamic>? ?? [];
      return _parseSongList(songs);
    } catch (_) {
      return [];
    }
  }

  static List<SyncedLyricLine> _parseLrc(String lrc) {
    final lines = <SyncedLyricLine>[];
    final reg = RegExp(r'\[(\d+):(\d+)(?:\.(\d+))?\](.*)');
    for (final raw in lrc.split('\n')) {
      final m = reg.firstMatch(raw.trim());
      if (m == null) continue;
      final min = int.tryParse(m.group(1) ?? '0') ?? 0;
      final sec = int.tryParse(m.group(2) ?? '0') ?? 0;
      final fracStr = m.group(3) ?? '0';
      final ms = fracStr.length == 2
          ? (int.tryParse(fracStr) ?? 0) * 10
          : (int.tryParse(fracStr.padRight(3, '0').substring(0, 3)) ?? 0);
      final text = (m.group(4) ?? '').trim();
      if (text.isEmpty) continue;
      lines.add(SyncedLyricLine(
        timestamp: Duration(minutes: min, seconds: sec, milliseconds: ms),
        text: text,
      ));
    }
    lines.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return lines;
  }

  static Future<LyricsData> getLyricsData(
    String songId, {
    String trackName = '',
    String artistName = '',
  }) async {
    String? fallbackPlain;

    if (trackName.isNotEmpty) {
      final cleanTitle = trackName
          .replaceAll(RegExp(r'\s*[\(\[].*?[\)\]]'), '')
          .replaceAll(RegExp(r'\s+-\s+.*$'), '')
          .replaceAll(RegExp(r'''["'“”]'''), '')
          .trim();
      final words = cleanTitle.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      final shortTitle = words.length > 3 ? words.take(3).join(' ') : '';
      final firstArtist = artistName.split(',').first.trim();
      final queries = <String>[
        if (firstArtist.isNotEmpty && firstArtist != 'Unknown Artist') '$cleanTitle $firstArtist',
        cleanTitle,
        if (shortTitle.isNotEmpty) shortTitle,
      ];
      for (final q in queries) {
        try {
          final lrcUri = Uri.parse('https://lrclib.net/api/search').replace(queryParameters: {'q': q});
          final res = await http.get(lrcUri).timeout(const Duration(seconds: 10));
          if (res.statusCode == 200) {
            final list = jsonDecode(res.body) as List<dynamic>;
            for (final item in list) {
              if (item is! Map<String, dynamic>) continue;
              final synced = item['syncedLyrics']?.toString().trim() ?? '';
              if (synced.isNotEmpty) {
                final parsed = _parseLrc(synced);
                if (parsed.isNotEmpty) {
                  return LyricsData(
                    syncedLines: parsed,
                    plainText: parsed.map((e) => e.text).join('\n'),
                  );
                }
              }
              final plain = item['plainLyrics']?.toString().trim() ?? '';
              if (plain.isNotEmpty) fallbackPlain ??= plain;
            }
          }
        } catch (_) {}
      }
    }

    try {
      final uri = Uri.parse(_baseUrl).replace(queryParameters: {
        'lyrics_id': songId,
        '__call': 'lyrics.getLyrics',
        '_format': 'json',
        'cc': 'in',
      });
      final response = await _safeGet(uri);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final raw = (data['lyrics'] ?? data['snippet'])?.toString() ?? '';
        final cleaned = raw
            .replaceAll('<br>', '\n')
            .replaceAll('<br/>', '\n')
            .replaceAll('<br />', '\n')
            .replaceAll(RegExp(r'<[^>]*>'), '')
            .trim();
        if (cleaned.isNotEmpty) {
          return LyricsData(syncedLines: const [], plainText: cleaned);
        }
      }
    } catch (_) {}

    return LyricsData(
      syncedLines: const [],
      plainText: fallbackPlain ?? 'Lyrics not available for this track.',
    );
  }

  static Future<String> getLyrics(
    String songId, {
    String trackName = '',
    String artistName = '',
  }) async {
    final data = await getLyricsData(songId, trackName: trackName, artistName: artistName);
    return data.plainText;
  }
}

extension _StrFallback on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
