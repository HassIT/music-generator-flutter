import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../error/failure.dart';
import '../network/dio_client.dart';
import 'connection_settings.dart';

/// Loads, saves and tests the connection to the Music Generator backend.
class ConnectionController extends AsyncNotifier<ConnectionSettings> {
  @override
  Future<ConnectionSettings> build() async {
    final config = ref.watch(appConfigProvider);
    final store = ref.watch(settingsStoreProvider);

    var stored = const ConnectionSettings();
    try {
      stored = await store.load();
    } catch (_) {
      // Corrupted/unavailable secure storage must not block the app.
    }

    final server = stored.serverUrl.trim().isNotEmpty
        ? stored.serverUrl
        : config.defaultBaseUrl;
    final token = stored.token.trim().isNotEmpty
        ? stored.token
        : config.defaultToken;
    return ConnectionSettings(serverUrl: server, token: token);
  }

  Future<void> save({required String serverUrl, required String token}) async {
    final normalized = AppConfig.normalizeBaseUrl(serverUrl);
    final next = ConnectionSettings(
      serverUrl: normalized,
      token: token.trim(),
    );
    await ref.read(settingsStoreProvider).save(next);
    if (!ref.mounted) return;
    state = AsyncData(next);
  }

  /// Tests address and token. Returns `null` on success, otherwise a
  /// human-readable error message.
  Future<String?> test({
    required String serverUrl,
    required String token,
  }) async {
    final normalized = AppConfig.normalizeBaseUrl(serverUrl);
    if (normalized.isEmpty) {
      return 'Keine gültige Serveradresse eingetragen.';
    }

    final dio = DioClient.create(
      baseUrl: normalized,
      token: token,
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 10),
    );
    try {
      await dio.get<dynamic>('/api/folders');
      return null;
    } on DioException catch (error) {
      return Failure.fromDioException(error).message;
    } catch (error) {
      return Failure.from(error).message;
    } finally {
      dio.close(force: true);
    }
  }
}

final connectionControllerProvider =
    AsyncNotifierProvider<ConnectionController, ConnectionSettings>(
      ConnectionController.new,
    );
