import 'package:dio/dio.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/network/polling.dart';
import '../entities/generation_status.dart';
import '../entities/music_track.dart';
import '../repositories/music_repository.dart';

/// Aggregated result of polling one or more generation jobs.
class GenerationPollResult {
  const GenerationPollResult({
    required this.status,
    required this.tracks,
    this.errorMessage,
    this.attempts = 0,
  });

  final GenerationStatus status;
  final List<MusicTrack> tracks;
  final String? errorMessage;
  final int attempts;
}

/// Polls `GET /api/songs/{id}` for every job id until the aggregated status
/// is terminal, using [JobPoller] for backoff, timeout, cancellation and
/// retry of transient network errors.
class PollGeneration {
  const PollGeneration({required this.repository, required this.poller});

  final MusicRepository repository;
  final JobPoller poller;

  Future<GenerationPollResult> call({
    required List<String> trackIds,
    required CancelToken cancelToken,
    void Function(List<MusicTrack> tracks, GenerationStatus status)? onUpdate,
  }) async {
    if (trackIds.isEmpty) {
      throw const ValidationFailure('Keine Aufträge zum Abfragen.');
    }

    Future<GenerationPollResult> fetch() async {
      final tracks = await Future.wait(
        trackIds.map(repository.fetchTrack),
      );
      final status = GenerationStatus.aggregate(
        tracks.map((track) => track.status),
      );
      String? errorMessage;
      if (status == GenerationStatus.failed) {
        for (final track in tracks) {
          if (track.status == GenerationStatus.failed) {
            final message = track.message?.trim();
            errorMessage = (message == null || message.isEmpty)
                ? 'Erzeugung fehlgeschlagen.'
                : message;
            break;
          }
        }
      }
      return GenerationPollResult(
        status: status,
        tracks: tracks,
        errorMessage: errorMessage,
      );
    }

    final outcome = await poller.poll<GenerationPollResult>(
      fetch: fetch,
      isTerminal: (result) => result.status.isTerminal,
      cancelToken: cancelToken,
      onUpdate: (result) => onUpdate?.call(result.tracks, result.status),
    );

    return GenerationPollResult(
      status: outcome.value.status,
      tracks: outcome.value.tracks,
      errorMessage: outcome.value.errorMessage,
      attempts: outcome.attempts,
    );
  }
}
