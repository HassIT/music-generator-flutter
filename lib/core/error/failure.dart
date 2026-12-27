import 'package:dio/dio.dart';

/// Typed domain failures. All data sources and repositories throw these so
/// the presentation layer never has to know about Dio or platform errors.
sealed class Failure implements Exception {
  const Failure(this.message);

  final String message;

  @override
  String toString() => message;

  /// Maps an arbitrary error to a [Failure], preserving [Failure] instances.
  static Failure from(Object error) {
    if (error is Failure) return error;
    if (error is DioException) return fromDioException(error);
    return UnknownFailure(error.toString());
  }

  static Failure fromDioException(DioException exception) {
    switch (exception.type) {
      case DioExceptionType.cancel:
        return const CancelledFailure('Abgebrochen.');
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const TimeoutFailure('Zeitüberschreitung bei der Verbindung.');
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return const NetworkFailure('Server nicht erreichbar.');
      case DioExceptionType.badResponse:
        final response = exception.response;
        final status = response?.statusCode ?? 0;
        final detail = _extractDetail(response?.data);
        return HttpFailure(status, detail);
      case DioExceptionType.unknown:
        final raw = exception.error?.toString() ?? exception.message ?? '';
        if (raw.toLowerCase().contains('socket')) {
          return const NetworkFailure('Server nicht erreichbar.');
        }
        return NetworkFailure(
          raw.isEmpty ? 'Netzwerkfehler.' : 'Netzwerkfehler: $raw',
        );
    }
  }

  static String? _extractDetail(Object? data) {
    if (data is Map) {
      final detail = data['detail'];
      if (detail is String && detail.trim().isNotEmpty) return detail;
      if (detail != null) return detail.toString();
      final message = data['message'];
      if (message is String && message.trim().isNotEmpty) return message;
    }
    if (data is String && data.trim().isNotEmpty) return data;
    return null;
  }
}

final class NetworkFailure extends Failure {
  const NetworkFailure(super.message);
}

final class TimeoutFailure extends Failure {
  const TimeoutFailure(super.message);
}

final class HttpFailure extends Failure {
  HttpFailure(this.statusCode, String? detail)
    : super(_messageFor(statusCode, detail));

  final int statusCode;

  static String _messageFor(int code, String? detail) {
    if (code == 401) return 'Zugangsschlüssel fehlt oder ist falsch.';
    if (code == 403) return 'Zugriff verweigert.';
    if (code == 404) return detail ?? 'Nicht gefunden.';
    final trimmed = detail?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    return 'Fehler $code';
  }
}

final class ConfigurationFailure extends Failure {
  const ConfigurationFailure(super.message);
}

final class ParseFailure extends Failure {
  const ParseFailure(super.message);
}

final class StorageFailure extends Failure {
  const StorageFailure(super.message);
}

final class AudioFailure extends Failure {
  const AudioFailure(super.message);
}

final class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

final class NotFoundFailure extends Failure {
  const NotFoundFailure(super.message);
}

final class CancelledFailure extends Failure {
  const CancelledFailure(super.message);
}

final class UnknownFailure extends Failure {
  const UnknownFailure(super.message);
}

/// Convenience helper for UI error texts.
String friendlyMessage(Object error) => Failure.from(error).message;
