import 'package:flutter_test/flutter_test.dart';
import 'package:aura_music/models/song.dart';
import 'package:aura_music/services/music_api.dart';

void main() {
  test('Song serialization and 320kbps URL upgrade', () {
    const song = Song(
      trackId: '123',
      trackName: 'Kesariya',
      artistName: 'Arijit Singh',
      artworkUrl: 'https://example.com/art.jpg',
      streamUrl: 'http://aac.saavncdn.com/123_96.mp4',
    );
    final restored = Song.fromJson(song.toJson());
    expect(restored.trackId, '123');
    expect(restored.trackName, 'Kesariya');
    expect(
      MusicApi.ensure320KbpsUrl(restored.streamUrl),
      'https://aac.saavncdn.com/123_320.mp4',
    );
  });
}
