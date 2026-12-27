import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song.dart';

class CloudLibrary {
  final String username;
  final List<Playlist> playlists;
  final List<Song> favorites;

  const CloudLibrary({
    required this.username,
    required this.playlists,
    required this.favorites,
  });
}

class AdminUserRecord {
  final String id;
  final String email;
  final String username;
  final String createdAt;
  final String lastSignInAt;
  final int playlistCount;
  final int favoriteCount;
  final bool isBanned;

  const AdminUserRecord({
    required this.id,
    required this.email,
    required this.username,
    required this.createdAt,
    required this.lastSignInAt,
    required this.playlistCount,
    required this.favoriteCount,
    required this.isBanned,
  });

  factory AdminUserRecord.fromJson(Map<String, dynamic> json) {
    return AdminUserRecord(
      id: json['id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      username: json['username']?.toString() ?? 'User',
      createdAt: json['created_at']?.toString() ?? '',
      lastSignInAt: json['last_sign_in_at']?.toString() ?? '',
      playlistCount: (json['playlist_count'] as num?)?.toInt() ?? 0,
      favoriteCount: (json['favorite_count'] as num?)?.toInt() ?? 0,
      isBanned: json['is_banned'] == true,
    );
  }
}

class SupabaseService extends ChangeNotifier {
  static const String supabaseUrl = 'https://npsmztxryzfaejrzbdnk.supabase.co';
  static const String supabaseAnonKey = 'sb_publishable_UHMxIreBypfm5--COcxdzg_yg-EWBT5';

  static const _keyAccessToken = 'sb_access_token_v1';
  static const _keyRefreshToken = 'sb_refresh_token_v1';
  static const _keyUserId = 'sb_user_id_v1';
  static const _keyUserEmail = 'sb_user_email_v1';

  String? accessToken;
  String? refreshToken;
  String? userId;
  String? userEmail;
  bool isSyncing = false;
  String? lastSyncError;
  String? lastSyncStatus;

  static const String adminEmail = 'cyberpatel6001@gmail.com';

  bool get isLoggedIn => accessToken != null && userId != null;
  bool get isAdmin => isLoggedIn && (userEmail ?? '').trim().toLowerCase() == adminEmail;

  Map<String, String> get _baseHeaders => {
        'apikey': supabaseAnonKey,
        'Content-Type': 'application/json',
      };

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    accessToken = prefs.getString(_keyAccessToken);
    refreshToken = prefs.getString(_keyRefreshToken);
    userId = prefs.getString(_keyUserId);
    userEmail = prefs.getString(_keyUserEmail);
    await prefs.remove('sb_is_guest_v1');

    if (refreshToken != null && accessToken != null) {
      // Refresh in background so app startup / first frame is instant
      _refreshSession().then((ok) {
        if (!ok) signOut();
      });
    }
    notifyListeners();
  }

  Future<void> _saveSession({
    required String token,
    required String refresh,
    required String uid,
    required String email,
  }) async {
    accessToken = token;
    refreshToken = refresh;
    userId = uid;
    userEmail = email;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAccessToken, token);
    await prefs.setString(_keyRefreshToken, refresh);
    await prefs.setString(_keyUserId, uid);
    await prefs.setString(_keyUserEmail, email);
    notifyListeners();
  }

  Future<String?> signUp({
    required String email,
    required String password,
    required String username,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$supabaseUrl/auth/v1/signup'),
            headers: _baseHeaders,
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
              'data': {'username': username.trim()},
            }),
          )
          .timeout(const Duration(seconds: 15));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode >= 400) {
        return body['msg']?.toString() ?? body['error_description']?.toString() ?? 'Signup failed';
      }

      final token = body['access_token']?.toString();
      final refresh = body['refresh_token']?.toString();
      final user = body['user'] as Map<String, dynamic>?;
      final uid = user?['id']?.toString();
      if (token == null || refresh == null || uid == null) {
        return 'Account created! Please confirm your email, then sign in.';
      }

      await _saveSession(token: token, refresh: refresh, uid: uid, email: email.trim());
      await pushCloudLibrary(
        username: username.trim().isEmpty ? email.trim().split('@').first : username.trim(),
        playlists: const [],
        favorites: const [],
      );
      return null;
    } catch (e) {
      return 'Network error: $e';
    }
  }

  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$supabaseUrl/auth/v1/token?grant_type=password'),
            headers: _baseHeaders,
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode >= 400) {
        return body['error_description']?.toString() ?? body['msg']?.toString() ?? 'Invalid email or password';
      }

      final token = body['access_token']?.toString();
      final refresh = body['refresh_token']?.toString();
      final user = body['user'] as Map<String, dynamic>?;
      final uid = user?['id']?.toString();
      if (token == null || refresh == null || uid == null) {
        return 'Unable to sign in.';
      }

      await _saveSession(token: token, refresh: refresh, uid: uid, email: email.trim());
      return null;
    } catch (e) {
      return 'Network error: $e';
    }
  }

  Future<bool> _refreshSession() async {
    if (refreshToken == null) return false;
    try {
      final res = await http
          .post(
            Uri.parse('$supabaseUrl/auth/v1/token?grant_type=refresh_token'),
            headers: _baseHeaders,
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return false;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final token = body['access_token']?.toString();
      final refresh = body['refresh_token']?.toString();
      final user = body['user'] as Map<String, dynamic>?;
      final uid = user?['id']?.toString() ?? userId;
      final email = user?['email']?.toString() ?? userEmail ?? '';
      if (token != null && refresh != null && uid != null) {
        await _saveSession(token: token, refresh: refresh, uid: uid, email: email);
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> signOut() async {
    accessToken = null;
    refreshToken = null;
    userId = null;
    userEmail = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyAccessToken);
    await prefs.remove(_keyRefreshToken);
    await prefs.remove(_keyUserId);
    await prefs.remove(_keyUserEmail);
    notifyListeners();
  }

  Future<CloudLibrary?> fetchCloudLibrary() async {
    if (!isLoggedIn) return null;
    isSyncing = true;
    notifyListeners();
    try {
      var res = await http.get(
        Uri.parse('$supabaseUrl/rest/v1/user_library?user_id=eq.$userId&select=*'),
        headers: {
          ..._baseHeaders,
          'Authorization': 'Bearer $accessToken',
        },
      ).timeout(const Duration(seconds: 12));

      if (res.statusCode == 401) {
        if (await _refreshSession()) {
          res = await http.get(
            Uri.parse('$supabaseUrl/rest/v1/user_library?user_id=eq.$userId&select=*'),
            headers: {
              ..._baseHeaders,
              'Authorization': 'Bearer $accessToken',
            },
          ).timeout(const Duration(seconds: 12));
        } else {
          lastSyncError = 'Session expired. Please sign in again.';
          await signOut();
          return null;
        }
      }

      if (res.statusCode != 200) {
        lastSyncError = 'Fetch HTTP ${res.statusCode}: ${res.body}';
        return null;
      }
      lastSyncError = null;
      final rows = jsonDecode(res.body) as List<dynamic>;
      if (rows.isEmpty) {
        final defaultName = (userEmail != null && userEmail!.contains('@'))
            ? userEmail!.split('@').first
            : 'Aryan Patel';
        lastSyncStatus = 'Account ready (0 playlists)';
        return CloudLibrary(username: defaultName, playlists: const [], favorites: const []);
      }
      final row = rows.first as Map<String, dynamic>;
      final playlists = (row['playlists'] as List<dynamic>? ?? [])
          .map((e) => Playlist.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final favorites = (row['favorites'] as List<dynamic>? ?? [])
          .map((e) => Song.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final uname = row['username']?.toString() ?? 'Aryan Patel';
      lastSyncStatus = 'Synced (${playlists.length} playlists)';
      return CloudLibrary(username: uname, playlists: playlists, favorites: favorites);
    } catch (e) {
      lastSyncError = 'Fetch error: $e';
      return null;
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  Future<bool> pushCloudLibrary({
    required String username,
    required List<Playlist> playlists,
    required List<Song> favorites,
  }) async {
    if (!isLoggedIn) return false;
    isSyncing = true;
    notifyListeners();
    try {
      final payload = jsonEncode({
        'user_id': userId,
        'username': username,
        'playlists': playlists.map((p) => p.toJson()).toList(),
        'favorites': favorites.map((s) => s.toJson()).toList(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });

      var res = await http
          .post(
            Uri.parse('$supabaseUrl/rest/v1/user_library?on_conflict=user_id'),
            headers: {
              ..._baseHeaders,
              'Authorization': 'Bearer $accessToken',
              'Prefer': 'resolution=merge-duplicates',
            },
            body: payload,
          )
          .timeout(const Duration(seconds: 12));

      if (res.statusCode == 401 && await _refreshSession()) {
        res = await http
            .post(
              Uri.parse('$supabaseUrl/rest/v1/user_library?on_conflict=user_id'),
              headers: {
                ..._baseHeaders,
                'Authorization': 'Bearer $accessToken',
                'Prefer': 'resolution=merge-duplicates',
              },
              body: payload,
            )
            .timeout(const Duration(seconds: 12));
      }
      if (res.statusCode >= 200 && res.statusCode < 300) {
        lastSyncError = null;
        lastSyncStatus = 'Saved ${playlists.length} playlists to Cloud';
        return true;
      }
      lastSyncError = 'Save HTTP ${res.statusCode}: ${res.body}';
      return false;
    } catch (e) {
      lastSyncError = e.toString();
      return false;
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  Future<(List<AdminUserRecord>, String?)> adminFetchUsers() async {
    if (!isAdmin) return (const <AdminUserRecord>[], 'Unauthorized: Admin only');
    try {
      var res = await http
          .post(
            Uri.parse('$supabaseUrl/rest/v1/rpc/admin_list_users'),
            headers: {
              ..._baseHeaders,
              'Authorization': 'Bearer $accessToken',
            },
            body: '{}',
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 401 && await _refreshSession()) {
        res = await http
            .post(
              Uri.parse('$supabaseUrl/rest/v1/rpc/admin_list_users'),
              headers: {
                ..._baseHeaders,
                'Authorization': 'Bearer $accessToken',
              },
              body: '{}',
            )
            .timeout(const Duration(seconds: 15));
      }

      if (res.statusCode != 200) {
        return (const <AdminUserRecord>[], 'HTTP ${res.statusCode}: ${res.body}');
      }
      final list = jsonDecode(res.body) as List<dynamic>;
      final users = list
          .whereType<Map>()
          .map((e) => AdminUserRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      return (users, null);
    } catch (e) {
      return (const <AdminUserRecord>[], 'Error: $e');
    }
  }

  Future<String?> adminResetPassword(String targetUserId, String newPassword) async {
    if (!isAdmin) return 'Unauthorized: Admin only';
    try {
      var res = await http
          .post(
            Uri.parse('$supabaseUrl/rest/v1/rpc/admin_reset_user_password'),
            headers: {
              ..._baseHeaders,
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({
              'target_user_id': targetUserId,
              'new_password': newPassword,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 401 && await _refreshSession()) {
        res = await http
            .post(
              Uri.parse('$supabaseUrl/rest/v1/rpc/admin_reset_user_password'),
              headers: {
                ..._baseHeaders,
                'Authorization': 'Bearer $accessToken',
              },
              body: jsonEncode({
                'target_user_id': targetUserId,
                'new_password': newPassword,
              }),
            )
            .timeout(const Duration(seconds: 15));
      }

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return null;
      }
      return 'HTTP ${res.statusCode}: ${res.body}';
    } catch (e) {
      return 'Error: $e';
    }
  }

  Future<String?> adminDeleteUser(String targetUserId) async {
    if (!isAdmin) return 'Unauthorized: Admin only';
    try {
      final res = await http
          .post(
            Uri.parse('$supabaseUrl/rest/v1/rpc/admin_delete_user'),
            headers: {
              ..._baseHeaders,
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({'target_user_id': targetUserId}),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return null;
      }
      return 'HTTP ${res.statusCode}: ${res.body}';
    } catch (e) {
      return 'Error: $e';
    }
  }

  Future<String?> adminSetUserBan(String targetUserId, bool ban) async {
    if (!isAdmin) return 'Unauthorized: Admin only';
    try {
      final res = await http
          .post(
            Uri.parse('$supabaseUrl/rest/v1/rpc/admin_set_user_ban'),
            headers: {
              ..._baseHeaders,
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({'target_user_id': targetUserId, 'ban_user': ban}),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode >= 200 && res.statusCode < 300) return null;
      return 'HTTP ${res.statusCode}: ${res.body}';
    } catch (e) {
      return 'Error: $e';
    }
  }

  Future<String?> adminCreateUser({
    required String email,
    required String password,
    required String username,
  }) async {
    if (!isAdmin) return 'Unauthorized: Admin only';
    try {
      final res = await http
          .post(
            Uri.parse('$supabaseUrl/rest/v1/rpc/admin_create_user'),
            headers: {
              ..._baseHeaders,
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({
              'new_email': email.trim(),
              'new_password': password,
              'new_username': username.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode >= 200 && res.statusCode < 300) return null;
      return 'HTTP ${res.statusCode}: ${res.body}';
    } catch (e) {
      return 'Error: $e';
    }
  }

  Future<String?> adminSetAnnouncement(String msg) async {
    if (!isAdmin) return 'Unauthorized: Admin only';
    try {
      final res = await http
          .post(
            Uri.parse('$supabaseUrl/rest/v1/rpc/admin_set_announcement'),
            headers: {
              ..._baseHeaders,
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({'msg': msg}),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode >= 200 && res.statusCode < 300) return null;
      return 'HTTP ${res.statusCode}: ${res.body}';
    } catch (e) {
      return 'Error: $e';
    }
  }

  Future<String> fetchAnnouncement() async {
    try {
      final res = await http
          .get(
            Uri.parse('$supabaseUrl/rest/v1/app_settings?id=eq.global&select=announcement'),
            headers: {
              ..._baseHeaders,
              if (accessToken != null) 'Authorization': 'Bearer $accessToken',
            },
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return '';
      final rows = jsonDecode(res.body) as List<dynamic>;
      if (rows.isEmpty) return '';
      return (rows.first as Map)['announcement']?.toString().trim() ?? '';
    } catch (_) {
      return '';
    }
  }
}
