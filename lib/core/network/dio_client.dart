import 'package:dio/dio.dart';

import '../config/app_config.dart';

/// Builds configured Dio clients. Headers mirror the iOS `APIClient`:
/// `X-Lang` is always sent and `Authorization: Bearer <token>` only when a
/// non-empty token is configured.
class DioClient {
  const DioClient._();

  static const String defaultLanguage = 'de';

  static Map<String, String> headers({
    required String token,
    String language = defaultLanguage,
  }) {
    final result = <String, String>{
      'Accept': 'application/json',
      'X-Lang': language,
    };
    final trimmed = token.trim();
    if (trimmed.isNotEmpty) {
      result['Authorization'] = 'Bearer $trimmed';
    }
    return result;
  }

  static Dio create({
    required String baseUrl,
    required String token,
    Duration connectTimeout = const Duration(seconds: 8),
    Duration receiveTimeout = const Duration(seconds: 20),
    Duration sendTimeout = const Duration(seconds: 20),
    String language = defaultLanguage,
    HttpClientAdapter? adapter,
  }) {
    final normalized = AppConfig.normalizeBaseUrl(baseUrl);
    final dio = Dio(
      BaseOptions(
        baseUrl: normalized,
        connectTimeout: connectTimeout,
        receiveTimeout: receiveTimeout,
        sendTimeout: sendTimeout,
        headers: headers(token: token, language: language),
        responseType: ResponseType.json,
      ),
    );
    if (adapter != null) {
      dio.httpClientAdapter = adapter;
    }
    return dio;
  }
}
