import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/song.dart';
import '../services/downloader_service.dart';
import '../theme/aura_theme.dart';

class SongTile extends StatelessWidget {
  final Song song;
  final bool isFavorite;
  final bool isPlayingNow;
  final TrackDownloadStatus downloadStatus;
  final VoidCallback onTap;
  final VoidCallback onFavoriteTap;
  final VoidCallback? onDownloadTap;
  final VoidCallback? onAddToPlaylistTap;
  final VoidCallback? onAddToQueueTap;
  final VoidCallback? onRemoveTap;
  final VoidCallback? onShareTap;

  const SongTile({
    super.key,
    required this.song,
    required this.isFavorite,
    required this.onTap,
    required this.onFavoriteTap,
    this.isPlayingNow = false,
    this.downloadStatus = TrackDownloadStatus.idle,
    this.onDownloadTap,
    this.onAddToPlaylistTap,
    this.onAddToQueueTap,
    this.onRemoveTap,
    this.onShareTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AuraColors.isDark(context);
    final primaryText = AuraColors.text(context);
    final secondaryText = AuraColors.subtext(context);
    final accentCol = AuraColors.accent(context);

    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: isPlayingNow
                ? [
                    accentCol.withValues(alpha: isDark ? 0.22 : 0.12),
                    AuraColors.accentAmber.withValues(alpha: isDark ? 0.06 : 0.04),
                    AuraColors.card(context),
                  ]
                : [
                    AuraColors.elevated(context).withValues(alpha: isDark ? 0.72 : 1.0),
                    AuraColors.card(context),
                  ],
          ),
          border: Border.all(
            color: isPlayingNow ? accentCol : AuraColors.border(context),
            width: isPlayingNow ? 1.3 : 1,
          ),
        ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: song.artworkUrl.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: song.artworkUrl.replaceAll('500x500', '150x150'),
                            width: 54,
                            height: 54,
                            memCacheWidth: 160,
                            memCacheHeight: 160,
                            fit: BoxFit.cover,
                            fadeInDuration: const Duration(milliseconds: 120),
                            placeholder: (_, __) => _placeholderArt(),
                            errorWidget: (_, __, ___) => _placeholderArt(),
                          )
                        : _placeholderArt(),
                  ),
                  if (isPlayingNow)
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: Colors.black.withValues(alpha: 0.45),
                      ),
                      child: const Icon(Icons.graphic_eq_rounded, color: AuraColors.accentOrange),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.trackName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isPlayingNow ? accentCol : primaryText,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      song.artistName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: secondaryText, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (onDownloadTap != null)
                IconButton(
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 34, height: 36),
                  onPressed: onDownloadTap,
                  icon: switch (downloadStatus) {
                    TrackDownloadStatus.downloading => const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: AuraColors.accentOrange),
                      ),
                    TrackDownloadStatus.downloaded =>
                      const Icon(Icons.check_circle_rounded, color: AuraColors.accentOrange),
                    TrackDownloadStatus.failed =>
                      const Icon(Icons.error_outline_rounded, color: Color(0xFFFF6B6B)),
                    TrackDownloadStatus.idle =>
                      Icon(Icons.download_rounded, color: primaryText.withValues(alpha: 0.8)),
                  },
                ),
              if (onAddToQueueTap != null)
                IconButton(
                  tooltip: 'Add to Queue',
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 34, height: 36),
                  onPressed: onAddToQueueTap,
                  icon: Icon(Icons.queue_play_next_rounded, color: primaryText.withValues(alpha: 0.8)),
                ),
              if (onAddToPlaylistTap != null)
                IconButton(
                  tooltip: 'Add to Playlist',
                  iconSize: 21,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 34, height: 36),
                  onPressed: onAddToPlaylistTap,
                  icon: Icon(Icons.playlist_add_rounded, color: primaryText.withValues(alpha: 0.8)),
                ),
              if (onShareTap != null)
                IconButton(
                  iconSize: 19,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 34, height: 36),
                  onPressed: onShareTap,
                  icon: const Icon(Icons.share_rounded, color: AuraColors.accentOrange),
                ),
              if (onRemoveTap != null)
                IconButton(
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 34, height: 36),
                  onPressed: onRemoveTap,
                  icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF7A7A)),
                ),
              IconButton(
                iconSize: 20,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 34, height: 36),
                onPressed: onFavoriteTap,
                icon: Icon(
                  isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  color: isFavorite ? accentCol : primaryText.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _placeholderArt() {
    return Container(
      width: 54,
      height: 54,
      color: AuraColors.surfaceElevated,
      child: const Icon(Icons.music_note_rounded, color: AuraColors.accentOrange),
    );
  }
}
