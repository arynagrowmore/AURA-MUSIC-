import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song.dart';

class StorageService {
  static const _keyDarkMode = 'aura_dark_mode_v1';

  String _k(String base, String accountId) => '${base}_${accountId.isEmpty ? 'guest' : accountId}';

  Future<List<Song>> getFavorites({String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_k('aura_favorites_v2', accountId));
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Song.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> saveFavorites(List<Song> songs, {String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_k('aura_favorites_v2', accountId), jsonEncode(songs.map((s) => s.toJson()).toList()));
  }

  Future<List<Playlist>> getPlaylists({String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_k('aura_playlists_v2', accountId));
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Playlist.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> savePlaylists(List<Playlist> playlists, {String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_k('aura_playlists_v2', accountId), jsonEncode(playlists.map((p) => p.toJson()).toList()));
  }

  Future<List<Song>> getRecentSongs({String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_k('aura_recent_v2', accountId));
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Song.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> saveRecentSongs(List<Song> songs, {String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _k('aura_recent_v2', accountId),
      jsonEncode(songs.take(15).map((s) => s.toJson()).toList()),
    );
  }

  Future<List<DownloadedTrack>> getDownloads() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('aura_downloads_v1');
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => DownloadedTrack.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> saveDownloads(List<DownloadedTrack> tracks) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('aura_downloads_v1', jsonEncode(tracks.map((t) => t.toJson()).toList()));
  }

  Future<String> getUsername({String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_k('aura_username_v2', accountId)) ?? 'Aryan Patel';
  }

  Future<void> saveUsername(String name, {String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _k('aura_username_v2', accountId),
      name.trim().isEmpty ? 'Aryan Patel' : name.trim(),
    );
  }

  Future<void> saveLastPlayed(Song song, int positionMs, {String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _k('aura_last_played_v2', accountId),
      jsonEncode({
        'song': song.toJson(),
        'positionMs': positionMs < 0 ? 0 : positionMs,
      }),
    );
  }

  Future<(Song, int)?> getLastPlayed({String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_k('aura_last_played_v2', accountId));
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final song = Song.fromJson(Map<String, dynamic>.from(map['song']));
      final pos = (map['positionMs'] as num?)?.toInt() ?? 0;
      if (song.trackId.isEmpty) return null;
      return (song, pos);
    } catch (_) {
      return null;
    }
  }

  Future<bool> getIsDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyDarkMode) ?? true;
  }

  Future<void> saveIsDarkMode(bool isDark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDarkMode, isDark);
  }

  Future<List<(Song, int)>> recordSongPlay(Song song, {String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'aura_play_counts_v1_$accountId';
    final raw = prefs.getString(key);
    final map = <String, Map<String, dynamic>>{};
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        for (final e in decoded.entries) {
          if (e.value is Map) {
            map[e.key] = Map<String, dynamic>.from(e.value as Map);
          }
        }
      } catch (_) {}
    }
    final existing = map[song.trackId];
    final nextCount = ((existing?['count'] as int?) ?? 0) + 1;
    map[song.trackId] = {'song': song.toJson(), 'count': nextCount};

    final entries = map.entries.toList()
      ..sort((a, b) => ((b.value['count'] as int?) ?? 0).compareTo((a.value['count'] as int?) ?? 0));
    final trimmed = Map.fromEntries(entries.take(40));
    await prefs.setString(key, jsonEncode(trimmed));

    return trimmed.values
        .map((v) => (Song.fromJson(Map<String, dynamic>.from(v['song'] as Map)), (v['count'] as int?) ?? 1))
        .toList();
  }

  Future<List<(Song, int)>> getMostPlayed({String accountId = 'guest'}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('aura_play_counts_v1_$accountId');
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final list = decoded.values
          .whereType<Map>()
          .map((v) => (Song.fromJson(Map<String, dynamic>.from(v['song'] as Map)), (v['count'] as int?) ?? 1))
          .toList()
        ..sort((a, b) => b.$2.compareTo(a.$2));
      return list;
    } catch (_) {
      return [];
    }
  }
}
