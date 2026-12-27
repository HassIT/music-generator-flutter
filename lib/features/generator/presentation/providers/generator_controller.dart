import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/network/polling.dart';
import '../../../../core/providers.dart';
import '../../domain/entities/generation_status.dart';
import '../../domain/entities/music_track.dart';
import '../../domain/repositories/music_repository.dart';
import '../../domain/usecases/generate_music.dart';
import '../../domain/usecases/poll_generation.dart';
import '../dice.dart';
import 'generator_state.dart';

/// Drives the generator form, submits jobs and polls their status with
/// exponential backoff, timeout, cancel and retry support.
class GeneratorController extends Notifier<GeneratorState> {
  CancelToken? _cancelToken;

  @override
  GeneratorState build() {
    ref.onDispose(() {
      _cancelToken?.cancel('disposed');
    });
    return const GeneratorState();
  }

  void updateForm(GeneratorFormState Function(GeneratorFormState current) update) {
    state = state.copyWith(form: update(state.form));
  }

  void setTitle(String value) =>
      updateForm((form) => form.copyWith(title: value));

  void setPrompt(String value) =>
      updateForm((form) => form.copyWith(prompt: value));

  void setStyle(String value) =>
      updateForm((form) => form.copyWith(style: value));

  void setLyrics(String value) =>
      updateForm((form) => form.copyWith(lyrics: value));

  void setInstrumental(bool value) =>
      updateForm((form) => form.copyWith(instrumental: value));

  void setVocalLanguage(String value) =>
      updateForm((form) => form.copyWith(vocalLanguage: value));

  void setDuration(double value) =>
      updateForm((form) => form.copyWith(duration: value));

  void setBpm(double value) =>
      updateForm((form) => form.copyWith(bpm: value));

  void setInferenceSteps(int value) =>
      updateForm((form) => form.copyWith(inferenceSteps: value));

  void setLmTemperature(double value) =>
      updateForm((form) => form.copyWith(lmTemperature: value));

  void setVariants(int value) =>
      updateForm((form) => form.copyWith(variants: value));

  void setFolderId(String? value) =>
      updateForm((form) => form.copyWith(folderId: value));

  void clearKeyscaleAndTimeSignature() => updateForm(
    (form) => form.copyWith(keyscale: '', timesignature: ''),
  );

  void rollTitle() =>
      updateForm((form) => form.copyWith(title: Dice.title()));

  void rollPrompt() => updateForm(
    (form) => form.copyWith(
      prompt: Dice.prompt(instrumental: form.instrumental),
    ),
  );

  void rollStyle() => updateForm(
    (form) => form.copyWith(style: Dice.style(instrumental: form.instrumental)),
  );

  /// "Lyrics automatisch schreiben lassen": switches to vocals and clears the
  /// lyrics field so the model writes them.
  void setAutoLyrics() =>
      updateForm((form) => form.copyWith(instrumental: false, lyrics: ''));

  Future<void> submit() async {
    if (state.isBusy) return;

    final request = state.form.toRequest();
    final validation = request.validate();
    if (validation != null) {
      state = state.copyWith(
        phase: GenerationPhase.idle,
        errorMessage: validation,
        statusMessage: null,
      );
      return;
    }

    final repository = ref.read(musicRepositoryProvider);
    _cancelToken?.cancel('superseded');
    final token = CancelToken();
    _cancelToken = token;

    state = state.copyWith(
      phase: GenerationPhase.submitting,
      statusMessage: 'Auftrag wird gesendet …',
      errorMessage: null,
      status: GenerationStatus.queued,
      groupId: null,
      jobIds: const <String>[],
      tracks: const <MusicTrack>[],
      canRetry: false,
      canCancel: false,
    );

    try {
      final result = await GenerateMusic(repository)(request);
      if (!ref.mounted || !identical(_cancelToken, token)) return;
      if (token.isCancelled) {
        state = state.copyWith(
          phase: GenerationPhase.cancelled,
          statusMessage: 'Abgebrochen.',
          errorMessage: null,
          canCancel: false,
          canRetry: true,
        );
        return;
      }

      final count = result.ids.length;
      final message = count == 1
          ? 'Auftrag gesendet, der Rechner rechnet.'
          : '$count Versionen in Auftrag gegeben, der Rechner rechnet.';

      state = state.copyWith(
        phase: GenerationPhase.polling,
        status: GenerationStatus.queued,
        statusMessage: message,
        jobIds: result.ids,
        groupId: result.groupId,
        canCancel: true,
        canRetry: false,
      );

      await _poll(result.ids, token, repository);
    } catch (error) {
      _handleFailure(error, token);
    }
  }

  /// Cancels the active polling loop via its [CancelToken].
  void cancel() {
    final token = _cancelToken;
    if (token == null || !state.isBusy) return;
    token.cancel('user');
    state = state.copyWith(
      phase: GenerationPhase.cancelled,
      statusMessage: 'Abgebrochen.',
      errorMessage: null,
      canCancel: false,
      canRetry: true,
    );
  }

  /// Retries polling the existing jobs (restarting failed jobs on the server)
  /// or resubmits the form when no job ids are known yet.
  Future<void> retry() async {
    if (state.isBusy) return;

    final ids = List<String>.of(state.jobIds);
    if (ids.isEmpty) {
      await submit();
      return;
    }

    final repository = ref.read(musicRepositoryProvider);
    _cancelToken?.cancel('superseded');
    final token = CancelToken();
    _cancelToken = token;

    state = state.copyWith(
      phase: GenerationPhase.polling,
      statusMessage: 'Erneut abfragen …',
      errorMessage: null,
      status: GenerationStatus.queued,
      canRetry: false,
      canCancel: true,
    );

    try {
      final hasFailed = state.tracks.any(
        (track) => track.status == GenerationStatus.failed,
      );
      if (hasFailed) {
        await Future.wait(ids.map(repository.retryTrack));
        if (!ref.mounted || !identical(_cancelToken, token)) return;
        if (token.isCancelled) return;
        state = state.copyWith(
          tracks: const <MusicTrack>[],
          status: GenerationStatus.queued,
        );
      }
      await _poll(ids, token, repository);
    } catch (error) {
      _handleFailure(error, token);
    }
  }

  Future<void> _poll(
    List<String> ids,
    CancelToken token,
    MusicRepository repository,
  ) async {
    final config = ref.read(appConfigProvider);
    final poller = JobPoller(
      policy: PollingPolicy(
        initialDelay: config.pollInitialDelay,
        maxDelay: config.pollMaxDelay,
        backoffFactor: config.pollBackoffFactor,
        timeout: config.pollTimeout,
        maxAttempts: config.pollMaxAttempts,
      ),
    );

    final result = await PollGeneration(repository: repository, poller: poller)(
      trackIds: ids,
      cancelToken: token,
      onUpdate: (tracks, status) {
        if (!ref.mounted || !identical(_cancelToken, token) || token.isCancelled) {
          return;
        }
        state = state.copyWith(
          status: status,
          tracks: tracks,
          statusMessage: _statusText(status),
          errorMessage: null,
        );
      },
    );

    if (!ref.mounted || !identical(_cancelToken, token) || token.isCancelled) {
      return;
    }

    switch (result.status) {
      case GenerationStatus.ready:
        state = state.copyWith(
          phase: GenerationPhase.success,
          status: GenerationStatus.ready,
          tracks: result.tracks,
          statusMessage: 'Fertig! Die Songs stehen in der Bibliothek.',
          errorMessage: null,
          canCancel: false,
          canRetry: false,
        );
        break;
      case GenerationStatus.failed:
        final message = result.errorMessage ?? 'Erzeugung fehlgeschlagen.';
        state = state.copyWith(
          phase: GenerationPhase.failed,
          status: GenerationStatus.failed,
          tracks: result.tracks,
          statusMessage: null,
          errorMessage: message,
          canCancel: false,
          canRetry: true,
        );
        break;
      case GenerationStatus.queued:
      case GenerationStatus.processing:
        state = state.copyWith(
          status: result.status,
          tracks: result.tracks,
        );
        break;
    }
  }

  void _handleFailure(Object error, CancelToken token) {
    if (!ref.mounted || !identical(_cancelToken, token)) return;
    if (error is CancelledFailure || token.isCancelled) {
      state = state.copyWith(
        phase: GenerationPhase.cancelled,
        statusMessage: 'Abgebrochen.',
        errorMessage: null,
        canCancel: false,
        canRetry: true,
      );
      return;
    }
    final message = friendlyMessage(error);
    state = state.copyWith(
      phase: GenerationPhase.failed,
      status: GenerationStatus.failed,
      errorMessage: message,
      statusMessage: null,
      canCancel: false,
      canRetry: true,
    );
  }

  String _statusText(GenerationStatus status) {
    switch (status) {
      case GenerationStatus.queued:
        return 'In der Warteschlange …';
      case GenerationStatus.processing:
        return 'Wird erzeugt …';
      case GenerationStatus.ready:
        return 'Fertig!';
      case GenerationStatus.failed:
        return 'Fehlgeschlagen.';
    }
  }
}

final generatorControllerProvider =
    NotifierProvider<GeneratorController, GeneratorState>(
      GeneratorController.new,
    );
