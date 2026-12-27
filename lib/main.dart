import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/providers.dart';
import 'core/storage/key_value_store.dart';
import 'features/player/data/audio_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Hive.initFlutter();
  final box = await Hive.openBox<String>('music_generator');

  final audioHandler = await AudioService.init<MusicAudioHandler>(
    builder: () => MusicAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'de.alphatester.music_generator.playback',
      androidNotificationChannelName: 'Music Generator Wiedergabe',
      androidNotificationOngoing: true,
    ),
  );

  runApp(
    ProviderScope(
      overrides: [
        keyValueStoreProvider.overrideWithValue(HiveKeyValueStore(box)),
        audioHandlerProvider.overrideWithValue(audioHandler),
      ],
      child: const MusicGeneratorApp(),
    ),
  );
}
