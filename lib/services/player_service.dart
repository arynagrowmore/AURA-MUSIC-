import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import '../models/song.dart';
import 'downloader_service.dart';
import 'music_api.dart';

enum AuraRepeatMode { off, all, one }

class PlayerService extends ChangeNotifier {
  final AudioPlayer _audio = AudioPlayer();
  final DownloaderService _downloader;

  List<Song> queue = [];
  Song? currentSong;
  bool isPlaying = false;
  bool isShuffle = false;
  AuraRepeatMode repeatMode = AuraRepeatMode.off;

  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  int sleepRemainingSec = 0;
  Timer? _sleepTimer;

  PlayerService(this._downloader) {
    _audio.onPlayerStateChanged.listen((state) {
      isPlaying = state == PlayerState.playing;
      notifyListeners();
    });
    _audio.onPositionChanged.listen((pos) {
      position = pos;
      notifyListeners();
    });
    _audio.onDurationChanged.listen((dur) {
      duration = dur;
      notifyListeners();
    });
    _audio.onPlayerComplete.listen((_) => _handleTrackComplete());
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
    position = Duration.zero;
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
    _audio.dispose();
    super.dispose();
  }
}
