import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/song.dart';
import 'music_api.dart';
import 'storage_service.dart';

enum TrackDownloadStatus { idle, downloading, downloaded, failed }

class DownloaderService extends ChangeNotifier {
  final StorageService _storage;
  DownloaderService(this._storage);

  List<DownloadedTrack> downloadedTracks = [];
  final Map<String, TrackDownloadStatus> statusMap = {};
  BatchDownloadState? batchState;
  bool _cancelled = false;

  Future<void> init() async {
    downloadedTracks = await _storage.getDownloads();
    for (final t in downloadedTracks) {
      statusMap[t.song.trackId] = TrackDownloadStatus.downloaded;
    }
    notifyListeners();
  }

  Song resolveOfflineSong(Song song) {
    if (kIsWeb) return song;
    final found = downloadedTracks.where((t) => t.song.trackId == song.trackId).firstOrNull;
    if (found != null && found.localPath.isNotEmpty && File(found.localPath).existsSync()) {
      return song.copyWith(streamUrl: found.localPath);
    }
    return song;
  }

  String _sanitize(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final clipped = cleaned.length > 70 ? cleaned.substring(0, 70) : cleaned;
    return clipped.ifEmpty('AURA_Track');
  }

  Future<Directory?> _getAuraDir({String? subFolder}) async {
    if (kIsWeb) return null;
    Directory base;
    if (Platform.isIOS || Platform.isMacOS) {
      base = await getApplicationDocumentsDirectory();
    } else {
      Directory? dl;
      try {
        dl = await getDownloadsDirectory();
      } catch (_) {}
      base = dl ?? await getApplicationDocumentsDirectory();
    }
    final path = subFolder == null
        ? (Platform.isIOS ? base.path : '${base.path}${Platform.pathSeparator}AURA')
        : (Platform.isIOS
            ? '${base.path}${Platform.pathSeparator}${_sanitize(subFolder)}'
            : '${base.path}${Platform.pathSeparator}AURA${Platform.pathSeparator}${_sanitize(subFolder)}');
    final dir = Directory(path);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<String?> downloadSingle(Song song, {String? subFolder}) async {
    if (kIsWeb) {
      statusMap[song.trackId] = TrackDownloadStatus.failed;
      notifyListeners();
      return null;
    }
    statusMap[song.trackId] = TrackDownloadStatus.downloading;
    notifyListeners();

    try {
      final url = MusicApi.ensure320KbpsUrl(song.streamUrl);
      final res = await http.get(Uri.parse(url), headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
      }).timeout(const Duration(seconds: 45));

      if (res.statusCode != 200) {
        statusMap[song.trackId] = TrackDownloadStatus.failed;
        notifyListeners();
        return null;
      }

      final dir = await _getAuraDir(subFolder: subFolder);
      if (dir == null) return null;
      final fileName = '${_sanitize(song.trackName)} - ${_sanitize(song.artistName)}.mp3';
      final file = File('${dir.path}${Platform.pathSeparator}$fileName');
      await file.writeAsBytes(res.bodyBytes, flush: true);

      final entry = DownloadedTrack(
        song: song,
        fileName: fileName,
        localPath: file.path,
        fileSizeBytes: res.bodyBytes.length,
      );
      downloadedTracks = [
        entry,
        ...downloadedTracks.where((t) => t.song.trackId != song.trackId),
      ];
      await _storage.saveDownloads(downloadedTracks);
      statusMap[song.trackId] = TrackDownloadStatus.downloaded;
      notifyListeners();
      return file.path;
    } catch (_) {
      statusMap[song.trackId] = TrackDownloadStatus.failed;
      notifyListeners();
      return null;
    }
  }

  Future<BatchDownloadState> downloadAllAsZip(List<Song> songs, String title) async {
    if (songs.isEmpty || kIsWeb) {
      final empty = BatchDownloadState(
        title: title,
        total: songs.length,
        completed: 0,
        failed: 0,
        currentSongName: kIsWeb ? 'Use Mobile/Desktop app for local ZIP' : 'No songs',
        isRunning: false,
      );
      batchState = empty;
      notifyListeners();
      return empty;
    }

    _cancelled = false;
    int completed = 0;
    int failed = 0;
    final downloadedFiles = <File>[];

    for (final song in songs) {
      if (_cancelled) break;
      batchState = BatchDownloadState(
        title: title,
        total: songs.length,
        completed: completed,
        failed: failed,
        currentSongName: song.trackName,
        isRunning: true,
      );
      notifyListeners();

      final savedPath = await downloadSingle(song, subFolder: title);
      if (savedPath != null) {
        completed++;
        downloadedFiles.add(File(savedPath));
      } else {
        failed++;
      }
    }

    String? zipName;
    String? zipPath;
    if (!_cancelled && downloadedFiles.isNotEmpty) {
      batchState = BatchDownloadState(
        title: title,
        total: songs.length,
        completed: completed,
        failed: failed,
        currentSongName: 'Creating ZIP archive...',
        isRunning: true,
      );
      notifyListeners();

      final auraRoot = await _getAuraDir();
      if (auraRoot != null) {
        zipName = '${_sanitize(title)}_AURA.zip';
        zipPath = '${auraRoot.path}${Platform.pathSeparator}$zipName';
        final encoder = ZipFileEncoder();
        encoder.create(zipPath);
        for (final f in downloadedFiles) {
          if (f.existsSync()) {
            await encoder.addFile(f);
          }
        }
        encoder.close();
      }
    }

    final finalState = BatchDownloadState(
      title: title,
      total: songs.length,
      completed: completed,
      failed: failed,
      currentSongName: _cancelled ? 'Cancelled' : 'ZIP Ready in Downloads/AURA',
      isRunning: false,
      zipFileName: zipName,
      zipPath: zipPath,
    );
    batchState = finalState;
    notifyListeners();
    return finalState;
  }

  void cancelBatch() {
    _cancelled = true;
  }

  void clearBanner() {
    if (batchState?.isRunning != true) {
      batchState = null;
      notifyListeners();
    }
  }

  Future<void> removeDownload(DownloadedTrack track) async {
    try {
      if (!kIsWeb && track.localPath.isNotEmpty) {
        final f = File(track.localPath);
        if (f.existsSync()) await f.delete();
      }
    } catch (_) {}
    downloadedTracks = downloadedTracks.where((t) => t.song.trackId != track.song.trackId).toList();
    statusMap.remove(track.song.trackId);
    await _storage.saveDownloads(downloadedTracks);
    notifyListeners();
  }

  Future<void> shareFile(String path, String name) async {
    if (kIsWeb) return;
    final file = File(path);
    if (!file.existsSync()) return;
    await Share.shareXFiles(
      [XFile(path)],
      text: 'Shared from AURA: $name',
    );
  }
}

extension _StrEmpty on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
