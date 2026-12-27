import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Compile-time configuration for the Music Generator app.
///
/// Secrets and server addresses must never be hard-coded in source. They are
/// injected via `--dart-define` (or entered at runtime in the connection
/// screen and stored in secure storage):
///
/// ```sh
/// flutter run \
///   --dart-define=API_BASE_URL=http://mein-mac.local:8766 \
///   --dart-define=API_TOKEN=...
/// ```
///
/// Set `USE_FAKE_REPOSITORY=true` to run the complete UI against the
/// deterministic in-memory [FakeMusicRepository] (demo / UI development).
class AppConfig {
  const AppConfig({
    this.defaultBaseUrl = '',
    this.defaultToken = '',
    this.useFakeRepository = false,
    this.requestTimeout = const Duration(seconds: 20),
    this.connectTimeout = const Duration(seconds: 8),
    this.pollInitialDelay = const Duration(seconds: 2),
    this.pollMaxDelay = const Duration(seconds: 15),
    this.pollBackoffFactor = 1.6,
    this.pollTimeout = const Duration(minutes: 30),
    this.pollMaxAttempts = 0,
  });

  factory AppConfig.fromEnvironment() {
    const baseUrl = String.fromEnvironment('API_BASE_URL');
    const token = String.fromEnvironment('API_TOKEN');
    const fake = bool.fromEnvironment('USE_FAKE_REPOSITORY');

    const pollInitialMs = int.fromEnvironment(
      'POLL_INITIAL_DELAY_MS',
      defaultValue: 2000,
    );
    const pollMaxMs = int.fromEnvironment(
      'POLL_MAX_DELAY_MS',
      defaultValue: 15000,
    );
    const pollTimeoutMinutes = int.fromEnvironment(
      'POLL_TIMEOUT_MINUTES',
      defaultValue: 30,
    );
    const pollMaxAttempts = int.fromEnvironment(
      'POLL_MAX_ATTEMPTS',
      defaultValue: 0,
    );

    return AppConfig(
      defaultBaseUrl: baseUrl,
      defaultToken: token,
      useFakeRepository: fake,
      pollInitialDelay: Duration(milliseconds: pollInitialMs),
      pollMaxDelay: Duration(milliseconds: pollMaxMs),
      pollTimeout: Duration(minutes: pollTimeoutMinutes),
      pollMaxAttempts: pollMaxAttempts,
    );
  }

  /// Default server address from `--dart-define=API_BASE_URL` (may be empty).
  final String defaultBaseUrl;

  /// Optional development token from `--dart-define=API_TOKEN`.
  ///
  /// Prefer entering the token in the connection screen at runtime: it is
  /// then stored in the platform secure storage instead of the process
  /// environment.
  final String defaultToken;

  /// When true the app uses the in-memory fake repository.
  final bool useFakeRepository;

  final Duration requestTimeout;
  final Duration connectTimeout;

  /// Polling policy for generation jobs (exponential backoff).
  final Duration pollInitialDelay;
  final Duration pollMaxDelay;
  final double pollBackoffFactor;
  final Duration pollTimeout;

  /// Maximum number of polling attempts; `0` means unlimited (bounded by
  /// [pollTimeout]).
  final int pollMaxAttempts;

  /// Normalises a user-entered server address:
  /// * trims whitespace,
  /// * adds `http://` when no scheme is given (except `https://` and `http://`),
  /// * strips trailing slashes.
  static String normalizeBaseUrl(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return '';
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'http://$value';
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return '';
    return value;
  }
}

/// Application configuration. Override in tests or entry points if needed.
final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());
