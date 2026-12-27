import 'dart:js_interop';

@JS('AuraMediaBridge.updateMetadata')
external void _jsUpdateMetadata(JSString title, JSString artist, JSString artwork);

@JS('AuraMediaBridge.updatePlayback')
external void _jsUpdatePlayback(JSBoolean isPlaying, JSNumber posSec, JSNumber durSec);

@JS('AuraMediaBridge.preloadNext')
external void _jsPreloadNext(JSString url);

@JS('window.open')
external void _jsWindowOpen(JSString url, JSString target);

@JS('AuraMediaBridge.setEqualizer')
external void _jsSetEqualizer(JSNumber b0, JSNumber b1, JSNumber b2, JSNumber b3, JSNumber b4);

@JS('__auraOnPlay')
external set _onPlay(JSFunction? fn);

@JS('__auraOnPause')
external set _onPause(JSFunction? fn);

@JS('__auraOnNext')
external set _onNext(JSFunction? fn);

@JS('__auraOnPrev')
external set _onPrev(JSFunction? fn);

@JS('__auraOnSeek')
external set _onSeek(JSFunction? fn);

void initWebMediaSession({
  required void Function() onPlay,
  required void Function() onPause,
  required void Function() onNext,
  required void Function() onPrev,
  required void Function(double seconds) onSeek,
}) {
  try {
    _onPlay = (() => onPlay()).toJS;
    _onPause = (() => onPause()).toJS;
    _onNext = (() => onNext()).toJS;
    _onPrev = (() => onPrev()).toJS;
    _onSeek = ((JSNumber sec) => onSeek(sec.toDartDouble)).toJS;
  } catch (_) {}
}

void updateWebMediaMetadata(String title, String artist, String artworkUrl) {
  try {
    _jsUpdateMetadata(title.toJS, artist.toJS, artworkUrl.toJS);
  } catch (_) {}
}

void updateWebMediaPlayback(bool isPlaying, double positionSec, double durationSec) {
  try {
    _jsUpdatePlayback(isPlaying.toJS, positionSec.toJS, durationSec.toJS);
  } catch (_) {}
}

void preloadWebNextTrack(String url) {
  try {
    _jsPreloadNext(url.toJS);
  } catch (_) {}
}

void openExternalUrl(String url) {
  try {
    _jsWindowOpen(url.toJS, '_blank'.toJS);
  } catch (_) {}
}

void applyWebEqualizer(double b0, double b1, double b2, double b3, double b4) {
  try {
    _jsSetEqualizer(b0.toJS, b1.toJS, b2.toJS, b3.toJS, b4.toJS);
  } catch (_) {}
}
