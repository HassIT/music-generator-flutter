import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_generator/core/error/failure.dart';
import 'package:music_generator/core/network/polling.dart';
import 'package:music_generator/features/generator/domain/entities/generation_status.dart';
import 'package:music_generator/features/generator/domain/entities/music_track.dart';
import 'package:music_generator/features/generator/domain/repositories/music_repository.dart';
import 'package:music_generator/features/generator/domain/usecases/poll_generation.dart';

class _StubRepository implements MusicRepository {
  _StubRepository(this.handler);

  final Future<MusicTrack> Function(String id, int call) handler;
  int _calls = 0;

  @override
  Future<MusicTrack> fetchTrack(String id) {
    _calls++;
    return handler(id, _calls);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MusicTrack _track(String id, GenerationStatus status, {String? message}) {
  return MusicTrack(
    id: id,
    title: id,
    prompt: 'prompt',
    status: status,
    createdAt: DateTime.utc(2026, 1, 1),
    message: message,
  );
}

void main() {
  group('PollingPolicy', () {
    test('exponential backoff is capped at maxDelay', () {
      const policy = PollingPolicy(
        initialDelay: Duration(seconds: 2),
        maxDelay: Duration(seconds: 10),
        backoffFactor: 1.5,
      );
      expect(policy.delayForAttempt(0), const Duration(seconds: 2));
      expect(policy.delayForAttempt(1), const Duration(seconds: 3));
      expect(policy.delayForAttempt(2), const Duration(milliseconds: 4500));
      expect(policy.delayForAttempt(3), const Duration(milliseconds: 6750));
      expect(policy.delayForAttempt(4), const Duration(seconds: 10));
      expect(policy.delayForAttempt(100), const Duration(seconds: 10));
      expect(policy.delayForAttempt(-1), const Duration(seconds: 2));
    });
  });

  group('JobPoller', () {
    test('polls until terminal and records attempts', () async {
      var calls = 0;
      final sleeps = <Duration>[];
      final poller = JobPoller(
        policy: const PollingPolicy(
          initialDelay: Duration(seconds: 1),
          maxDelay: Duration(seconds: 4),
          backoffFactor: 2,
          timeout: Duration(seconds: 60),
        ),
        sleep: (duration) async => sleeps.add(duration),
      );
      final updates = <int>[];

      final outcome = await poller.poll<int>(
        fetch: () async => ++calls,
        isTerminal: (value) => value >= 4,
        cancelToken: CancelToken(),
        onUpdate: updates.add,
      );

      expect(outcome.value, 4);
      expect(outcome.attempts, 4);
      expect(calls, 4);
      expect(sleeps, const [
        Duration(seconds: 1),
        Duration(seconds: 2),
        Duration(seconds: 4),
      ]);
      expect(updates, [1, 2, 3, 4]);
    });

    test('retries transient network errors and succeeds', () async {
      var calls = 0;
      final errors = <Object>[];
      final poller = JobPoller(
        policy: const PollingPolicy(
          initialDelay: Duration(milliseconds: 10),
          maxDelay: Duration(milliseconds: 10),
          backoffFactor: 1,
          timeout: Duration(seconds: 10),
        ),
        sleep: (_) async {},
      );

      final outcome = await poller.poll<String>(
        fetch: () async {
          calls++;
          if (calls < 3) throw const NetworkFailure('offline');
          return 'ok';
        },
        isTerminal: (value) => value == 'ok',
        cancelToken: CancelToken(),
        onError: (error, attempt, nextDelay) {
          errors.add(error);
          expect(attempt, errors.length);
          expect(nextDelay, const Duration(milliseconds: 10));
        },
      );

      expect(outcome.value, 'ok');
      expect(calls, 3);
      expect(errors, hasLength(2));
    });

    test('fails immediately on non-retryable HTTP 401', () async {
      var calls = 0;
      final poller = JobPoller(
        policy: const PollingPolicy(
          timeout: Duration(seconds: 30),
        ),
        sleep: (_) async {},
      );

      await expectLater(
        poller.poll<int>(
          fetch: () async {
            calls++;
            throw HttpFailure(401, null);
          },
          isTerminal: (_) => true,
          cancelToken: CancelToken(),
        ),
        throwsA(
          isA<HttpFailure>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      expect(calls, 1);
    });

    test('stops after maxAttempts with TimeoutFailure', () async {
      var calls = 0;
      final poller = JobPoller(
        policy: const PollingPolicy(
          maxAttempts: 3,
          initialDelay: Duration(milliseconds: 1),
          maxDelay: Duration(milliseconds: 1),
        ),
        sleep: (_) async {},
      );

      await expectLater(
        poller.poll<int>(
          fetch: () async {
            calls++;
            return 0;
          },
          isTerminal: (_) => false,
          cancelToken: CancelToken(),
        ),
        throwsA(isA<TimeoutFailure>()),
      );
      expect(calls, 3);
    });

    test('stops when timeout is reached', () async {
      var now = DateTime.utc(2026, 1, 1);
      final poller = JobPoller(
        policy: const PollingPolicy(
          initialDelay: Duration(seconds: 5),
          maxDelay: Duration(seconds: 5),
          timeout: Duration(seconds: 12),
        ),
        now: () => now,
        sleep: (duration) async {
          now = now.add(duration);
          // Also simulate time spent fetching.
          now = now.add(const Duration(seconds: 8));
        },
      );

      await expectLater(
        poller.poll<int>(
          fetch: () async => 0,
          isTerminal: (_) => false,
          cancelToken: CancelToken(),
        ),
        throwsA(isA<TimeoutFailure>()),
      );
    });

    test('honours cancellation before and during polling', () async {
      final cancelledBefore = CancelToken()..cancel('user');
      final poller = JobPoller(
        policy: const PollingPolicy(timeout: Duration(seconds: 5)),
        sleep: (_) async {},
      );
      var calls = 0;
      await expectLater(
        poller.poll<int>(
          fetch: () async {
            calls++;
            return 0;
          },
          isTerminal: (_) => false,
          cancelToken: cancelledBefore,
        ),
        throwsA(isA<CancelledFailure>()),
      );
      expect(calls, 0);

      final cancelledDuring = CancelToken();
      final poller2 = JobPoller(
        policy: const PollingPolicy(
          initialDelay: Duration(seconds: 1),
          maxDelay: Duration(seconds: 1),
          timeout: Duration(seconds: 10),
        ),
        sleep: (duration) async {
          cancelledDuring.cancel('user');
        },
      );
      await expectLater(
        poller2.poll<int>(
          fetch: () async => 0,
          isTerminal: (_) => false,
          cancelToken: cancelledDuring,
        ),
        throwsA(isA<CancelledFailure>()),
      );
    });

    test('rethrows Failure types other than transient', () async {
      final poller = JobPoller(
        policy: const PollingPolicy(),
        sleep: (_) async {},
      );
      await expectLater(
        poller.poll<int>(
          fetch: () async => throw const ValidationFailure('bad'),
          isTerminal: (_) => true,
          cancelToken: CancelToken(),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('PollGeneration', () {
    test('aggregates multi-variant job statuses until ready', () async {
      var calls = 0;
      final repository = _StubRepository((id, index) async {
        calls++;
        if (calls <= 2) return _track(id, GenerationStatus.processing);
        return _track(id, GenerationStatus.ready);
      });
      final poller = JobPoller(
        policy: const PollingPolicy(
          initialDelay: Duration(milliseconds: 1),
          maxDelay: Duration(milliseconds: 1),
        ),
        sleep: (_) async {},
      );
      final seenStatuses = <GenerationStatus>[];

      final result = await PollGeneration(
        repository: repository,
        poller: poller,
      )(
        trackIds: const ['a', 'b'],
        cancelToken: CancelToken(),
        onUpdate: (_, status) => seenStatuses.add(status),
      );

      expect(result.status, GenerationStatus.ready);
      expect(result.tracks, hasLength(2));
      expect(result.attempts, 2);
      expect(seenStatuses, [GenerationStatus.processing, GenerationStatus.ready]);
      expect(calls, 4);
    });

    test('returns failure message from failed track', () async {
      var calls = 0;
      final repository = _StubRepository((id, index) async {
        calls++;
        return _track(id, GenerationStatus.failed, message: 'GPU warm');
      });
      final poller = JobPoller(
        policy: const PollingPolicy(
          initialDelay: Duration(milliseconds: 1),
          maxDelay: Duration(milliseconds: 1),
        ),
        sleep: (_) async {},
      );

      final result = await PollGeneration(
        repository: repository,
        poller: poller,
      )(trackIds: const ['a'], cancelToken: CancelToken());

      expect(result.status, GenerationStatus.failed);
      expect(result.errorMessage, 'GPU warm');
      expect(calls, 1);
    });

    test('rejects empty track list', () async {
      final repository = _StubRepository((id, _) async => _track(id, GenerationStatus.ready));
      final poller = JobPoller(policy: const PollingPolicy());
      await expectLater(
        PollGeneration(repository: repository, poller: poller)(
          trackIds: const [],
          cancelToken: CancelToken(),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });
}
