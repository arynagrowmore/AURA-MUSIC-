import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import '../models/song.dart';
import 'aura_audio_handler.dart';
import 'downloader_service.dart';
import 'music_api.dart';

enum AuraRepeatMode { off, all, one }

class PlayerService extends ChangeNotifier {
  final AudioPlayer _audio = AudioPlayer();
  final DownloaderService _downloader;
  final AuraAudioHandler? audioHandler;

  List<Song> queue = [];
  Song? currentSong;
  bool isPlaying = false;
  bool isShuffle = false;
  AuraRepeatMode repeatMode = AuraRepeatMode.off;

  // Separate ValueNotifiers so position ticks don't rebuild the whole song list!
  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> durationNotifier = ValueNotifier(Duration.zero);

  Duration get position => positionNotifier.value;
  Duration get duration => durationNotifier.value;

  int sleepRemainingSec = 0;
  Timer? _sleepTimer;

  PlayerService(this._downloader, {this.audioHandler}) {
    _configureAudioSession();
    audioHandler?.onPlayCallback = () async => await _audio.resume();
    audioHandler?.onPauseCallback = () async => await _audio.pause();
    audioHandler?.onNextCallback = () async => await next();
    audioHandler?.onPreviousCallback = () async => await previous();
    audioHandler?.onSeekCallback = (pos) async => await seekTo(pos);

    _audio.onPlayerStateChanged.listen((state) {
      final playing = state == PlayerState.playing;
      if (isPlaying != playing) {
        isPlaying = playing;
        audioHandler?.updatePlayback(isPlaying: isPlaying, position: position, duration: duration);
        notifyListeners();
      }
    });
    _audio.onPositionChanged.listen((pos) {
      positionNotifier.value = pos;
    });
    _audio.onDurationChanged.listen((dur) {
      durationNotifier.value = dur;
      audioHandler?.updatePlayback(isPlaying: isPlaying, position: position, duration: dur);
    });
    _audio.onPlayerComplete.listen((_) => _handleTrackComplete());
  }

  Future<void> _configureAudioSession() async {
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {
              AVAudioSessionOptions.allowBluetooth,
              AVAudioSessionOptions.allowAirPlay,
            },
          ),
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: true,
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.gain,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> play(Song song, {List<Song> playlist = const []}) async {
    final resolvedList = playlist.isNotEmpty
        ? playlist.map((s) => _downloader.resolveOfflineSong(s)).toList()
        : [_downloader.resolveOfflineSong(song)];
    final resolvedSong = _downloader.resolveOfflineSong(song);

    queue = resolvedList;
    if (currentSong?.trackId == resolvedSong.trackId && !isPlaying && position > Duration.zero) {
      await _audio.resume();
      return;
    }

    currentSong = resolvedSong;
    positionNotifier.value = Duration.zero;
    audioHandler?.updateNowPlaying(resolvedSong, duration);
    audioHandler?.updatePlayback(isPlaying: true, position: Duration.zero, duration: duration);
    notifyListeners();

    final src = resolvedSong.streamUrl;
    if (!kIsWeb && !src.startsWith('http') && File(src).existsSync()) {
      await _audio.play(DeviceFileSource(src));
    } else {
      await _audio.play(UrlSource(MusicApi.ensure320KbpsUrl(src)));
    }
  }

  Future<void> togglePlayPause() async {
    if (isPlaying) {
      await _audio.pause();
    } else {
      await _audio.resume();
    }
  }

  Future<void> seekTo(Duration target) async {
    await _audio.seek(target);
    positionNotifier.value = target;
    audioHandler?.updatePlayback(isPlaying: isPlaying, position: target, duration: duration);
  }

  Future<void> seekBySeconds(int seconds) async {
    final maxMs = duration.inMilliseconds;
    final nextMs = (position.inMilliseconds + seconds * 1000).clamp(0, maxMs > 0 ? maxMs : 999999999);
    await seekTo(Duration(milliseconds: nextMs));
  }

  Future<void> next() async {
    if (queue.isEmpty) return;
    if (isShuffle && queue.length > 1) {
      final idx = Random().nextInt(queue.length);
      await play(queue[idx], playlist: queue);
      return;
    }
    final currIdx = queue.indexWhere((s) => s.trackId == currentSong?.trackId);
    if (currIdx >= 0 && currIdx < queue.length - 1) {
      await play(queue[currIdx + 1], playlist: queue);
    } else {
      await play(queue.first, playlist: queue);
    }
  }

  Future<void> previous() async {
    if (queue.isEmpty) return;
    final currIdx = queue.indexWhere((s) => s.trackId == currentSong?.trackId);
    if (currIdx > 0) {
      await play(queue[currIdx - 1], playlist: queue);
    } else {
      await play(queue.last, playlist: queue);
    }
  }

  Future<void> _handleTrackComplete() async {
    if (repeatMode == AuraRepeatMode.one && currentSong != null) {
      await play(currentSong!, playlist: queue);
    } else if (repeatMode == AuraRepeatMode.all || isShuffle) {
      await next();
    } else {
      final currIdx = queue.indexWhere((s) => s.trackId == currentSong?.trackId);
      if (currIdx >= 0 && currIdx < queue.length - 1) {
        await play(queue[currIdx + 1], playlist: queue);
      } else {
        isPlaying = false;
        notifyListeners();
      }
    }
  }

  void toggleShuffle() {
    isShuffle = !isShuffle;
    notifyListeners();
  }

  void cycleRepeat() {
    repeatMode = switch (repeatMode) {
      AuraRepeatMode.off => AuraRepeatMode.all,
      AuraRepeatMode.all => AuraRepeatMode.one,
      AuraRepeatMode.one => AuraRepeatMode.off,
    };
    notifyListeners();
  }

  void setSleepTimer(int minutes) {
    _sleepTimer?.cancel();
    if (minutes <= 0) {
      sleepRemainingSec = 0;
      notifyListeners();
      return;
    }
    sleepRemainingSec = minutes * 60;
    notifyListeners();
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (sleepRemainingSec <= 1) {
        t.cancel();
        sleepRemainingSec = 0;
        _audio.pause();
        notifyListeners();
      } else {
        sleepRemainingSec--;
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    positionNotifier.dispose();
    durationNotifier.dispose();
    _audio.dispose();
    super.dispose();
  }
}
