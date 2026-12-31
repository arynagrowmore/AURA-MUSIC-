import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:audio_session/audio_session.dart' as audio_sess;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/song.dart';
import 'aura_audio_handler.dart';
import 'downloader_service.dart';
import 'music_api.dart';
import 'web_media_session_stub.dart' if (dart.library.js_interop) 'web_media_session_web.dart';

enum AuraRepeatMode { off, all, one }

class PlayerService extends ChangeNotifier {
  final AudioPlayer _audio = AudioPlayer();
  final DownloaderService _downloader;
  final AuraAudioHandler? audioHandler;

  List<Song> queue = [];
  Song? currentSong;
  bool isPlaying = false;
  bool isShuffle = false;
  bool isRadioEnabled = true;
  double playbackRate = 1.0;
  String eqPreset = 'Flat';
  bool bassBoost = false;
  List<double> eqBands = [0, 0, 0, 0, 0];
  AuraRepeatMode repeatMode = AuraRepeatMode.off;

  static const Map<String, List<double>> eqPresets = {
    'Flat': [0, 0, 0, 0, 0],
    'Bass Boost': [8, 5, 0, 1, 2],
    'Pop': [-1, 3, 5, 3, -1],
    'Rock': [5, 3, -1, 3, 5],
    'Club': [4, 2, 4, 2, 1],
    'Vocal': [-2, 0, 5, 4, 1],
  };

  void setEqPreset(String preset) {
    eqPreset = preset;
    eqBands = List<double>.from(eqPresets[preset] ?? [0, 0, 0, 0, 0]);
    bassBoost = preset == 'Bass Boost';
    _applyEq();
    notifyListeners();
  }

  void setEqBand(int index, double db) {
    if (index < 0 || index >= 5) return;
    eqBands[index] = db.clamp(-12.0, 12.0);
    eqPreset = 'Custom';
    _applyEq();
    notifyListeners();
  }

  void toggleBassBoost() {
    bassBoost = !bassBoost;
    if (bassBoost) {
      eqBands[0] = (eqBands[0] + 6).clamp(-12.0, 12.0);
      eqBands[1] = (eqBands[1] + 3).clamp(-12.0, 12.0);
      eqPreset = 'Bass Boost';
    } else {
      setEqPreset('Flat');
      return;
    }
    _applyEq();
    notifyListeners();
  }

  static const _eqChannel = MethodChannel('com.aura.music/eq');

  void _setNativeWakeLock(bool hold) {
    if (kIsWeb || !Platform.isAndroid) return;
    _eqChannel.invokeMethod('setWakeLock', {'hold': hold}).catchError((_) {});
  }

  void _applyEq() {
    if (kIsWeb) {
      applyWebEqualizer(eqBands[0], eqBands[1], eqBands[2], eqBands[3], eqBands[4]);
    } else if (Platform.isAndroid) {
      _eqChannel.invokeMethod('setEq', {
        'bands': eqBands,
        'bassBoost': bassBoost,
      }).catchError((_) {});
    }
  }

  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> durationNotifier = ValueNotifier(Duration.zero);

  Duration get position => positionNotifier.value;
  Duration get duration => durationNotifier.value;

  int sleepRemainingSec = 0;
  Timer? _sleepTimer;
  bool _isTransitioning = false;
  bool _isHandlingComplete = false;
  int _consecutiveErrors = 0;
  int _playSeq = 0;
  bool _wasPlayingBeforeCall = false;
  bool _hasLoadedSource = false;
  void Function(Song song, int positionMs)? onPersistLastPlayed;
  DateTime _lastSavedTime = DateTime.fromMillisecondsSinceEpoch(0);
  StreamSubscription<audio_sess.AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _becomingNoisySub;

  PlayerService(this._downloader, {this.audioHandler}) {
    _configureAudioSession();
    _audio.setReleaseMode(ReleaseMode.stop);
    audioHandler?.onPlayCallback = () async {
      if (!_hasLoadedSource && currentSong != null) {
        await togglePlayPause();
      } else {
        await _audio.resume();
      }
    };
    audioHandler?.onPauseCallback = () async => await _audio.pause();
    audioHandler?.onNextCallback = () async => await next();
    audioHandler?.onPreviousCallback = () async => await previous();
    audioHandler?.onSeekCallback = (pos) async => await seekTo(pos);

    if (kIsWeb) {
      initWebMediaSession(
        onPlay: () {
          if (!_hasLoadedSource && currentSong != null) {
            togglePlayPause();
          } else {
            _audio.resume();
          }
        },
        onPause: () => _audio.pause(),
        onNext: () => next(),
        onPrev: () => previous(),
        onSeek: (sec) => seekTo(Duration(milliseconds: (sec * 1000).round())),
      );
    }

    _audio.onPlayerStateChanged.listen((state) {
      final playing = state == PlayerState.playing;
      if (!playing && (_isTransitioning || _isHandlingComplete)) {
        // Keep foreground service & Web MediaSession alive during track switches
        return;
      }
      if (isPlaying != playing) {
        isPlaying = playing;
        _setNativeWakeLock(isPlaying);
        audioHandler?.updatePlayback(isPlaying: isPlaying, position: position, duration: duration);
        if (kIsWeb) {
          updateWebMediaPlayback(
            isPlaying,
            position.inMilliseconds / 1000.0,
            duration.inMilliseconds / 1000.0,
          );
        }
        notifyListeners();
      }
      if (state == PlayerState.completed && !_isTransitioning && !_isHandlingComplete) {
        _handleTrackComplete();
      }
    });
    _audio.onPositionChanged.listen((pos) {
      positionNotifier.value = pos;
      final curr = currentSong;
      if (curr != null && isPlaying) {
        final now = DateTime.now();
        if (now.difference(_lastSavedTime).inSeconds >= 3) {
          _lastSavedTime = now;
          onPersistLastPlayed?.call(curr, pos.inMilliseconds);
        }
      }
    });
    _audio.onDurationChanged.listen((dur) {
      durationNotifier.value = dur;
      audioHandler?.updatePlayback(isPlaying: isPlaying, position: position, duration: dur);
      if (kIsWeb) {
        updateWebMediaPlayback(isPlaying, position.inMilliseconds / 1000.0, dur.inMilliseconds / 1000.0);
      }
    });
    _audio.onPlayerComplete.listen((_) => _handleTrackComplete());
  }

  Future<void> _configureAudioSession() async {
    try {
      if (!kIsWeb) {
        final session = await audio_sess.AudioSession.instance;
        await session.configure(const audio_sess.AudioSessionConfiguration.music());
        _interruptionSub = session.interruptionEventStream.listen((event) async {
          if (event.begin) {
            if (isPlaying) {
              _wasPlayingBeforeCall = true;
              await _audio.pause();
            }
          } else {
            if (_wasPlayingBeforeCall &&
                (event.type == audio_sess.AudioInterruptionType.pause ||
                    event.type == audio_sess.AudioInterruptionType.unknown)) {
              _wasPlayingBeforeCall = false;
              await _audio.resume();
            }
          }
        });
        _becomingNoisySub = session.becomingNoisyEventStream.listen((_) async {
          if (isPlaying) await _audio.pause();
        });
      }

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

  void restoreLastPlayed(Song song, int positionMs, {List<Song> playlist = const []}) {
    if (currentSong != null) return;
    final resolvedSong = _downloader.resolveOfflineSong(song);
    currentSong = resolvedSong;
    queue = playlist.isNotEmpty
        ? playlist.map((s) => _downloader.resolveOfflineSong(s)).toList()
        : [resolvedSong];
    isPlaying = false;
    _hasLoadedSource = false;
    positionNotifier.value = Duration(milliseconds: positionMs.clamp(0, 36000000));
    audioHandler?.updateNowPlaying(resolvedSong, Duration.zero);
    if (kIsWeb) {
      updateWebMediaMetadata(resolvedSong.trackName, resolvedSong.artistName, resolvedSong.artworkUrl);
      updateWebMediaPlayback(false, positionNotifier.value.inMilliseconds / 1000.0, 0);
    }
    notifyListeners();
  }

  Future<void> play(
    Song song, {
    List<Song> playlist = const [],
    bool forceRestart = false,
    Duration? startAt,
  }) async {
    final resolvedList = playlist.isNotEmpty
        ? playlist.map((s) => _downloader.resolveOfflineSong(s)).toList()
        : [_downloader.resolveOfflineSong(song)];
    final resolvedSong = _downloader.resolveOfflineSong(song);

    queue = resolvedList;

    final isMidTrack = duration > Duration.zero && position < (duration - const Duration(seconds: 2));
    if (!forceRestart &&
        _hasLoadedSource &&
        currentSong?.trackId == resolvedSong.trackId &&
        !isPlaying &&
        position > Duration.zero &&
        isMidTrack) {
      await _audio.resume();
      return;
    }

    final seq = ++_playSeq;
    _isTransitioning = true;
    _wasPlayingBeforeCall = false;
    _hasLoadedSource = true;
    currentSong = resolvedSong;
    final initialPos = startAt ?? Duration.zero;
    positionNotifier.value = initialPos;
    durationNotifier.value = Duration.zero;
    isPlaying = true;
    notifyListeners();

    _setNativeWakeLock(true);
    onPersistLastPlayed?.call(resolvedSong, initialPos.inMilliseconds);
    audioHandler?.updateNowPlaying(resolvedSong, Duration.zero);
    audioHandler?.updatePlayback(
      isPlaying: true,
      position: initialPos,
      duration: Duration.zero,
      isBuffering: true,
    );
    if (kIsWeb) {
      updateWebMediaMetadata(resolvedSong.trackName, resolvedSong.artistName, resolvedSong.artworkUrl);
      updateWebMediaPlayback(true, initialPos.inMilliseconds / 1000.0, 0);
    }

    try {
      final src = resolvedSong.streamUrl;
      if (!kIsWeb && !src.startsWith('http') && File(src).existsSync()) {
        await _audio.play(DeviceFileSource(src), position: startAt);
      } else {
        await _audio.play(UrlSource(MusicApi.ensure320KbpsUrl(src)), position: startAt);
      }
      if (playbackRate != 1.0) {
        await _audio.setPlaybackRate(playbackRate);
      }
      if (eqPreset != 'Flat' || bassBoost) {
        _applyEq();
      }
      _consecutiveErrors = 0;
      if (isRadioEnabled && repeatMode != AuraRepeatMode.one) {
        final currIdx = queue.indexWhere((s) => s.trackId == resolvedSong.trackId);
        if (currIdx < 0 || currIdx >= queue.length - 1) {
          unawaited(_prefetchRadioAndPreload(resolvedSong));
        }
      }
      if (kIsWeb && queue.length > 1) {
        final idx = queue.indexWhere((s) => s.trackId == resolvedSong.trackId);
        final nextIdx = (idx >= 0 && idx + 1 < queue.length) ? idx + 1 : 0;
        if (nextIdx != idx) {
          preloadWebNextTrack(MusicApi.ensure320KbpsUrl(queue[nextIdx].streamUrl));
        }
      }
    } catch (_) {
      if (seq == _playSeq) {
        _isTransitioning = false;
        _consecutiveErrors++;
        if (_consecutiveErrors < 3 && (queue.length > 1 || isRadioEnabled)) {
          await next();
          return;
        }
        isPlaying = false;
        notifyListeners();
      }
    } finally {
      if (seq == _playSeq) {
        _isTransitioning = false;
      }
    }
  }

  Future<void> togglePlayPause() async {
    if (isPlaying) {
      _wasPlayingBeforeCall = false;
      await _audio.pause();
      final curr = currentSong;
      if (curr != null) {
        onPersistLastPlayed?.call(curr, position.inMilliseconds);
      }
    } else if (!_hasLoadedSource && currentSong != null) {
      await play(
        currentSong!,
        playlist: queue,
        forceRestart: true,
        startAt: position > Duration.zero ? position : null,
      );
    } else {
      await _audio.resume();
    }
  }

  Future<void> seekTo(Duration target) async {
    await _audio.seek(target);
    positionNotifier.value = target;
    audioHandler?.updatePlayback(isPlaying: isPlaying, position: target, duration: duration);
    if (kIsWeb) {
      updateWebMediaPlayback(isPlaying, target.inMilliseconds / 1000.0, duration.inMilliseconds / 1000.0);
    }
  }

  Future<void> seekBySeconds(int seconds) async {
    final maxMs = duration.inMilliseconds;
    final nextMs = (position.inMilliseconds + seconds * 1000).clamp(0, maxMs > 0 ? maxMs : 999999999);
    await seekTo(Duration(milliseconds: nextMs));
  }

  Future<void> _prefetchRadioAndPreload(Song seed) async {
    final added = await _appendRadioSongs(seed);
    if (added && kIsWeb && queue.length > 1 && currentSong?.trackId == seed.trackId) {
      final idx = queue.indexWhere((s) => s.trackId == seed.trackId);
      if (idx >= 0 && idx + 1 < queue.length) {
        preloadWebNextTrack(MusicApi.ensure320KbpsUrl(queue[idx + 1].streamUrl));
      }
    }
  }

  Future<void> next() async {
    if (queue.isEmpty) return;
    if (isShuffle && queue.length > 1) {
      final currIdx = queue.indexWhere((s) => s.trackId == currentSong?.trackId);
      int idx = Random().nextInt(queue.length);
      if (idx == currIdx) idx = (idx + 1) % queue.length;
      await play(queue[idx], playlist: queue, forceRestart: true);
      return;
    }
    final currIdx = queue.indexWhere((s) => s.trackId == currentSong?.trackId);
    if (currIdx >= 0 && currIdx < queue.length - 1) {
      await play(queue[currIdx + 1], playlist: queue, forceRestart: true);
    } else if (isRadioEnabled && currentSong != null) {
      final added = await _appendRadioSongs(currentSong!);
      if (added) {
        final nextIdx = queue.indexWhere((s) => s.trackId == currentSong?.trackId) + 1;
        if (nextIdx > 0 && nextIdx < queue.length) {
          await play(queue[nextIdx], playlist: queue, forceRestart: true);
          return;
        }
      }
      await play(queue.first, playlist: queue, forceRestart: true);
    } else if (repeatMode == AuraRepeatMode.all && queue.length > 1) {
      await play(queue.first, playlist: queue, forceRestart: true);
    } else {
      await play(queue.first, playlist: queue, forceRestart: true);
    }
  }

  Future<bool> _appendRadioSongs(Song seed) async {
    try {
      final primaryArtist = seed.artistName.split(',').first.trim();
      final query = primaryArtist.isNotEmpty && primaryArtist != 'Unknown Artist'
          ? primaryArtist
          : seed.trackName;
      final similar = await MusicApi.searchSongs(query, limit: 15);
      final existing = queue.map((s) => s.trackId).toSet();
      final fresh = similar.where((s) => !existing.contains(s.trackId)).take(8).toList();
      if (fresh.isEmpty) return false;
      queue = [...queue, ...fresh];
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> setPlaybackRate(double rate) async {
    playbackRate = rate;
    try {
      await _audio.setPlaybackRate(rate);
    } catch (_) {}
    notifyListeners();
  }

  void toggleRadio() {
    isRadioEnabled = !isRadioEnabled;
    notifyListeners();
  }

  Future<void> previous() async {
    if (queue.isEmpty) return;
    final currIdx = queue.indexWhere((s) => s.trackId == currentSong?.trackId);
    if (currIdx > 0) {
      await play(queue[currIdx - 1], playlist: queue, forceRestart: true);
    } else {
      await play(queue.last, playlist: queue, forceRestart: true);
    }
  }

  Future<void> _handleTrackComplete() async {
    if (_isTransitioning || _isHandlingComplete) return;
    _isHandlingComplete = true;
    try {
      if (repeatMode == AuraRepeatMode.one && currentSong != null) {
        await play(currentSong!, playlist: queue, forceRestart: true);
      } else if (isShuffle && queue.length > 1) {
        await next();
      } else if (isRadioEnabled && currentSong != null) {
        await next();
      } else if (repeatMode == AuraRepeatMode.all) {
        await next();
      } else {
        final currIdx = queue.indexWhere((s) => s.trackId == currentSong?.trackId);
        if (currIdx >= 0 && currIdx < queue.length - 1) {
          await play(queue[currIdx + 1], playlist: queue, forceRestart: true);
        } else {
          isPlaying = false;
          notifyListeners();
        }
      }
    } finally {
      _isHandlingComplete = false;
    }
  }

  void addToQueue(Song song, {bool playNext = false}) {
    final resolved = _downloader.resolveOfflineSong(song);
    if (currentSong == null) {
      play(resolved, playlist: [resolved], forceRestart: true);
      return;
    }
    if (queue.isEmpty) {
      queue = [currentSong!, resolved];
      notifyListeners();
      return;
    }
    final currId = currentSong?.trackId;
    if (resolved.trackId != currId) {
      queue.removeWhere((s) => s.trackId == resolved.trackId);
    }
    if (playNext) {
      final currIdx = queue.indexWhere((s) => s.trackId == currId);
      final insertIdx = currIdx >= 0 ? (currIdx + 1).clamp(0, queue.length) : queue.length;
      queue.insert(insertIdx, resolved);
    } else {
      queue.add(resolved);
    }
    notifyListeners();
  }

  void removeFromQueueAt(int index) {
    if (index < 0 || index >= queue.length) return;
    if (queue[index].trackId == currentSong?.trackId) return;
    queue.removeAt(index);
    notifyListeners();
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
    _interruptionSub?.cancel();
    _becomingNoisySub?.cancel();
    positionNotifier.dispose();
    durationNotifier.dispose();
    _audio.dispose();
    super.dispose();
  }
}
