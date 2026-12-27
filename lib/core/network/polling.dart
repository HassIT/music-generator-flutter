import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';

import '../error/failure.dart';

/// Exponential backoff policy for polling jobs.
class PollingPolicy {
  const PollingPolicy({
    this.initialDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(seconds: 15),
    this.backoffFactor = 1.6,
    this.timeout = const Duration(minutes: 30),
    this.maxAttempts = 0,
  }) : assert(backoffFactor >= 1),
       assert(maxAttempts >= 0);

  final Duration initialDelay;
  final Duration maxDelay;
  final double backoffFactor;
  final Duration timeout;

  /// Maximum number of fetch attempts; `0` means unlimited.
  final int maxAttempts;

  /// Delay after the 0-based [attempt] index. Capped at [maxDelay].
  Duration delayForAttempt(int attempt) {
    final safeAttempt = attempt < 0 ? 0 : attempt;
    final factor = math.pow(backoffFactor, safeAttempt).toDouble();
    final rawMicros = initialDelay.inMicroseconds * factor;
    if (rawMicros.isNaN || rawMicros.isInfinite) return maxDelay;
    final capped = math.min(rawMicros, maxDelay.inMicroseconds.toDouble());
    return Duration(microseconds: capped.round());
  }
}

/// Result of a successful poll loop.
class PollOutcome<T> {
  const PollOutcome({required this.value, required this.attempts});

  final T value;
  final int attempts;
}

typedef PollClock = DateTime Function();
typedef PollSleep = Future<void> Function(Duration duration);

/// Reusable polling loop with exponential backoff, timeout, cancellation and
/// retry of transient errors.
class JobPoller {
  JobPoller({
    required this.policy,
    PollClock? now,
    PollSleep? sleep,
    bool Function(Object error)? shouldRetry,
  }) : _now = now ?? DateTime.now,
       // ignore: prefer_initializing_formals
       _sleep = sleep,
       _shouldRetry = shouldRetry ?? retryTransientFailures;

  final PollingPolicy policy;
  final PollClock _now;
  final PollSleep? _sleep;
  final bool Function(Object error) _shouldRetry;

  /// Retries transient failures; authentication, validation, configuration
  /// and not-found errors fail immediately.
  static bool retryTransientFailures(Object error) {
    if (error is CancelledFailure) return false;
    if (error is NetworkFailure || error is TimeoutFailure) return true;
    if (error is HttpFailure) {
      return error.statusCode >= 500 ||
          error.statusCode == 429 ||
          error.statusCode == 408;
    }
    if (error is UnknownFailure) return true;
    return false;
  }

  /// Polls [fetch] until [isTerminal] returns true.
  ///
  /// [onUpdate] receives every non-terminal and terminal poll result.
  /// [onError] receives transient errors together with the attempt number
  /// (1-based) and the delay before the next attempt.
  ///
  /// Throws [CancelledFailure] when [cancelToken] is cancelled,
  /// [TimeoutFailure] when the timeout or [PollingPolicy.maxAttempts] is
  /// exceeded, or the original error when it is not retryable.
  Future<PollOutcome<T>> poll<T>({
    required Future<T> Function() fetch,
    required bool Function(T value) isTerminal,
    required CancelToken cancelToken,
    void Function(T value)? onUpdate,
    void Function(Object error, int attempt, Duration nextDelay)? onError,
  }) async {
    final startedAt = _now();
    var attempts = 0;
    Object? lastError;

    while (true) {
      _throwIfCancelled(cancelToken);
      attempts++;

      try {
        final value = await fetch();
        _throwIfCancelled(cancelToken);
        onUpdate?.call(value);
        if (isTerminal(value)) {
          return PollOutcome(value: value, attempts: attempts);
        }
        lastError = null;
      } catch (error) {
        if (error is CancelledFailure ||
            (error is DioException && error.type == DioExceptionType.cancel) ||
            (error is Failure && error is CancelledFailure)) {
          throw const CancelledFailure('Abgebrochen.');
        }
        if (!_shouldRetry(error)) {
          if (error is Failure) rethrow;
          throw Failure.from(error);
        }
        lastError = error;
      }

      if (policy.maxAttempts > 0 && attempts >= policy.maxAttempts) {
        throw TimeoutFailure(
          _withLastError(
            'Zeitüberschreitung beim Warten auf die Erzeugung '
            '(nach $attempts Versuchen).',
            lastError,
          ),
        );
      }

      final elapsed = _now().difference(startedAt);
      if (elapsed >= policy.timeout) {
        throw TimeoutFailure(
          _withLastError(
            'Zeitüberschreitung beim Warten auf die Erzeugung.',
            lastError,
          ),
        );
      }

      final nextDelay = policy.delayForAttempt(attempts - 1);
      final error = lastError;
      if (error != null) {
        onError?.call(error, attempts, nextDelay);
      }

      final remaining = policy.timeout - elapsed;
      final effectiveDelay = nextDelay > remaining ? remaining : nextDelay;
      await _sleepFor(effectiveDelay, cancelToken);
    }
  }

  String _withLastError(String message, Object? lastError) {
    if (lastError == null) return message;
    return '$message Letzter Fehler: ${Failure.from(lastError).message}';
  }

  void _throwIfCancelled(CancelToken cancelToken) {
    if (cancelToken.isCancelled) {
      throw const CancelledFailure('Abgebrochen.');
    }
  }

  Future<void> _sleepFor(Duration duration, CancelToken cancelToken) async {
    _throwIfCancelled(cancelToken);
    if (duration <= Duration.zero) return;

    final injected = _sleep;
    if (injected != null) {
      await injected(duration);
      _throwIfCancelled(cancelToken);
      return;
    }

    const slice = Duration(milliseconds: 100);
    var remaining = duration;
    while (remaining > Duration.zero) {
      _throwIfCancelled(cancelToken);
      final step = remaining > slice ? slice : remaining;
      await Future<void>.delayed(step);
      _throwIfCancelled(cancelToken);
      remaining -= step;
    }
  }
}
