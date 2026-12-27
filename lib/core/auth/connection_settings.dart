import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';
import '../error/failure.dart';

/// Server address and access token of the Music Generator on the Mac/PC.
class ConnectionSettings {
  const ConnectionSettings({this.serverUrl = '', this.token = ''});

  final String serverUrl;
  final String token;

  String get normalizedServerUrl => AppConfig.normalizeBaseUrl(serverUrl);

  bool get hasServer => normalizedServerUrl.isNotEmpty;

  ConnectionSettings copyWith({String? serverUrl, String? token}) {
    return ConnectionSettings(
      serverUrl: serverUrl ?? this.serverUrl,
      token: token ?? this.token,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ConnectionSettings &&
        other.serverUrl == serverUrl &&
        other.token == token;
  }

  @override
  int get hashCode => Object.hash(serverUrl, token);

  @override
  String toString() =>
      'ConnectionSettings(serverUrl: $serverUrl, token: ${token.isEmpty ? '<empty>' : '<redacted>'})';
}

/// Persistent storage for connection settings.
abstract class SettingsStore {
  Future<ConnectionSettings> load();
  Future<void> save(ConnectionSettings settings);
}

/// Stores server address and access token in platform secure storage.
class SecureSettingsStore implements SettingsStore {
  SecureSettingsStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const String serverKey = 'music_generator.server_url';
  static const String tokenKey = 'music_generator.token';

  final FlutterSecureStorage _storage;

  @override
  Future<ConnectionSettings> load() async {
    try {
      final server = await _storage.read(key: serverKey);
      final token = await _storage.read(key: tokenKey);
      return ConnectionSettings(serverUrl: server ?? '', token: token ?? '');
    } catch (error) {
      throw StorageFailure(
        'Gespeicherte Verbindung konnte nicht gelesen werden: $error',
      );
    }
  }

  @override
  Future<void> save(ConnectionSettings settings) async {
    try {
      await _storage.write(
        key: serverKey,
        value: settings.serverUrl,
      );
      await _storage.write(key: tokenKey, value: settings.token);
    } catch (error) {
      throw StorageFailure(
        'Verbindung konnte nicht gespeichert werden: $error',
      );
    }
  }
}

final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => SecureSettingsStore(),
);
