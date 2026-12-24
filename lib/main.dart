import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'screens/home_shell.dart';
import 'services/aura_audio_handler.dart';
import 'services/downloader_service.dart';
import 'services/player_service.dart';
import 'services/storage_service.dart';
import 'theme/aura_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = StorageService();
  final downloader = DownloaderService(storage);
  await downloader.init();

  AuraAudioHandler? audioHandler;
  if (!kIsWeb) {
    try {
      audioHandler = await AudioService.init(
        builder: () => AuraAudioHandler(),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.aura.music.channel.audio',
          androidNotificationChannelName: 'AURA Playback',
          androidNotificationOngoing: true,
        ),
      );
    } catch (_) {}
  }

  final player = PlayerService(downloader, audioHandler: audioHandler);

  runApp(AuraApp(storage: storage, downloader: downloader, player: player));
}

class AuraApp extends StatelessWidget {
  final StorageService storage;
  final DownloaderService downloader;
  final PlayerService player;

  const AuraApp({
    super.key,
    required this.storage,
    required this.downloader,
    required this.player,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AURA',
      debugShowCheckedModeBanner: false,
      theme: buildAuraTheme(),
      home: HomeShell(
        storage: storage,
        downloader: downloader,
        player: player,
      ),
    );
  }
}
