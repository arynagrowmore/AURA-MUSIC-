import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song.dart';

class StorageService {
  static const _keyFavorites = 'aura_favorites_v1';
  static const _keyPlaylists = 'aura_playlists_v1';
  static const _keyRecent = 'aura_recent_v1';
  static const _keyDownloads = 'aura_downloads_v1';
  static const _keyUsername = 'aura_username_v1';
  static const _keyDarkMode = 'aura_dark_mode_v1';

  Future<List<Song>> getFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyFavorites);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Song.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> saveFavorites(List<Song> songs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyFavorites, jsonEncode(songs.map((s) => s.toJson()).toList()));
  }

  Future<List<Playlist>> getPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyPlaylists);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Playlist.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> savePlaylists(List<Playlist> playlists) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPlaylists, jsonEncode(playlists.map((p) => p.toJson()).toList()));
  }

  Future<List<Song>> getRecentSongs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyRecent);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => Song.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> saveRecentSongs(List<Song> songs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyRecent, jsonEncode(songs.take(15).map((s) => s.toJson()).toList()));
  }

  Future<List<DownloadedTrack>> getDownloads() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyDownloads);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => DownloadedTrack.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> saveDownloads(List<DownloadedTrack> tracks) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDownloads, jsonEncode(tracks.map((t) => t.toJson()).toList()));
  }

  Future<String> getUsername() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyUsername) ?? 'Aryan Patel';
  }

  Future<void> saveUsername(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUsername, name.trim().isEmpty ? 'Aryan Patel' : name.trim());
  }

  Future<bool> getIsDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyDarkMode) ?? true;
  }

  Future<void> saveIsDarkMode(bool isDark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDarkMode, isDark);
  }
}
