import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../models/song.dart';
import '../services/downloader_service.dart';
import '../services/music_api.dart';
import '../services/player_service.dart';
import '../services/storage_service.dart';
import '../services/supabase_service.dart';
import '../services/web_media_session_stub.dart' if (dart.library.js_interop) '../services/web_media_session_web.dart';
import '../theme/aura_theme.dart';
import 'admin_panel_screen.dart';
import '../widgets/full_player_sheet.dart';
import '../widgets/song_tile.dart';

class HomeShell extends StatefulWidget {
  final StorageService storage;
  final DownloaderService downloader;
  final PlayerService player;
  final SupabaseService supabase;
  final ValueNotifier<ThemeMode> themeNotifier;

  const HomeShell({
    super.key,
    required this.storage,
    required this.downloader,
    required this.player,
    required this.supabase,
    required this.themeNotifier,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;
  String _username = 'Aryan Patel';
  List<Song> _homeSongs = [];
  List<Song> _searchSongs = [];
  List<SearchCollection> _searchAlbums = [];
  List<SearchCollection> _searchPlaylists = [];
  SearchCollection? _selectedCollection;
  List<Song> _collectionSongs = [];
  bool _loadingCollection = false;
  List<Song> _favorites = [];
  List<Song> _recentSongs = [];
  List<(Song, int)> _mostPlayed = [];
  List<Playlist> _playlists = [];
  String? _selectedPlaylistId;
  bool _showOffline = false;
  bool _loading = false;
  bool _syncingCloud = true;
  bool _loadingMoreHome = false;
  bool _loadingMoreSearch = false;
  String _homeQuery = 'Latest Hindi Hits 2025';
  String _searchQuery = '';
  String _announcement = '';
  int _homePage = 1;
  int _searchPage = 1;
  String _activeArtist = 'All';
  final _searchCtrl = TextEditingController();
  final _heroCtrl = PageController();
  Timer? _heroTimer;
  int _heroIndex = 0;

  static const _artists = [
    'All',
    'Arijit Singh',
    'Yo Yo Honey Singh',
    'Atif Aslam',
    'Shreya Ghoshal',
    'Sidhu Moose Wala',
    'Karan Aujla',
    'Pritam',
    'Jubin Nautiyal',
  ];

  static const _trendingTags = [
    'Arijit Singh',
    'Yo Yo Honey Singh',
    'Punjabi Hits',
    '90s Evergreen',
    'Lo-Fi Chill',
    'Karan Aujla',
    'Romantic Hits',
  ];

  @override
  void initState() {
    super.initState();
    _initData();
    _heroTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      final count = _homeSongs.length.clamp(0, 5);
      if (count <= 1 || !_heroCtrl.hasClients) return;
      final next = (_heroIndex + 1) % count;
      _heroCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _heroCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String get _accountId => widget.supabase.userId ?? 'default';

  Future<void> _initData() async {
    widget.player.onPersistLastPlayed = (song, posMs) {
      widget.storage.saveLastPlayed(song, posMs, accountId: _accountId);
    };
    _recentSongs = await widget.storage.getRecentSongs(accountId: _accountId);
    _mostPlayed = await widget.storage.getMostPlayed(accountId: _accountId);
    final lastPlayed = await widget.storage.getLastPlayed(accountId: _accountId);
    if (lastPlayed != null && widget.player.currentSong == null) {
      widget.player.restoreLastPlayed(lastPlayed.$1, lastPlayed.$2, playlist: _recentSongs);
    }
    if (mounted) setState(() {});
    await Future.wait([
      _fetchHome('Latest Hindi Hits 2025'),
      _syncFromCloud(showFeedback: false),
      _loadAnnouncement(),
    ]);
    if (kIsWeb) {
      _checkSharedPlaylistLink();
    }
  }

  Future<void> _loadAnnouncement() async {
    final msg = await widget.supabase.fetchAnnouncement();
    if (mounted && msg.isNotEmpty) {
      setState(() => _announcement = msg);
    }
  }

  Future<void> _checkSharedPlaylistLink() async {
    try {
      final plParam = Uri.base.queryParameters['pl'];
      if (plParam == null || plParam.isEmpty || !mounted) return;
      final normalized = base64Url.normalize(plParam);
      final jsonStr = utf8.decode(base64Url.decode(normalized));
      final decoded = jsonDecode(jsonStr);
      final shared = <Playlist>[];
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) shared.add(Playlist.fromJson(Map<String, dynamic>.from(item)));
        }
      } else if (decoded is Map) {
        shared.add(Playlist.fromJson(Map<String, dynamic>.from(decoded)));
      }
      if (shared.isEmpty || !mounted) return;
      final first = shared.first;
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AuraColors.card(ctx),
          title: Text('Shared Playlist: ${first.name}',
              style: TextStyle(color: AuraColors.text(ctx), fontWeight: FontWeight.bold)),
          content: Text(
            '${shared.length} playlist(s) • ${first.songs.length} songs shared via AURA Link',
            style: TextStyle(color: AuraColors.subtext(ctx)),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            if (first.songs.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _playSong(first.songs.first, first.songs);
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Play Now'),
              ),
            FilledButton.icon(
              onPressed: () async {
                final existingIds = _playlists.map((p) => p.id).toSet();
                for (final pl in shared) {
                  if (!existingIds.contains(pl.id)) {
                    _playlists = [pl, ..._playlists];
                    existingIds.add(pl.id);
                  }
                }
                if (mounted) setState(() => _tabIndex = 2);
                await _syncToCloud(showSuccess: true);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              icon: const Icon(Icons.bookmark_add_rounded),
              label: const Text('Save'),
            ),
          ],
        ),
      );
    } catch (_) {}
  }

  Future<void> _syncFromCloud({bool showFeedback = false}) async {
    if (!widget.supabase.isLoggedIn) return;
    if (mounted) setState(() => _syncingCloud = true);
    final cloud = await widget.supabase.fetchCloudLibrary();
    if (mounted) setState(() => _syncingCloud = false);
    if (cloud != null) {
      _playlists = [...cloud.playlists]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _favorites = [...cloud.favorites];
      if (cloud.username.isNotEmpty) _username = cloud.username;
      if (mounted) setState(() {});
      if (showFeedback) {
        _showMsg('Synced ${_playlists.length} playlist(s) for ${widget.supabase.userEmail ?? _username}!');
      }
    } else if (widget.supabase.lastSyncError != null) {
      if (mounted) setState(() {});
      _showMsg('Sync error: ${widget.supabase.lastSyncError}');
    }
  }

  Future<bool> _syncToCloud({bool showError = true, bool showSuccess = false}) async {
    if (!widget.supabase.isLoggedIn) return false;
    final ok = await widget.supabase.pushCloudLibrary(
      username: _username,
      playlists: _playlists,
      favorites: _favorites,
    );
    if (!ok && showError && widget.supabase.lastSyncError != null) {
      _showMsg('Sync error: ${widget.supabase.lastSyncError}');
    } else if (ok && showSuccess) {
      _showMsg('Saved to Cloud!');
    }
    return ok;
  }

  Future<void> _fetchHome(String query) async {
    _homeQuery = query;
    _homePage = 1;
    setState(() => _loading = true);
    try {
      final res = await MusicApi.searchSongs(query, page: 1);
      if (mounted) setState(() => _homeSongs = res);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMoreHome() async {
    if (_loadingMoreHome) return;
    setState(() => _loadingMoreHome = true);
    try {
      final nextPage = _homePage + 1;
      final more = await MusicApi.searchSongs(_homeQuery, page: nextPage);
      if (mounted && more.isNotEmpty) {
        final existingIds = _homeSongs.map((s) => s.trackId).toSet();
        final fresh = more.where((s) => !existingIds.contains(s.trackId)).toList();
        setState(() {
          _homePage = nextPage;
          _homeSongs = [..._homeSongs, ...fresh];
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingMoreHome = false);
    }
  }

  Future<void> _performSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    _searchQuery = q;
    _searchPage = 1;
    setState(() {
      _loading = true;
      _selectedCollection = null;
    });
    try {
      final songsF = MusicApi.searchSongs(q, page: 1);
      final albumsF = MusicApi.searchAlbums(q);
      final playlistsF = MusicApi.searchPublicPlaylists(q);
      final results = await Future.wait([songsF, albumsF, playlistsF]);
      if (mounted) {
        setState(() {
          _searchSongs = results[0] as List<Song>;
          _searchAlbums = results[1] as List<SearchCollection>;
          _searchPlaylists = results[2] as List<SearchCollection>;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMoreSearch() async {
    if (_loadingMoreSearch || _searchQuery.isEmpty) return;
    setState(() => _loadingMoreSearch = true);
    try {
      final nextPage = _searchPage + 1;
      final more = await MusicApi.searchSongs(_searchQuery, page: nextPage);
      if (mounted && more.isNotEmpty) {
        final existingIds = _searchSongs.map((s) => s.trackId).toSet();
        final fresh = more.where((s) => !existingIds.contains(s.trackId)).toList();
        setState(() {
          _searchPage = nextPage;
          _searchSongs = [..._searchSongs, ...fresh];
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingMoreSearch = false);
    }
  }

  Future<void> _openCollection(SearchCollection col) async {
    setState(() {
      _selectedCollection = col;
      _collectionSongs = [];
      _loadingCollection = true;
    });
    final songs = await MusicApi.getCollectionSongs(col);
    if (mounted) {
      setState(() {
        _collectionSongs = songs;
        _loadingCollection = false;
      });
    }
  }

  Future<void> _saveCollectionAsPlaylist(SearchCollection col, List<Song> songs) async {
    if (songs.isEmpty) return;
    final pl = Playlist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: col.title,
      description: col.subtitle,
      songs: songs,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    _playlists = [pl, ..._playlists];
    await _syncToCloud();
    if (mounted) setState(() {});
    _showMsg('Saved "${col.title}" to Playlists!');
  }

  bool _isFav(Song s) => _favorites.any((f) => f.trackId == s.trackId);

  Future<void> _toggleFav(Song s) async {
    setState(() {
      if (_isFav(s)) {
        _favorites.removeWhere((f) => f.trackId == s.trackId);
      } else {
        _favorites.insert(0, s);
      }
    });
    await _syncToCloud();
  }

  Future<void> _playSong(Song s, List<Song> list, {bool recordRecent = true, bool forceRestart = false}) async {
    await widget.player.play(s, playlist: list, forceRestart: forceRestart);
    if (recordRecent) {
      _recentSongs = [s, ..._recentSongs.where((r) => r.trackId != s.trackId)].take(15).toList();
      await widget.storage.saveRecentSongs(_recentSongs, accountId: _accountId);
      _mostPlayed = await widget.storage.recordSongPlay(s, accountId: _accountId);
      if (mounted) setState(() {});
    }
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: TextStyle(color: AuraColors.text(context))),
        backgroundColor: AuraColors.elevated(context),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _downloadSingleWithFeedback(Song song, {String? subFolder}) async {
    _showMsg('Downloading ${song.trackName}...');
    final saved = await widget.downloader.downloadSingle(song, subFolder: subFolder);
    if (saved != null) {
      _showMsg('Saved! Check Library → Offline or Files App');
    } else {
      _showMsg('Download failed. Check internet connection.');
    }
  }

  Future<void> _downloadZipWithFeedback(List<Song> songs, String title) async {
    if (songs.isEmpty) return;
    _showMsg('Creating ZIP for ${songs.length} songs...');
    final res = await widget.downloader.downloadAllAsZip(songs, title);
    if (res.zipFileName != null) {
      _showMsg('ZIP Ready: ${res.zipFileName}');
    }
  }

  Future<void> _exportPlaylists(List<Playlist> list, {String label = 'Playlists'}) async {
    if (list.isEmpty) {
      _showMsg('No playlists to export');
      return;
    }
    final jsonStr = jsonEncode(list.map((p) => p.toJson()).toList());
    final code = 'AURA_PLAYLISTS_V1:${base64Encode(utf8.encode(jsonStr))}';
    final shareLink = 'https://aura-music-aryan.vercel.app/?pl=${base64Url.encode(utf8.encode(jsonStr))}';
    try {
      await Clipboard.setData(ClipboardData(text: shareLink));
    } catch (_) {}
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) {
        final textCol = AuraColors.text(ctx);
        final subCol = AuraColors.subtext(ctx);
        final cardCol = AuraColors.card(ctx);
        final accentCol = AuraColors.accent(ctx);
        return AlertDialog(
          backgroundColor: cardCol,
          title: Text('Share $label', style: TextStyle(color: textCol, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Shareable link copied! Anyone can open this link to play & save your playlist.',
                  style: TextStyle(color: subCol, fontSize: 12.5),
                ),
                const SizedBox(height: 10),
                Container(
                  constraints: const BoxConstraints(maxHeight: 90),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AuraColors.bg(ctx),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AuraColors.border(ctx)),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      shareLink,
                      style: TextStyle(color: accentCol, fontSize: 11, fontFamily: 'monospace'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                _showMsg('Copied backup code!');
              },
              icon: const Icon(Icons.code_rounded, size: 17),
              label: const Text('Code'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: shareLink));
                _showMsg('Copied share link!');
              },
              icon: const Icon(Icons.link_rounded, size: 17),
              label: const Text('Copy Link'),
            ),
            FilledButton.icon(
              onPressed: () async {
                try {
                  await Share.share(shareLink, subject: 'AURA $label');
                } catch (_) {
                  await Clipboard.setData(ClipboardData(text: shareLink));
                  _showMsg('Copied share link!');
                }
              },
              icon: const Icon(Icons.share_rounded, size: 17),
              label: const Text('Share'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showImportPlaylistDialog() async {
    final ctrl = TextEditingController();
    String? err;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final textCol = AuraColors.text(ctx);
          final cardCol = AuraColors.card(ctx);
          return AlertDialog(
            backgroundColor: cardCol,
            title: Text('Import Playlist', style: TextStyle(color: textCol, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        final data = await Clipboard.getData(Clipboard.kTextPlain);
                        if (data?.text != null && data!.text!.trim().isNotEmpty) {
                          ctrl.text = data.text!;
                          setDlgState(() => err = null);
                        } else {
                          setDlgState(() => err = 'Clipboard is empty. Paste code in the box below.');
                        }
                      } catch (_) {
                        setDlgState(() => err = 'Tap inside the box below & paste your code.');
                      }
                    },
                    icon: const Icon(Icons.content_paste_rounded, size: 18),
                    label: const Text('Paste from Clipboard'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: ctrl,
                    maxLines: 4,
                    style: TextStyle(color: textCol, fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'Paste AURA_PLAYLISTS_V1:... code here',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  if (err != null) ...[
                    const SizedBox(height: 8),
                    Text(err!, style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 12)),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  final raw = ctrl.text.trim();
                  if (raw.isEmpty) {
                    setDlgState(() => err = 'Please paste a playlist code first');
                    return;
                  }
                  try {
                    String jsonPayload = raw;
                    if (raw.contains('pl=')) {
                      final uri = Uri.tryParse(raw);
                      final plParam = uri?.queryParameters['pl'];
                      if (plParam != null && plParam.isNotEmpty) {
                        jsonPayload = utf8.decode(base64Url.decode(base64Url.normalize(plParam)));
                      }
                    } else if (raw.startsWith('AURA_PLAYLISTS_V1:')) {
                      final b64 = raw.substring('AURA_PLAYLISTS_V1:'.length).trim();
                      jsonPayload = utf8.decode(base64Decode(b64));
                    }
                    final decoded = jsonDecode(jsonPayload);
                    final imported = <Playlist>[];
                    if (decoded is List) {
                      for (final item in decoded) {
                        if (item is Map) {
                          imported.add(Playlist.fromJson(Map<String, dynamic>.from(item)));
                        }
                      }
                    } else if (decoded is Map) {
                      imported.add(Playlist.fromJson(Map<String, dynamic>.from(decoded)));
                    }
                    if (imported.isEmpty) {
                      setDlgState(() => err = 'No valid playlists found in code');
                      return;
                    }
                    final existingIds = _playlists.map((p) => p.id).toSet();
                    int addedCount = 0;
                    for (final pl in imported) {
                      if (!existingIds.contains(pl.id)) {
                        _playlists = [pl, ..._playlists];
                        existingIds.add(pl.id);
                        addedCount++;
                      }
                    }
                    await _syncToCloud(showError: true);
                    if (mounted) setState(() {});
                    if (ctx.mounted) Navigator.pop(ctx);
                    _showMsg('Imported $addedCount playlist(s)!');
                  } catch (_) {
                    setDlgState(() => err = 'Invalid playlist code. Copy full code & try again.');
                  }
                },
                child: const Text('Import'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openFullPlayer() {
    if (widget.player.currentSong == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FullPlayerSheet(
        player: widget.player,
        downloader: widget.downloader,
        isFavorite: _isFav,
        onToggleFavorite: _toggleFav,
        onAddToPlaylist: _showAddToPlaylistDialog,
      ),
    );
  }

  Future<void> _showCreatePlaylistDialog({Song? pendingSong}) async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AuraColors.card(context),
        title: Text('Create Playlist', style: TextStyle(color: AuraColors.text(context), fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              style: TextStyle(color: AuraColors.text(context)),
              decoration: const InputDecoration(labelText: 'Playlist Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              style: TextStyle(color: AuraColors.text(context)),
              decoration: const InputDecoration(labelText: 'Description (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final pl = Playlist(
                id: DateTime.now().microsecondsSinceEpoch.toString(),
                name: name,
                description: descCtrl.text.trim(),
                songs: pendingSong != null ? [pendingSong] : [],
                createdAt: DateTime.now().millisecondsSinceEpoch,
              );
              _playlists = [pl, ..._playlists];
              if (mounted) {
                setState(() {});
                Navigator.pop(context);
              }
              await _syncToCloud(showSuccess: true);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showAddToPlaylistDialog(Song song) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AuraColors.card(context),
        title: Text('Add "${song.trackName}"',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AuraColors.text(context))),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.add_circle_outline_rounded, color: AuraColors.accent(context)),
                title: Text('Create New Playlist', style: TextStyle(color: AuraColors.accent(context), fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(context);
                  _showCreatePlaylistDialog(pendingSong: song);
                },
              ),
              if (_playlists.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView(
                    shrinkWrap: true,
                    children: _playlists
                        .map(
                          (pl) => ListTile(
                            leading: Icon(Icons.queue_music_rounded, color: AuraColors.subtext(context)),
                            title: Text(pl.name, style: TextStyle(color: AuraColors.text(context))),
                            subtitle: Text('${pl.songs.length} songs',
                                style: TextStyle(color: AuraColors.subtext(context), fontSize: 12)),
                            onTap: () async {
                              if (!pl.songs.any((x) => x.trackId == song.trackId)) {
                                _playlists = _playlists
                                    .map((p) => p.id == pl.id ? p.copyWith(songs: [...p.songs, song]) : p)
                                    .toList();
                                if (mounted) setState(() {});
                                await _syncToCloud(showSuccess: true);
                                if (mounted) setState(() {});
                              }
                              if (mounted) Navigator.pop(context);
                            },
                          ),
                        )
                        .toList(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 720;

    return ListenableBuilder(
      listenable: Listenable.merge([widget.player, widget.downloader]),
      builder: (context, _) {
        final bodyContent = Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: switch (_tabIndex) {
              0 => _buildHomeTab(),
              1 => _buildSearchTab(),
              2 => _buildPlaylistsTab(),
              3 => _buildFavoritesTab(),
              _ => _buildSettingsTab(),
            },
          ),
        );

        return Scaffold(
          backgroundColor: AuraColors.bg(context),
          body: SafeArea(
            child: Row(
              children: [
                if (isWide)
                  NavigationRail(
                    backgroundColor: AuraColors.card(context),
                    selectedIndex: _tabIndex,
                    onDestinationSelected: (i) {
                      setState(() => _tabIndex = i);
                      if (i == 2 || i == 3) _syncFromCloud();
                    },
                    labelType: NavigationRailLabelType.all,
                    indicatorColor: AuraColors.accentOrange.withValues(alpha: 0.2),
                    selectedIconTheme: const IconThemeData(color: AuraColors.accentOrange),
                    selectedLabelTextStyle: const TextStyle(color: AuraColors.accentOrange, fontSize: 12),
                    unselectedIconTheme: IconThemeData(color: AuraColors.subtext(context)),
                    unselectedLabelTextStyle: TextStyle(color: AuraColors.subtext(context), fontSize: 12),
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset('assets/aura_logo.png', width: 42, height: 42, fit: BoxFit.cover),
                      ),
                    ),
                    destinations: const [
                      NavigationRailDestination(icon: Icon(Icons.home_rounded), label: Text('Home')),
                      NavigationRailDestination(icon: Icon(Icons.search_rounded), label: Text('Search')),
                      NavigationRailDestination(icon: Icon(Icons.queue_music_rounded), label: Text('Library')),
                      NavigationRailDestination(icon: Icon(Icons.favorite_rounded), label: Text('Favorites')),
                      NavigationRailDestination(icon: Icon(Icons.settings_rounded), label: Text('Settings')),
                    ],
                  ),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(child: bodyContent),
                      if (widget.downloader.batchState != null) _buildBatchBanner(widget.downloader.batchState!),
                      if (widget.player.currentSong != null) _buildMiniPlayer(widget.player.currentSong!),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: isWide
              ? null
              : kIsWeb
                  ? Container(
                      decoration: BoxDecoration(
                        color: AuraColors.card(context),
                        border: Border(top: BorderSide(color: AuraColors.border(context))),
                      ),
                      child: NavigationBar(
                        backgroundColor: Colors.transparent,
                        elevation: 0,
                        selectedIndex: _tabIndex,
                        onDestinationSelected: (i) {
                          setState(() => _tabIndex = i);
                          if (i == 2 || i == 3) _syncFromCloud();
                        },
                        indicatorColor: AuraColors.accent(context).withValues(alpha: 0.16),
                        destinations: const [
                          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
                          NavigationDestination(icon: Icon(Icons.search_rounded), label: 'Search'),
                          NavigationDestination(icon: Icon(Icons.queue_music_rounded), label: 'Library'),
                          NavigationDestination(icon: Icon(Icons.favorite_rounded), label: 'Favorites'),
                          NavigationDestination(icon: Icon(Icons.settings_rounded), label: 'Settings'),
                        ],
                      ),
                    )
                  : ClipRect(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AuraColors.card(context).withValues(alpha: 0.78),
                            border: Border(top: BorderSide(color: AuraColors.border(context))),
                          ),
                          child: NavigationBar(
                            backgroundColor: Colors.transparent,
                            elevation: 0,
                            selectedIndex: _tabIndex,
                            onDestinationSelected: (i) {
                              setState(() => _tabIndex = i);
                              if (i == 2 || i == 3) _syncFromCloud();
                            },
                            indicatorColor: AuraColors.accent(context).withValues(alpha: 0.18),
                            destinations: const [
                              NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
                              NavigationDestination(icon: Icon(Icons.search_rounded), label: 'Search'),
                              NavigationDestination(icon: Icon(Icons.queue_music_rounded), label: 'Library'),
                              NavigationDestination(icon: Icon(Icons.favorite_rounded), label: 'Favorites'),
                              NavigationDestination(icon: Icon(Icons.settings_rounded), label: 'Settings'),
                            ],
                          ),
                        ),
                      ),
                    ),
        );
      },
    );
  }

  Widget _buildHomeTab() {
    return RefreshIndicator(
      color: AuraColors.accentOrange,
      onRefresh: () => _fetchHome(_homeQuery),
      child: CustomScrollView(
      cacheExtent: 600,
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset('assets/aura_logo.png', width: 44, height: 44, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('AURA',
                                  style: TextStyle(
                                    color: AuraColors.accent(context),
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 2,
                                  )),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AuraColors.accent(context).withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AuraColors.accent(context).withValues(alpha: 0.4)),
                                ),
                                child: Text(
                                  'By Aryan Patel',
                                  style: TextStyle(
                                    color: AuraColors.accent(context),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '${_greeting()} $_username',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AuraColors.subtext(context), fontSize: 12.5, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Search',
                      onPressed: () => setState(() => _tabIndex = 1),
                      style: IconButton.styleFrom(backgroundColor: AuraColors.card(context)),
                      icon: Icon(Icons.search_rounded, color: AuraColors.text(context), size: 20),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () => setState(() => _tabIndex = 4),
                      borderRadius: BorderRadius.circular(22),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [AuraColors.accentOrange, AuraColors.accentAmber]),
                        ),
                        child: CircleAvatar(
                          radius: 18,
                          backgroundColor: AuraColors.card(context),
                          child: Text(_username.isNotEmpty ? _username[0].toUpperCase() : 'A',
                              style: const TextStyle(color: AuraColors.accentOrange, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_announcement.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Builder(
                    builder: (context) {
                      final urlMatch = RegExp(r'https?://[^\s]+').firstMatch(_announcement);
                      final linkUrl = urlMatch?.group(0);
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: AuraColors.accent(context).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AuraColors.accent(context).withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.campaign_rounded, color: AuraColors.accent(context), size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _announcement,
                                style: TextStyle(color: AuraColors.text(context), fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (linkUrl != null)
                              TextButton(
                                onPressed: () {
                                  if (kIsWeb) {
                                    openExternalUrl(linkUrl);
                                  } else {
                                    Clipboard.setData(ClipboardData(text: linkUrl));
                                    _showMsg('Copied link: $linkUrl');
                                  }
                                },
                                child: Text(
                                  'Open',
                                  style: TextStyle(
                                    color: AuraColors.accent(context),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                              onPressed: () => setState(() => _announcement = ''),
                              icon: Icon(Icons.close_rounded, color: AuraColors.subtext(context), size: 17),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
                if ((_recentSongs.isNotEmpty ? _recentSongs : _homeSongs).length >= 2) ...[
                  const SizedBox(height: 16),
                  _buildQuickPlayGrid(_recentSongs.isNotEmpty ? _recentSongs : _homeSongs),
                ],
                if (_homeSongs.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  _buildHeroCarousel(_homeSongs.take(5).toList()),
                ],
                if (_recentSongs.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  _buildRecentlyPlayedShelf(),
                ],
                if (_mostPlayed.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  _buildMostPlayedShelf(),
                ],
                const SizedBox(height: 20),
                _buildMoodMixesShelf(),
                const SizedBox(height: 20),
                Text('Popular Artists',
                    style: TextStyle(color: AuraColors.text(context), fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    physics: const BouncingScrollPhysics(),
                    scrollDirection: Axis.horizontal,
                    itemCount: _artists.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final artist = _artists[i];
                      final active = _activeArtist == artist;
                      return ChoiceChip(
                        label: Text(artist),
                        selected: active,
                        selectedColor: AuraColors.accentOrange,
                        backgroundColor: AuraColors.card(context),
                        side: BorderSide(color: active ? AuraColors.accentOrange : AuraColors.border(context)),
                        labelStyle: TextStyle(
                          color: active ? Colors.black : AuraColors.text(context),
                          fontWeight: active ? FontWeight.bold : FontWeight.w500,
                        ),
                        onSelected: (_) {
                          setState(() => _activeArtist = artist);
                          _fetchHome(artist == 'All' ? 'Bollywood Latest Hits' : artist);
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _activeArtist == 'All' ? 'Top Tracks: Mix' : 'Top Tracks: $_activeArtist',
                      style: TextStyle(color: AuraColors.text(context), fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    if (_homeSongs.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => _downloadZipWithFeedback(_homeSongs, _activeArtist),
                        icon: const Icon(Icons.folder_zip_rounded, size: 16),
                        label: const Text('Download ZIP'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
        if (_loading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator(color: AuraColors.accentOrange)),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            sliver: SliverList.builder(
              itemCount: _homeSongs.length + (_homeSongs.isNotEmpty ? 1 : 0),
              itemBuilder: (_, i) {
                if (i == _homeSongs.length) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: _loadingMoreHome
                          ? const CircularProgressIndicator(color: AuraColors.accentOrange)
                          : OutlinedButton.icon(
                              onPressed: _loadMoreHome,
                              icon: const Icon(Icons.expand_more_rounded),
                              label: const Text('Load More Songs'),
                            ),
                    ),
                  );
                }
                final song = _homeSongs[i];
                return SongTile(
                  song: song,
                  isFavorite: _isFav(song),
                  isPlayingNow: widget.player.currentSong?.trackId == song.trackId,
                  downloadStatus: widget.downloader.statusMap[song.trackId] ?? TrackDownloadStatus.idle,
                  onTap: () => _playSong(song, _homeSongs),
                  onFavoriteTap: () => _toggleFav(song),
                  onDownloadTap: () => _downloadSingleWithFeedback(song),
                  onAddToPlaylistTap: () => _showAddToPlaylistDialog(song),
                  onAddToQueueTap: () {
                    widget.player.addToQueue(song);
                    _showMsg('Added "${song.trackName}" to Queue');
                  },
                );
              },
            ),
          ),
      ],
    ),
    );
  }

  Widget _buildSearchTab() {
    final textCol = AuraColors.text(context);
    final subCol = AuraColors.subtext(context);
    final cardCol = AuraColors.card(context);

    final openCol = _selectedCollection;
    if (openCol != null) {
      return ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _selectedCollection = null),
                icon: Icon(Icons.arrow_back_rounded, color: textCol),
              ),
              Expanded(
                child: Text(
                  openCol.isPlaylist ? 'Playlist' : 'Movie / Album',
                  style: TextStyle(color: subCol, fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardCol,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AuraColors.accentOrange.withValues(alpha: 0.4)),
            ),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: openCol.imageUrl.isNotEmpty
                      ? CachedNetworkImage(imageUrl: openCol.imageUrl, width: 140, height: 140, fit: BoxFit.cover)
                      : Container(
                          width: 140,
                          height: 140,
                          color: AuraColors.elevated(context),
                          child: const Icon(Icons.album_rounded, color: AuraColors.accentOrange, size: 54),
                        ),
                ),
                const SizedBox(height: 12),
                Text(
                  openCol.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textCol, fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(openCol.subtitle, textAlign: TextAlign.center, style: TextStyle(color: subCol, fontSize: 13)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _collectionSongs.isEmpty
                            ? null
                            : () => _playSong(_collectionSongs.first, _collectionSongs),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play All'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _collectionSongs.isEmpty
                            ? null
                            : () => _downloadZipWithFeedback(_collectionSongs, openCol.title),
                        icon: const Icon(Icons.folder_zip_rounded, size: 18),
                        label: const Text('Download ZIP'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _collectionSongs.isEmpty
                        ? null
                        : () => _saveCollectionAsPlaylist(openCol, _collectionSongs),
                    icon: const Icon(Icons.playlist_add_rounded),
                    label: const Text('Save to My Playlists'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_loadingCollection)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator(color: AuraColors.accentOrange)),
            )
          else if (_collectionSongs.isEmpty)
            Center(child: Text('No songs found in this album.', style: TextStyle(color: subCol)))
          else
            ..._collectionSongs.map(
              (song) => SongTile(
                song: song,
                isFavorite: _isFav(song),
                isPlayingNow: widget.player.currentSong?.trackId == song.trackId,
                downloadStatus: widget.downloader.statusMap[song.trackId] ?? TrackDownloadStatus.idle,
                onTap: () => _playSong(song, _collectionSongs),
                onFavoriteTap: () => _toggleFav(song),
                onDownloadTap: () => _downloadSingleWithFeedback(song, subFolder: openCol.title),
                onAddToPlaylistTap: () => _showAddToPlaylistDialog(song),
                  onAddToQueueTap: () {
                    widget.player.addToQueue(song);
                    _showMsg('Added "${song.trackName}" to Queue');
                  },
              ),
            ),
        ],
      );
    }

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        Text('Search', style: TextStyle(color: textCol, fontSize: 28, fontWeight: FontWeight.bold)),
        const SizedBox(height: 14),
        TextField(
          controller: _searchCtrl,
          style: TextStyle(color: textCol),
          textInputAction: TextInputAction.search,
          onSubmitted: _performSearch,
          decoration: InputDecoration(
            hintText: 'Search songs, movies, or playlists...',
            hintStyle: TextStyle(color: subCol),
            prefixIcon: Icon(Icons.search_rounded, color: textCol),
            suffixIcon: _searchCtrl.text.isNotEmpty
                ? IconButton(
                    icon: Icon(Icons.close_rounded, color: textCol),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() {
                        _searchSongs = [];
                        _searchAlbums = [];
                        _searchPlaylists = [];
                      });
                    },
                  )
                : null,
            filled: true,
            fillColor: cardCol,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(28),
              borderSide: BorderSide(color: AuraColors.border(context)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(28),
              borderSide: const BorderSide(color: AuraColors.accentOrange),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Trending Searches', style: TextStyle(color: textCol, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _trendingTags
              .map(
                (t) => ActionChip(
                  label: Text(t, style: TextStyle(color: textCol)),
                  backgroundColor: cardCol,
                  onPressed: () {
                    _searchCtrl.text = t;
                    _performSearch(t);
                  },
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 16),
        if (_loading)
          const Center(child: CircularProgressIndicator(color: AuraColors.accentOrange))
        else ...[
          if (_searchAlbums.isNotEmpty) ...[
            Text('Movies & Albums', style: TextStyle(color: textCol, fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            SizedBox(
              height: 174,
              child: ListView.separated(
                physics: const BouncingScrollPhysics(),
                scrollDirection: Axis.horizontal,
                itemCount: _searchAlbums.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _buildCollectionCard(_searchAlbums[i]),
              ),
            ),
            const SizedBox(height: 18),
          ],
          if (_searchPlaylists.isNotEmpty) ...[
            Text('Public Playlists', style: TextStyle(color: textCol, fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            SizedBox(
              height: 174,
              child: ListView.separated(
                physics: const BouncingScrollPhysics(),
                scrollDirection: Axis.horizontal,
                itemCount: _searchPlaylists.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _buildCollectionCard(_searchPlaylists[i]),
              ),
            ),
            const SizedBox(height: 18),
          ],
          if (_searchSongs.isNotEmpty) ...[
            Text('Songs', style: TextStyle(color: textCol, fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
          ],
          ..._searchSongs.map(
            (song) => SongTile(
              song: song,
              isFavorite: _isFav(song),
              isPlayingNow: widget.player.currentSong?.trackId == song.trackId,
              downloadStatus: widget.downloader.statusMap[song.trackId] ?? TrackDownloadStatus.idle,
              onTap: () => _playSong(song, _searchSongs, recordRecent: true),
              onFavoriteTap: () => _toggleFav(song),
              onDownloadTap: () => _downloadSingleWithFeedback(song),
              onAddToPlaylistTap: () => _showAddToPlaylistDialog(song),
                  onAddToQueueTap: () {
                    widget.player.addToQueue(song);
                    _showMsg('Added "${song.trackName}" to Queue');
                  },
            ),
          ),
          if (_searchSongs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: _loadingMoreSearch
                    ? const CircularProgressIndicator(color: AuraColors.accentOrange)
                    : OutlinedButton.icon(
                        onPressed: _loadMoreSearch,
                        icon: const Icon(Icons.expand_more_rounded),
                        label: const Text('Load More Songs'),
                      ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildCollectionCard(SearchCollection col) {
    final textCol = AuraColors.text(context);
    final subCol = AuraColors.subtext(context);
    return InkWell(
      onTap: () => _openCollection(col),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 132,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AuraColors.card(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AuraColors.border(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: col.imageUrl.isNotEmpty
                  ? CachedNetworkImage(imageUrl: col.imageUrl, width: 116, height: 108, fit: BoxFit.cover)
                  : Container(
                      width: 116,
                      height: 108,
                      color: AuraColors.elevated(context),
                      child: const Icon(Icons.album_rounded, color: AuraColors.accentOrange),
                    ),
            ),
            const SizedBox(height: 8),
            Text(
              col.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: textCol, fontWeight: FontWeight.w600, fontSize: 12),
            ),
            Text(
              col.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: subCol, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaylistsTab() {
    final selected = _playlists.where((p) => p.id == _selectedPlaylistId).firstOrNull;
    if (selected != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _selectedPlaylistId = null),
                icon: Icon(Icons.arrow_back_rounded, color: AuraColors.text(context)),
              ),
              Expanded(
                child: Text(selected.name,
                    style: TextStyle(color: AuraColors.text(context), fontSize: 22, fontWeight: FontWeight.bold)),
              ),
              IconButton(
                tooltip: 'Export Playlist',
                onPressed: () => _exportPlaylists([selected], label: selected.name),
                icon: const Icon(Icons.ios_share_rounded, color: AuraColors.accentOrange),
              ),
              IconButton(
                onPressed: () async {
                  _playlists.removeWhere((p) => p.id == selected.id);
                  _selectedPlaylistId = null;
                  setState(() {});
                  await _syncToCloud();
                },
                icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF6B6B)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: selected.songs.isEmpty
                      ? null
                      : () => _playSong(selected.songs.first, selected.songs, forceRestart: true),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Play All'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: selected.songs.isEmpty
                      ? null
                      : () => _downloadZipWithFeedback(selected.songs, selected.name),
                  icon: const Icon(Icons.folder_zip_rounded),
                  label: const Text('Download ZIP'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...selected.songs.map(
            (song) => SongTile(
              song: song,
              isFavorite: _isFav(song),
              isPlayingNow: widget.player.currentSong?.trackId == song.trackId,
              downloadStatus: widget.downloader.statusMap[song.trackId] ?? TrackDownloadStatus.idle,
              onTap: () => _playSong(song, selected.songs),
              onFavoriteTap: () => _toggleFav(song),
              onDownloadTap: () => _downloadSingleWithFeedback(song, subFolder: selected.name),
              onRemoveTap: () async {
                _playlists = _playlists
                    .map((p) => p.id == selected.id
                        ? p.copyWith(songs: p.songs.where((s) => s.trackId != song.trackId).toList())
                        : p)
                    .toList();
                setState(() {});
                await _syncToCloud();
              },
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text('Playlists (${_playlists.length})')),
                  ButtonSegment(value: true, label: Text('Offline (${widget.downloader.downloadedTracks.length})')),
                ],
                selected: {_showOffline},
                onSelectionChanged: (s) => setState(() => _showOffline = s.first),
              ),
            ),
            if (!_showOffline) ...[
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _showCreatePlaylistDialog(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        if (_showOffline) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Offline MP3s',
                  style: TextStyle(color: AuraColors.accentOrange, fontSize: 26, fontWeight: FontWeight.bold)),
              if (widget.downloader.downloadedTracks.isNotEmpty)
                FilledButton.icon(
                  onPressed: () {
                    final list = widget.downloader.downloadedTracks.map((t) => t.song).toList();
                    _playSong(list.first, list, forceRestart: true);
                  },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Play All'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ...widget.downloader.downloadedTracks.map(
            (t) => SongTile(
              song: t.song,
              isFavorite: _isFav(t.song),
              isPlayingNow: widget.player.currentSong?.trackId == t.song.trackId,
              downloadStatus: TrackDownloadStatus.downloaded,
              onTap: () => _playSong(
                t.song,
                widget.downloader.downloadedTracks.map((x) => x.song).toList(),
              ),
              onFavoriteTap: () => _toggleFav(t.song),
              onShareTap: () => widget.downloader.shareFile(t.localPath, t.fileName),
              onRemoveTap: () => widget.downloader.removeDownload(t),
            ),
          ),
        ] else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Playlists',
                  style: TextStyle(color: AuraColors.accentOrange, fontSize: 28, fontWeight: FontWeight.bold)),
              Row(
                children: [
                  ActionChip(
                    avatar: Icon(
                      widget.supabase.isLoggedIn ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                      size: 16,
                      color: widget.supabase.isLoggedIn ? AuraColors.accentOrange : AuraColors.textSecondary,
                    ),
                    label: Text(
                      widget.supabase.isLoggedIn
                          ? (widget.supabase.isSyncing ? 'Syncing...' : 'Cloud Sync')
                          : 'Sign In to Sync',
                      style: TextStyle(
                        color: AuraColors.text(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: AuraColors.card(context),
                    onPressed: () {
                      _syncFromCloud(showFeedback: true);
                    },
                  ),
                  IconButton(
                    tooltip: 'Import Playlist',
                    onPressed: _showImportPlaylistDialog,
                    icon: const Icon(Icons.file_download_rounded, color: AuraColors.accentOrange),
                  ),
                  if (_playlists.isNotEmpty)
                    IconButton(
                      tooltip: 'Export All Playlists',
                      onPressed: () => _exportPlaylists(_playlists, label: 'All Playlists'),
                      icon: const Icon(Icons.ios_share_rounded, color: AuraColors.accentOrange),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (widget.supabase.userEmail != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Account: ${widget.supabase.userEmail} • ${_syncingCloud ? "Loading from backend..." : "${_playlists.length} playlist(s) synced"}',
                style: TextStyle(color: AuraColors.subtext(context), fontSize: 12),
              ),
            ),
          if (_syncingCloud && _playlists.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator(color: AuraColors.accentOrange)),
            )
          else if (widget.supabase.lastSyncError != null)
            Card(
              color: const Color(0xFF2B1215),
              child: ListTile(
                leading: const Icon(Icons.error_outline_rounded, color: Color(0xFFFF6B6B)),
                title: Text(widget.supabase.lastSyncError!, style: const TextStyle(color: Colors.white, fontSize: 13)),
                trailing: TextButton(
                  onPressed: () => _syncFromCloud(showFeedback: true),
                  child: const Text('Retry'),
                ),
              ),
            ),
          ..._playlists.map(
            (pl) => Card(
              color: AuraColors.card(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: AuraColors.border(context)),
              ),
              child: ListTile(
                onTap: () => setState(() => _selectedPlaylistId = pl.id),
                leading: Icon(Icons.queue_music_rounded, color: AuraColors.accent(context), size: 32),
                title: Text(pl.name, style: TextStyle(color: AuraColors.text(context), fontWeight: FontWeight.bold)),
                subtitle: Text('${pl.songs.length} songs', style: TextStyle(color: AuraColors.subtext(context))),
                trailing: IconButton(
                  icon: Icon(Icons.folder_zip_rounded, color: AuraColors.accent(context)),
                  onPressed: pl.songs.isEmpty ? null : () => widget.downloader.downloadAllAsZip(pl.songs, pl.name),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFavoritesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Favorite Songs',
            style: TextStyle(color: AuraColors.accent(context), fontSize: 30, fontWeight: FontWeight.bold)),
        Text('${_favorites.length} loved tracks', style: TextStyle(color: AuraColors.subtext(context))),
        const SizedBox(height: 14),
        if (_favorites.isNotEmpty)
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _playSong(_favorites.first, _favorites, forceRestart: true),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Play All'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => widget.downloader.downloadAllAsZip(_favorites, 'Favorites'),
                  icon: const Icon(Icons.folder_zip_rounded),
                  label: const Text('Download ZIP'),
                ),
              ),
            ],
          ),
        const SizedBox(height: 12),
        ..._favorites.map(
          (song) => SongTile(
            song: song,
            isFavorite: true,
            isPlayingNow: widget.player.currentSong?.trackId == song.trackId,
            downloadStatus: widget.downloader.statusMap[song.trackId] ?? TrackDownloadStatus.idle,
            onTap: () => _playSong(song, _favorites),
            onFavoriteTap: () => _toggleFav(song),
            onDownloadTap: () => widget.downloader.downloadSingle(song, subFolder: 'Favorites'),
            onAddToPlaylistTap: () => _showAddToPlaylistDialog(song),
                  onAddToQueueTap: () {
                    widget.player.addToQueue(song);
                    _showMsg('Added "${song.trackName}" to Queue');
                  },
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTab() {
    final isDark = AuraColors.isDark(context);
    final textCol = AuraColors.text(context);
    final subCol = AuraColors.subtext(context);
    final cardCol = AuraColors.card(context);
    final accentCol = AuraColors.accent(context);
    final borderCol = AuraColors.border(context);

    Widget sectionHeader(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(6, 18, 6, 8),
          child: Text(
            title,
            style: TextStyle(
              color: subCol,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        );

    Widget groupedCard(List<Widget> children) => Container(
          decoration: BoxDecoration(
            color: cardCol,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderCol),
          ),
          child: Column(
            children: [
              for (int i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1) Divider(height: 1, indent: 56, color: borderCol),
              ],
            ],
          ),
        );

    Widget statPill(String count, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: AuraColors.bg(context).withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderCol),
            ),
            child: Column(
              children: [
                Text(count, style: TextStyle(color: accentCol, fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(label, style: TextStyle(color: subCol, fontSize: 11, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        );

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Text('Settings', style: TextStyle(color: accentCol, fontSize: 30, fontWeight: FontWeight.w900)),
        const SizedBox(height: 14),

        // Profile Hero Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                accentCol.withValues(alpha: isDark ? 0.16 : 0.10),
                cardCol,
              ],
            ),
            border: Border.all(color: accentCol.withValues(alpha: 0.45)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: [AuraColors.accentOrange, AuraColors.accentAmber]),
                    ),
                    child: CircleAvatar(
                      radius: 26,
                      backgroundColor: cardCol,
                      child: Text(
                        _username.isNotEmpty ? _username[0].toUpperCase() : 'A',
                        style: TextStyle(color: accentCol, fontSize: 22, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_username, style: TextStyle(color: textCol, fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(
                          widget.supabase.userEmail ?? 'Signed In',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: subCol, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Edit Profile Name',
                    onPressed: () async {
                      final ctrl = TextEditingController(text: _username);
                      await showDialog(
                        context: context,
                        builder: (_) => AlertDialog(
                          backgroundColor: cardCol,
                          title: Text('Edit Profile Name', style: TextStyle(color: textCol)),
                          content: TextField(controller: ctrl, style: TextStyle(color: textCol)),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                            FilledButton(
                              onPressed: () async {
                                final newName = ctrl.text.trim();
                                if (newName.isNotEmpty) {
                                  _username = newName;
                                  await _syncToCloud(showSuccess: true);
                                }
                                if (mounted) {
                                  setState(() {});
                                  Navigator.pop(context);
                                }
                              },
                              child: const Text('Save'),
                            ),
                          ],
                        ),
                      );
                    },
                    icon: Icon(Icons.edit_rounded, color: accentCol, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  statPill('${_playlists.length}', 'Playlists'),
                  const SizedBox(width: 8),
                  statPill('${_favorites.length}', 'Favorites'),
                  const SizedBox(width: 8),
                  statPill('${widget.downloader.downloadedTracks.length}', 'Offline'),
                ],
              ),
            ],
          ),
        ),

        if (widget.supabase.isAdmin) ...[
          sectionHeader('ADMIN CONTROLS'),
          groupedCard([
            ListTile(
              leading: Icon(Icons.admin_panel_settings_rounded, color: accentCol),
              title: Text('Admin Panel', style: TextStyle(color: textCol, fontWeight: FontWeight.w800)),
              subtitle: Text('View all accounts, last login & reset passwords', style: TextStyle(color: subCol, fontSize: 12)),
              trailing: Icon(Icons.chevron_right_rounded, color: accentCol),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AdminPanelScreen(supabase: widget.supabase),
                  ),
                );
              },
            ),
          ]),
        ],

        sectionHeader('ACCOUNT & CLOUD SYNC'),
        groupedCard([
          ListTile(
            leading: Icon(Icons.cloud_done_rounded, color: accentCol),
            title: Text('Cloud Library Sync', style: TextStyle(color: textCol, fontWeight: FontWeight.w600)),
            subtitle: Text(
              widget.supabase.isSyncing
                  ? 'Syncing with Supabase...'
                  : (widget.supabase.lastSyncStatus ?? 'Active • Tap to refresh now'),
              style: TextStyle(color: subCol, fontSize: 12),
            ),
            trailing: Icon(Icons.refresh_rounded, color: accentCol),
            onTap: () => _syncFromCloud(showFeedback: true),
          ),
          ListTile(
            leading: Icon(Icons.ios_share_rounded, color: accentCol),
            title: Text('Export Playlists Backup', style: TextStyle(color: textCol, fontWeight: FontWeight.w600)),
            subtitle: Text('Copy or share all playlists as backup code', style: TextStyle(color: subCol, fontSize: 12)),
            trailing: Icon(Icons.chevron_right_rounded, color: subCol),
            onTap: _playlists.isEmpty
                ? () => _showMsg('No playlists to export yet.')
                : () => _exportPlaylists(_playlists, label: 'All Playlists'),
          ),
          ListTile(
            leading: Icon(Icons.file_download_rounded, color: accentCol),
            title: Text('Import Playlist', style: TextStyle(color: textCol, fontWeight: FontWeight.w600)),
            subtitle: Text('Restore or add playlists from backup code', style: TextStyle(color: subCol, fontSize: 12)),
            trailing: Icon(Icons.chevron_right_rounded, color: subCol),
            onTap: _showImportPlaylistDialog,
          ),
          ListTile(
            leading: const Icon(Icons.logout_rounded, color: Color(0xFFFF6B6B)),
            title: const Text('Sign Out', style: TextStyle(color: Color(0xFFFF6B6B), fontWeight: FontWeight.w700)),
            subtitle: Text('Switch or sign in to another account', style: TextStyle(color: subCol, fontSize: 12)),
            onTap: () async => await widget.supabase.signOut(),
          ),
        ]),

        sectionHeader('APPEARANCE & AUDIO'),
        groupedCard([
          SwitchListTile(
            secondary: Icon(isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded, color: accentCol),
            title: Text('Dark Mode', style: TextStyle(color: textCol, fontWeight: FontWeight.w600)),
            subtitle: Text(
              isDark ? 'Obsidian Dark • #76EE00 Neon Lime' : 'Clean Light Mode Active',
              style: TextStyle(color: subCol, fontSize: 12),
            ),
            value: isDark,
            activeThumbColor: AuraColors.accentOrange,
            onChanged: (val) async {
              widget.themeNotifier.value = val ? ThemeMode.dark : ThemeMode.light;
              await widget.storage.saveIsDarkMode(val);
            },
          ),
          ListTile(
            leading: Icon(Icons.high_quality_rounded, color: accentCol),
            title: Text('Streaming & Download Quality', style: TextStyle(color: textCol, fontWeight: FontWeight.w600)),
            subtitle: Text('HD 320 kbps Extreme Quality', style: TextStyle(color: subCol, fontSize: 12)),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: accentCol.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('320 KBPS', style: TextStyle(color: accentCol, fontSize: 10, fontWeight: FontWeight.w800)),
            ),
          ),
          ListTile(
            leading: Icon(Icons.phone_in_talk_rounded, color: accentCol),
            title: Text('Background & Call Auto-Resume', style: TextStyle(color: textCol, fontWeight: FontWeight.w600)),
            subtitle: Text('Lock-screen controls & auto-next active', style: TextStyle(color: subCol, fontSize: 12)),
            trailing: Icon(Icons.check_circle_rounded, color: accentCol, size: 20),
          ),
        ]),

        sectionHeader('ABOUT AURA'),
        groupedCard([
          ListTile(
            leading: Icon(Icons.menu_book_rounded, color: accentCol),
            title: Text('Install & User Guide', style: TextStyle(color: textCol, fontWeight: FontWeight.w700)),
            subtitle: Text('Android APK • iPhone IPA & Web App Guide', style: TextStyle(color: subCol, fontSize: 12)),
            trailing: Icon(Icons.chevron_right_rounded, color: subCol),
            onTap: () {
              if (kIsWeb) {
                openExternalUrl('https://aura-music-aryan.vercel.app/guide.html');
              } else {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: cardCol,
                    title: Text('AURA Install & Use Guide', style: TextStyle(color: textCol, fontWeight: FontWeight.bold)),
                    content: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Android (.apk)', style: TextStyle(color: accentCol, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text('• Allow Notifications & Unrestricted Battery for Lock Screen Player.', style: TextStyle(color: subCol, fontSize: 12.5)),
                          const SizedBox(height: 12),
                          Text('iPhone (Web App & .ipa)', style: TextStyle(color: accentCol, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text('• Safari: Open aura-music-aryan.vercel.app → Share → Add to Home Screen.\n• IPA: Download from GitHub Actions & install via Sideloadly / AltStore.', style: TextStyle(color: subCol, fontSize: 12.5)),
                          const SizedBox(height: 12),
                          Text('Pro Features', style: TextStyle(color: accentCol, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text('• Swipe MiniPlayer left/right for Next/Prev.\n• Tap Lyrics for live synced lines (tap line to seek).\n• Use Drive Mode (Car icon) & Lo-Fi (0.85x) in Full Player.', style: TextStyle(color: subCol, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it'))],
                  ),
                );
              }
            },
          ),
          if (kIsWeb)
            ListTile(
              leading: Icon(Icons.android_rounded, color: accentCol),
              title: Text('Download Android App (.apk)', style: TextStyle(color: textCol, fontWeight: FontWeight.w700)),
              subtitle: Text('Install latest AURA_Synced.apk on Android', style: TextStyle(color: subCol, fontSize: 12)),
              trailing: Icon(Icons.download_rounded, color: accentCol),
              onTap: () {
                openExternalUrl('https://github.com/arynagrowmore/AURA-MUSIC-/releases/download/latest/AURA-Synced.apk');
                _showMsg('Downloading latest Android APK...');
              },
            ),
          ListTile(
            leading: Icon(Icons.person_rounded, color: accentCol),
            title: Text('Made by Aryan Patel', style: TextStyle(color: textCol, fontWeight: FontWeight.w700)),
            subtitle: Text('AURA Music • Creator & Developer', style: TextStyle(color: subCol, fontSize: 12)),
          ),
          ListTile(
            leading: Icon(Icons.devices_rounded, color: accentCol),
            title: Text('Cross-Platform Edition', style: TextStyle(color: textCol, fontWeight: FontWeight.w600)),
            subtitle: Text('iPhone • Android • Web • Windows', style: TextStyle(color: subCol, fontSize: 12)),
            trailing: Text('v2.0', style: TextStyle(color: subCol, fontWeight: FontWeight.w700)),
          ),
        ]),
      ],
    );
  }

  Widget _buildBatchBanner(BatchDownloadState b) {
    final pct = b.total > 0 ? (b.completed + b.failed) / b.total : 0.0;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AuraColors.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuraColors.accentOrange.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(b.isRunning ? Icons.download_rounded : Icons.folder_zip_rounded, color: AuraColors.accentOrange),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.isRunning
                          ? 'Downloading & Zipping (${b.completed}/${b.total})'
                          : (b.zipFileName ?? 'Saved ${b.completed}/${b.total} MP3s'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    Text('${b.title} • ${b.currentSongName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AuraColors.textSecondary, fontSize: 11)),
                  ],
                ),
              ),
              if (!b.isRunning && b.zipPath != null)
                IconButton(
                  icon: const Icon(Icons.share_rounded, color: AuraColors.accentOrange),
                  onPressed: () => widget.downloader.shareFile(b.zipPath!, b.zipFileName ?? 'AURA.zip'),
                ),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: AuraColors.textSecondary),
                onPressed: b.isRunning ? widget.downloader.cancelBatch : widget.downloader.clearBanner,
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: pct.clamp(0.0, 1.0),
            color: AuraColors.accentOrange,
            backgroundColor: Colors.white12,
          ),
        ],
      ),
    );
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning,';
    if (h < 17) return 'Good Afternoon,';
    return 'Good Evening,';
  }

  Widget _buildHeroCarousel(List<Song> items) {
    return Column(
      children: [
        SizedBox(
          height: 178,
          child: PageView.builder(
            controller: _heroCtrl,
            itemCount: items.length,
            onPageChanged: (i) => setState(() => _heroIndex = i),
            itemBuilder: (_, i) {
              final hero = items[i];
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AuraColors.accentOrange.withValues(alpha: 0.7)),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(21),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (hero.artworkUrl.isNotEmpty)
                        CachedNetworkImage(imageUrl: hero.artworkUrl, fit: BoxFit.cover),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xEE08090D), Color(0xCC0C0D14), Color(0x4408090D)],
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AuraColors.accentOrange.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AuraColors.accentOrange),
                              ),
                              child: Text('TRENDING #${i + 1}',
                                  style: const TextStyle(
                                      color: AuraColors.accentAmber, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(hero.trackName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                                Text(hero.artistName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: AuraColors.textSecondary, fontSize: 13)),
                              ],
                            ),
                            FilledButton.icon(
                              onPressed: () => _playSong(hero, _homeSongs),
                              style: FilledButton.styleFrom(
                                backgroundColor: AuraColors.accentOrange,
                                foregroundColor: Colors.black,
                              ),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('Play Now', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (items.length > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(items.length, (i) {
              final active = i == _heroIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: active ? AuraColors.accent(context) : AuraColors.border(context),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }

  Widget _buildMoodMixesShelf() {
    const moods = [
      ('Gym & Workout', 'Hindi Gym Workout Pump', Icons.fitness_center_rounded, Color(0xFF76EE00), Color(0xFF1F4D00)),
      ('Night Drive', 'Late Night Drive Bollywood', Icons.directions_car_rounded, Color(0xFF00E5FF), Color(0xFF003B4D)),
      ('Party Hits', 'Bollywood Party Dance Hits', Icons.celebration_rounded, Color(0xFFFF4D8D), Color(0xFF4D0026)),
      ('Chill Lo-Fi', 'Hindi Lofi Chill Slowed', Icons.headphones_rounded, Color(0xFFA78BFA), Color(0xFF28194D)),
      ('Romantic', 'Arijit Singh Romantic Hits', Icons.favorite_rounded, Color(0xFFFF8C3B), Color(0xFF4D2200)),
    ];
    final textCol = AuraColors.text(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Moods & Vibes', style: TextStyle(color: textCol, fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        SizedBox(
          height: 86,
          child: ListView.separated(
            physics: const BouncingScrollPhysics(),
            scrollDirection: Axis.horizontal,
            itemCount: moods.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final (title, query, icon, c1, c2) = moods[i];
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () async {
                  HapticFeedback.selectionClick();
                  setState(() => _activeArtist = title);
                  await _fetchHome(query);
                  if (_homeSongs.isNotEmpty) {
                    _playSong(_homeSongs.first, _homeSongs);
                  }
                },
                child: Container(
                  width: 138,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [c1.withValues(alpha: 0.35), c2],
                    ),
                    border: Border.all(color: c1.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(icon, color: c1, size: 22),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMostPlayedShelf() {
    final textCol = AuraColors.text(context);
    final subCol = AuraColors.subtext(context);
    final accentCol = AuraColors.accent(context);
    final songs = _mostPlayed.map((e) => e.$1).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Your Top Played', style: TextStyle(color: textCol, fontSize: 18, fontWeight: FontWeight.bold)),
            Text('Top ${songs.length}', style: TextStyle(color: subCol, fontSize: 12)),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 162,
          child: ListView.separated(
            physics: const BouncingScrollPhysics(),
            scrollDirection: Axis.horizontal,
            itemCount: _mostPlayed.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final (s, count) = _mostPlayed[i];
              return InkWell(
                onTap: () => _playSong(s, songs),
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 118,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          children: [
                            s.artworkUrl.isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: s.artworkUrl.replaceAll('500x500', '150x150'),
                                    width: 118,
                                    height: 118,
                                    fit: BoxFit.cover,
                                  )
                                : Container(width: 118, height: 118, color: AuraColors.card(context)),
                            Positioned(
                              left: 6,
                              top: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${count}x',
                                  style: const TextStyle(
                                    color: AuraColors.accentOrange,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        s.trackName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: accentCol, fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        s.artistName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: subCol, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRecentlyPlayedShelf() {
    final textCol = AuraColors.text(context);
    final subCol = AuraColors.subtext(context);
    final accentCol = AuraColors.accent(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Recently Played', style: TextStyle(color: textCol, fontSize: 18, fontWeight: FontWeight.bold)),
            Text('${_recentSongs.length} tracks', style: TextStyle(color: subCol, fontSize: 12)),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 162,
          child: ListView.separated(
            physics: const BouncingScrollPhysics(),
            scrollDirection: Axis.horizontal,
            itemCount: _recentSongs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final s = _recentSongs[i];
              final active = widget.player.currentSong?.trackId == s.trackId;
              return InkWell(
                onTap: () => _playSong(s, _recentSongs),
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 118,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          children: [
                            s.artworkUrl.isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: s.artworkUrl.replaceAll('500x500', '150x150'),
                                    width: 118,
                                    height: 118,
                                    fit: BoxFit.cover,
                                  )
                                : Container(width: 118, height: 118, color: AuraColors.card(context)),
                            if (active)
                              Positioned(
                                right: 6,
                                bottom: 6,
                                child: CircleAvatar(
                                  radius: 13,
                                  backgroundColor: AuraColors.accentOrange,
                                  child: const Icon(Icons.graphic_eq_rounded, color: Colors.black, size: 15),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        s.trackName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: active ? accentCol : textCol,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        s.artistName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: subCol, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildQuickPlayGrid(List<Song> source) {
    final items = source.take(4).toList();
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 3.1,
      ),
      itemBuilder: (_, i) {
        final s = items[i];
        final active = widget.player.currentSong?.trackId == s.trackId;
        return InkWell(
          onTap: () => _playSong(s, source),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: active
                  ? AuraColors.accentOrange.withValues(alpha: 0.18)
                  : AuraColors.card(context).withValues(alpha: 0.9),
              border: Border.all(
                color: active ? AuraColors.accentOrange : AuraColors.border(context),
              ),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(11)),
                  child: s.artworkUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: s.artworkUrl.replaceAll('500x500', '150x150'),
                          width: 48,
                          height: double.infinity,
                          fit: BoxFit.cover,
                        )
                      : Container(width: 48, color: AuraColors.surfaceElevated),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.trackName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? AuraColors.accentOrange : AuraColors.text(context),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMiniPlayer(Song song) {
    final isDark = AuraColors.isDark(context);
    final textCol = AuraColors.text(context);
    final subCol = AuraColors.subtext(context);
    final accentCol = AuraColors.accent(context);
    final miniContent = Container(
      decoration: BoxDecoration(
        color: AuraColors.elevated(context).withValues(alpha: kIsWeb ? 0.96 : (isDark ? 0.80 : 0.92)),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentCol.withValues(alpha: isDark ? 0.35 : 0.45)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: _openFullPlayer,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: song.artworkUrl.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: song.artworkUrl.replaceAll('500x500', '150x150'),
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                          )
                        : Container(width: 44, height: 44, color: AuraColors.card(context)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(song.trackName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: textCol, fontWeight: FontWeight.w700, fontSize: 14)),
                        Text(song.artistName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: subCol, fontSize: 12)),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => _toggleFav(song),
                    icon: Icon(
                      _isFav(song) ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: _isFav(song) ? accentCol : subCol,
                      size: 21,
                    ),
                  ),
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: AuraColors.accentOrange,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      onPressed: widget.player.togglePlayPause,
                      icon: Icon(
                        widget.player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: widget.player.next,
                    icon: Icon(Icons.skip_next_rounded, color: textCol),
                  ),
                ],
              ),
            ),
            ValueListenableBuilder<Duration>(
              valueListenable: widget.player.positionNotifier,
              builder: (_, pos, __) {
                final durMs = widget.player.duration.inMilliseconds.toDouble().clamp(1.0, double.infinity);
                final pct = (pos.inMilliseconds / durMs).clamp(0.0, 1.0);
                return LinearProgressIndicator(
                  value: pct,
                  minHeight: 2.5,
                  color: accentCol,
                  backgroundColor: AuraColors.border(context),
                );
              },
            ),
          ],
        ),
      ),
    );

    return GestureDetector(
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v < -220) {
          HapticFeedback.mediumImpact();
          widget.player.next();
        } else if (v > 220) {
          HapticFeedback.mediumImpact();
          widget.player.previous();
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.10),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: kIsWeb
              ? miniContent
              : BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: miniContent,
                ),
        ),
      ),
    );
  }
}
