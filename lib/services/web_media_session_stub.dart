void initWebMediaSession({
  required void Function() onPlay,
  required void Function() onPause,
  required void Function() onNext,
  required void Function() onPrev,
  required void Function(double seconds) onSeek,
}) {}

void updateWebMediaMetadata(String title, String artist, String artworkUrl) {}

void updateWebMediaPlayback(bool isPlaying, double positionSec, double durationSec) {}

void preloadWebNextTrack(String url) {}

void openExternalUrl(String url) {}

void applyWebEqualizer(double b0, double b1, double b2, double b3, double b4) {}
