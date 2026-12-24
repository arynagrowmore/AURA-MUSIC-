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
  final isDark = await storage.getIsDarkMode();
  final themeNotifier = ValueNotifier<ThemeMode>(isDark ? ThemeMode.dark : ThemeMode.light);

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

  runApp(AuraApp(
    storage: storage,
    downloader: downloader,
    player: player,
    themeNotifier: themeNotifier,
  ));
}

class AuraApp extends StatelessWidget {
  final StorageService storage;
  final DownloaderService downloader;
  final PlayerService player;
  final ValueNotifier<ThemeMode> themeNotifier;

  const AuraApp({
    super.key,
    required this.storage,
    required this.downloader,
    required this.player,
    required this.themeNotifier,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, mode, __) {
        return MaterialApp(
          title: 'AURA',
          debugShowCheckedModeBanner: false,
          theme: buildAuraLightTheme(),
          darkTheme: buildAuraTheme(),
          themeMode: mode,
          home: HomeShell(
            storage: storage,
            downloader: downloader,
            player: player,
            themeNotifier: themeNotifier,
          ),
        );
      },
    );
  }
}
