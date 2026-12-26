import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../models/song.dart';
import '../services/downloader_service.dart';
import '../services/music_api.dart';
import '../services/player_service.dart';
import '../theme/aura_theme.dart';

class FullPlayerSheet extends StatefulWidget {
  final PlayerService player;
  final DownloaderService downloader;
  final bool Function(Song) isFavorite;
  final void Function(Song) onToggleFavorite;
  final void Function(Song) onAddToPlaylist;

  const FullPlayerSheet({
    super.key,
    required this.player,
    required this.downloader,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onAddToPlaylist,
  });

  @override
  State<FullPlayerSheet> createState() => _FullPlayerSheetState();
}

class _FullPlayerSheetState extends State<FullPlayerSheet> {
  bool _showLyrics = false;
  String? _lyrics;
  bool _loadingLyrics = false;
  String? _lyricsSongId;

  Future<void> _loadLyricsFor(Song song) async {
    setState(() {
      _loadingLyrics = true;
      _lyricsSongId = song.trackId;
      _lyrics = null;
    });
    final text = await MusicApi.getLyrics(
      song.trackId,
      trackName: song.trackName,
      artistName: song.artistName,
    );
    if (mounted && _lyricsSongId == song.trackId) {
      setState(() {
        _lyrics = text;
        _loadingLyrics = false;
      });
    }
  }

  Future<void> _toggleLyrics(Song song) async {
    setState(() => _showLyrics = !_showLyrics);
    if (_showLyrics && _lyricsSongId != song.trackId) {
      await _loadLyricsFor(song);
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.player, widget.downloader]),
      builder: (context, _) {
        final song = widget.player.currentSong;
        if (song == null) return const SizedBox.shrink();

        if (_showLyrics && !_loadingLyrics && _lyricsSongId != song.trackId) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _showLyrics && _lyricsSongId != song.trackId) {
              _loadLyricsFor(song);
            }
          });
        }

        final dlStatus = widget.downloader.statusMap[song.trackId] ?? TrackDownloadStatus.idle;
        final fav = widget.isFavorite(song);

        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (song.artworkUrl.isNotEmpty)
                Positioned.fill(
                  child: CachedNetworkImage(
                    imageUrl: song.artworkUrl,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Container(color: AuraColors.bgDeep),
                  ),
                ),
              Positioned.fill(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 52, sigmaY: 52),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AuraColors.bgDeep.withValues(alpha: 0.68),
                          AuraColors.bgDeep.withValues(alpha: 0.88),
                          AuraColors.bgDeep.withValues(alpha: 0.98),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                      child: Column(
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 10),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.28),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: IconButton.styleFrom(backgroundColor: AuraColors.surfaceCard),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 28),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: AuraColors.accentOrange.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AuraColors.accentOrange.withValues(alpha: 0.45)),
                            ),
                            child: const Text(
                              'AURA • MADE BY ARYAN PATEL',
                              style: TextStyle(
                                color: AuraColors.accentOrange,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  const rates = [0.85, 1.0, 1.25, 1.5];
                                  final curIdx = rates.indexOf(widget.player.playbackRate);
                                  final nextRate = rates[(curIdx + 1) % rates.length];
                                  widget.player.setPlaybackRate(nextRate);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: widget.player.playbackRate != 1.0
                                        ? AuraColors.accentOrange.withValues(alpha: 0.22)
                                        : AuraColors.surfaceCard,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: widget.player.playbackRate != 1.0
                                          ? AuraColors.accentOrange
                                          : Colors.transparent,
                                    ),
                                  ),
                                  child: Text(
                                    widget.player.playbackRate == 0.85
                                        ? 'Lo-Fi'
                                        : '${widget.player.playbackRate}x',
                                    style: TextStyle(
                                      color: widget.player.playbackRate != 1.0
                                          ? AuraColors.accentOrange
                                          : Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                onPressed: () => _showSleepDialog(context),
                                style: IconButton.styleFrom(
                                  backgroundColor: widget.player.sleepRemainingSec > 0
                                      ? AuraColors.accentOrange.withValues(alpha: 0.2)
                                      : AuraColors.surfaceCard,
                                ),
                                icon: Icon(
                                  Icons.bedtime_rounded,
                                  color: widget.player.sleepRemainingSec > 0 ? AuraColors.accentOrange : Colors.white,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                onPressed: () => Share.share(
                                  'Listening to ${song.trackName} by ${song.artistName} on AURA',
                                ),
                                style: IconButton.styleFrom(backgroundColor: AuraColors.surfaceCard),
                                icon: const Icon(Icons.share_rounded, color: Colors.white, size: 20),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 280),
                          child: _showLyrics
                              ? Container(
                                  key: const ValueKey('lyrics'),
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: AuraColors.surfaceCard.withValues(alpha: 0.94),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(color: AuraColors.accentOrange.withValues(alpha: 0.4)),
                                  ),
                                  child: _loadingLyrics
                                      ? const Center(child: CircularProgressIndicator(color: AuraColors.accentOrange))
                                      : SingleChildScrollView(
                                          child: Column(
                                            children: [
                                              const Text(
                                                'LYRICS',
                                                style: TextStyle(
                                                  color: AuraColors.accentOrange,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  letterSpacing: 1.4,
                                                ),
                                              ),
                                              const SizedBox(height: 12),
                                              Text(
                                                _lyrics ?? 'Lyrics not available.',
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.6),
                                              ),
                                            ],
                                          ),
                                        ),
                                )
                              : Stack(
                                  key: const ValueKey('art'),
                                  alignment: Alignment.center,
                                  children: [
                                    Container(
                                      width: 280,
                                      height: 280,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: RadialGradient(
                                          colors: [
                                            AuraColors.accentOrange
                                                .withValues(alpha: widget.player.isPlaying ? 0.42 : 0.18),
                                            Colors.transparent,
                                          ],
                                        ),
                                      ),
                                    ),
                                    AspectRatio(
                                      aspectRatio: 1,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(26),
                                          border: Border.all(
                                            color: widget.player.isPlaying
                                                ? AuraColors.accentOrange
                                                : AuraColors.glassBorder,
                                            width: 1.5,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AuraColors.accentOrange.withValues(alpha: 0.25),
                                              blurRadius: 28,
                                            ),
                                          ],
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(24),
                                          child: song.artworkUrl.isNotEmpty
                                              ? CachedNetworkImage(
                                                  imageUrl: song.artworkUrl,
                                                  fit: BoxFit.cover,
                                                  fadeInDuration: const Duration(milliseconds: 150),
                                                )
                                              : Container(
                                                  color: AuraColors.surfaceElevated,
                                                  child: const Icon(
                                                    Icons.music_note_rounded,
                                                    color: AuraColors.accentOrange,
                                                    size: 72,
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  song.trackName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  song.artistName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AuraColors.textSecondary, fontSize: 14),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => widget.onToggleFavorite(song),
                            icon: Icon(
                              fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              color: fav ? AuraColors.accentOrange : Colors.white,
                              size: 28,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _actionPill(
                            icon: Icons.lyrics_rounded,
                            label: 'Lyrics',
                            active: _showLyrics,
                            onTap: () => _toggleLyrics(song),
                          ),
                          const SizedBox(width: 8),
                          _actionPill(
                            icon: Icons.playlist_add_rounded,
                            label: 'Playlist',
                            onTap: () => widget.onAddToPlaylist(song),
                          ),
                          const SizedBox(width: 8),
                          _actionPill(
                            icon: Icons.queue_music_rounded,
                            label: 'Queue (${widget.player.queue.length})',
                            onTap: () => _showQueueSheet(context),
                          ),
                          const SizedBox(width: 8),
                          _actionPill(
                            icon: dlStatus == TrackDownloadStatus.downloaded
                                ? Icons.check_circle_rounded
                                : Icons.download_rounded,
                            label: dlStatus == TrackDownloadStatus.downloaded
                                ? 'Saved'
                                : dlStatus == TrackDownloadStatus.downloading
                                    ? 'Saving...'
                                    : 'Save',
                            active: dlStatus == TrackDownloadStatus.downloaded,
                            onTap: () => widget.downloader.downloadSingle(song),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ValueListenableBuilder<Duration>(
                        valueListenable: widget.player.positionNotifier,
                        builder: (context, pos, _) {
                          final dur = widget.player.duration;
                          final durMs = dur.inMilliseconds.toDouble().clamp(1.0, double.infinity);
                          final sliderVal = (pos.inMilliseconds / durMs).clamp(0.0, 1.0);
                          return Column(
                            children: [
                              SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: AuraColors.accentOrange,
                                  inactiveTrackColor: Colors.white24,
                                  thumbColor: Colors.white,
                                ),
                                child: Slider(
                                  value: sliderVal,
                                  onChanged: (v) {
                                    widget.player.seekTo(Duration(milliseconds: (v * durMs).round()));
                                  },
                                ),
                              ),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(_fmt(pos),
                                      style: const TextStyle(color: AuraColors.textSecondary, fontSize: 12)),
                                  Text(_fmt(dur),
                                      style: const TextStyle(color: AuraColors.textSecondary, fontSize: 12)),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            onPressed: widget.player.toggleShuffle,
                            icon: Icon(
                              Icons.shuffle_rounded,
                              color: widget.player.isShuffle ? AuraColors.accentOrange : AuraColors.textSecondary,
                            ),
                          ),
                          IconButton(
                            iconSize: 32,
                            onPressed: widget.player.previous,
                            icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
                          ),
                          IconButton(
                            iconSize: 28,
                            onPressed: () => widget.player.seekBySeconds(-10),
                            icon: const Icon(Icons.replay_10_rounded, color: Colors.white70),
                          ),
                          Container(
                            width: 68,
                            height: 68,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(colors: [AuraColors.accentOrange, AuraColors.accentAmber]),
                            ),
                            child: IconButton(
                              iconSize: 36,
                              onPressed: widget.player.togglePlayPause,
                              icon: Icon(
                                widget.player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: Colors.black,
                              ),
                            ),
                          ),
                          IconButton(
                            iconSize: 28,
                            onPressed: () => widget.player.seekBySeconds(10),
                            icon: const Icon(Icons.forward_10_rounded, color: Colors.white70),
                          ),
                          IconButton(
                            iconSize: 32,
                            onPressed: widget.player.next,
                            icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                          ),
                          IconButton(
                            onPressed: widget.player.cycleRepeat,
                            icon: Icon(
                              widget.player.repeatMode == AuraRepeatMode.one
                                  ? Icons.repeat_one_rounded
                                  : Icons.repeat_rounded,
                              color: widget.player.repeatMode != AuraRepeatMode.off
                                  ? AuraColors.accentOrange
                                  : AuraColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _actionPill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? AuraColors.accentOrange.withValues(alpha: 0.18) : AuraColors.surfaceCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active ? AuraColors.accentOrange : AuraColors.glassBorder,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: active ? AuraColors.accentOrange : Colors.white),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: active ? AuraColors.accentOrange : Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showQueueSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AuraColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ListenableBuilder(
        listenable: widget.player,
        builder: (ctx, _) {
          final q = widget.player.queue;
          final currId = widget.player.currentSong?.trackId;
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Up Next Queue (${q.length})',
                          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                      FilterChip(
                        label: Text(
                          widget.player.isRadioEnabled ? 'Smart Radio ON' : 'Radio OFF',
                          style: TextStyle(
                            color: widget.player.isRadioEnabled ? Colors.black : Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        selected: widget.player.isRadioEnabled,
                        selectedColor: AuraColors.accentOrange,
                        backgroundColor: AuraColors.surfaceElevated,
                        onSelected: (_) => widget.player.toggleRadio(),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: q.length,
                    itemBuilder: (_, i) {
                      final s = q[i];
                      final isCurr = s.trackId == currId;
                      return ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: s.artworkUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: s.artworkUrl.replaceAll('500x500', '150x150'),
                                  width: 44,
                                  height: 44,
                                  fit: BoxFit.cover,
                                )
                              : Container(width: 44, height: 44, color: AuraColors.surfaceElevated),
                        ),
                        title: Text(
                          s.trackName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isCurr ? AuraColors.accentOrange : Colors.white,
                            fontWeight: isCurr ? FontWeight.bold : FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          s.artistName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AuraColors.textSecondary, fontSize: 12),
                        ),
                        trailing: isCurr
                            ? const Icon(Icons.graphic_eq_rounded, color: AuraColors.accentOrange)
                            : IconButton(
                                icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 18),
                                onPressed: () => widget.player.removeFromQueueAt(i),
                              ),
                        onTap: () {
                          widget.player.play(s, playlist: q, forceRestart: true);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showSleepDialog(BuildContext context) {
    final opts = [(0, 'Off'), (15, '15 Minutes'), (30, '30 Minutes'), (45, '45 Minutes'), (60, '60 Minutes')];
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AuraColors.surfaceCard,
        title: const Text('Sleep Timer', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: opts
              .map(
                (o) => ListTile(
                  title: Text(o.$2, style: const TextStyle(color: Colors.white)),
                  onTap: () {
                    widget.player.setSleepTimer(o.$1);
                    Navigator.pop(context);
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}
