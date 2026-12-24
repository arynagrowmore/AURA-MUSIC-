class Song {
  final String trackId;
  final String trackName;
  final String artistName;
  final String artworkUrl;
  final String streamUrl;

  const Song({
    required this.trackId,
    required this.trackName,
    required this.artistName,
    required this.artworkUrl,
    required this.streamUrl,
  });

  factory Song.fromJson(Map<String, dynamic> json) => Song(
        trackId: json['trackId']?.toString() ?? '',
        trackName: json['trackName']?.toString() ?? 'Unknown Song',
        artistName: json['artistName']?.toString() ?? 'Unknown Artist',
        artworkUrl: json['artworkUrl']?.toString() ?? '',
        streamUrl: json['streamUrl']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'trackId': trackId,
        'trackName': trackName,
        'artistName': artistName,
        'artworkUrl': artworkUrl,
        'streamUrl': streamUrl,
      };

  Song copyWith({String? streamUrl, String? artistName}) => Song(
        trackId: trackId,
        trackName: trackName,
        artistName: artistName ?? this.artistName,
        artworkUrl: artworkUrl,
        streamUrl: streamUrl ?? this.streamUrl,
      );
}

class Playlist {
  final String id;
  final String name;
  final String description;
  final List<Song> songs;
  final int createdAt;

  const Playlist({
    required this.id,
    required this.name,
    this.description = '',
    this.songs = const [],
    required this.createdAt,
  });

  factory Playlist.fromJson(Map<String, dynamic> json) => Playlist(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Playlist',
        description: json['description']?.toString() ?? '',
        songs: (json['songs'] as List<dynamic>? ?? [])
            .map((e) => Song.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'songs': songs.map((s) => s.toJson()).toList(),
        'createdAt': createdAt,
      };

  Playlist copyWith({
    String? name,
    String? description,
    List<Song>? songs,
  }) =>
      Playlist(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        songs: songs ?? this.songs,
        createdAt: createdAt,
      );
}

class DownloadedTrack {
  final Song song;
  final String fileName;
  final String localPath;
  final int fileSizeBytes;

  const DownloadedTrack({
    required this.song,
    required this.fileName,
    required this.localPath,
    this.fileSizeBytes = 0,
  });

  factory DownloadedTrack.fromJson(Map<String, dynamic> json) => DownloadedTrack(
        song: Song.fromJson(Map<String, dynamic>.from(json['song'])),
        fileName: json['fileName']?.toString() ?? 'track.mp3',
        localPath: json['localPath']?.toString() ?? '',
        fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'song': song.toJson(),
        'fileName': fileName,
        'localPath': localPath,
        'fileSizeBytes': fileSizeBytes,
      };
}

class SearchCollection {
  final String id;
  final String title;
  final String subtitle;
  final String imageUrl;
  final bool isPlaylist;

  const SearchCollection({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.isPlaylist,
  });
}

class BatchDownloadState {
  final String title;
  final int total;
  final int completed;
  final int failed;
  final String currentSongName;
  final bool isRunning;
  final String? zipFileName;
  final String? zipPath;

  const BatchDownloadState({
    required this.title,
    required this.total,
    required this.completed,
    required this.failed,
    required this.currentSongName,
    required this.isRunning,
    this.zipFileName,
    this.zipPath,
  });
}
