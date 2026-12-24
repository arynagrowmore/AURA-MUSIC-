import 'package:flutter/material.dart';
import 'screens/home_shell.dart';
import 'services/downloader_service.dart';
import 'services/player_service.dart';
import 'services/storage_service.dart';
import 'theme/aura_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = StorageService();
  final downloader = DownloaderService(storage);
  await downloader.init();
  final player = PlayerService(downloader);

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
