import 'package:audio_service/audio_service.dart';
import '../models/song.dart';

class AuraAudioHandler extends BaseAudioHandler with SeekHandler {
  Future<void> Function()? onPlayCallback;
  Future<void> Function()? onPauseCallback;
  Future<void> Function()? onNextCallback;
  Future<void> Function()? onPreviousCallback;
  Future<void> Function(Duration)? onSeekCallback;

  void updateNowPlaying(Song song, Duration duration) {
    mediaItem.add(
      MediaItem(
        id: song.trackId,
        title: song.trackName,
        artist: song.artistName,
        artUri: song.artworkUrl.isNotEmpty ? Uri.tryParse(song.artworkUrl) : null,
        duration: duration > Duration.zero ? duration : null,
      ),
    );
  }

  void updatePlayback({
    required bool isPlaying,
    required Duration position,
    Duration? duration,
    bool isBuffering = false,
  }) {
    final currentItem = mediaItem.value;
    if (currentItem != null && duration != null && duration > Duration.zero && currentItem.duration != duration) {
      mediaItem.add(currentItem.copyWith(duration: duration));
    }
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          isPlaying ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: isBuffering ? AudioProcessingState.buffering : AudioProcessingState.ready,
        playing: isPlaying,
        updatePosition: position,
      ),
    );
  }

  @override
  Future<void> play() async => await onPlayCallback?.call();

  @override
  Future<void> pause() async => await onPauseCallback?.call();

  @override
  Future<void> skipToNext() async => await onNextCallback?.call();

  @override
  Future<void> skipToPrevious() async => await onPreviousCallback?.call();

  @override
  Future<void> seek(Duration position) async => await onSeekCallback?.call(position);
}
