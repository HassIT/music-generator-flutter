import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../features/generator/data/datasources/music_remote_data_source.dart';
import '../features/generator/data/repositories/fake_music_repository.dart';
import '../features/generator/data/repositories/remote_music_repository.dart';
import '../features/generator/domain/repositories/music_repository.dart';
import '../features/library/data/local_library_store.dart';
import '../features/player/data/audio_handler.dart';
import 'auth/connection_controller.dart';
import 'auth/connection_settings.dart';
import 'config/app_config.dart';
import 'network/dio_client.dart';
import 'storage/key_value_store.dart';

/// Local metadata store (JSON strings in Hive CE).
final localLibraryStoreProvider = Provider<LocalLibraryStore>(
  (ref) => LocalLibraryStore(ref.watch(keyValueStoreProvider)),
);

/// In-memory repository used for demo mode and tests.
final fakeMusicRepositoryProvider = Provider<FakeMusicRepository>(
  (ref) => FakeMusicRepository(),
);

/// The active repository: fake in demo mode, otherwise remote.
///
/// Rebuilds when the connection settings change so a saved address/token is
/// picked up immediately.
final musicRepositoryProvider = Provider<MusicRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.useFakeRepository) {
    return ref.watch(fakeMusicRepositoryProvider);
  }

  final settings =
      ref.watch(connectionControllerProvider).value ??
      const ConnectionSettings();
  final server = settings.serverUrl.trim().isNotEmpty
      ? settings.serverUrl
      : config.defaultBaseUrl;
  final token = settings.token.trim().isNotEmpty
      ? settings.token
      : config.defaultToken;
  final baseUrl = AppConfig.normalizeBaseUrl(server);

  final dio = DioClient.create(
    baseUrl: baseUrl,
    token: token,
    connectTimeout: config.connectTimeout,
    receiveTimeout: config.requestTimeout,
    sendTimeout: config.requestTimeout,
  );

  final repository = RemoteMusicRepository(
    remote: MusicRemoteDataSource(dio: dio),
    localStore: ref.watch(localLibraryStoreProvider),
    baseUrl: baseUrl,
    streamHeaders: DioClient.headers(token: token),
    documentsDirectory: getApplicationDocumentsDirectory,
    temporaryDirectory: getTemporaryDirectory,
  );

  ref.onDispose(dio.close);
  return repository;
});

/// Platform audio handler (`audio_service` + `just_audio`). Must be
/// overridden in `main()` after `AudioService.init`.
final audioHandlerProvider = Provider<MusicAudioHandler>((ref) {
  throw UnimplementedError(
    'audioHandlerProvider must be overridden in main() with the '
    'AudioService handler.',
  );
});
