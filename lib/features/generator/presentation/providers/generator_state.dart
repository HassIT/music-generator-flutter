import '../../domain/entities/generate_request.dart';
import '../../domain/entities/generation_status.dart';
import '../../domain/entities/music_track.dart';

const Object _unset = Object();

enum GenerationPhase {
  idle,
  submitting,
  polling,
  success,
  failed,
  cancelled,
}

/// Form values of the generator screen. Defaults mirror the iOS `GenerateView`
/// / `GenerateRequest` defaults.
class GeneratorFormState {
  const GeneratorFormState({
    this.title = '',
    this.prompt = '',
    this.style = '',
    this.lyrics = '',
    this.instrumental = true,
    this.duration = 90,
    this.bpm = 0,
    this.keyscale = '',
    this.timesignature = '',
    this.inferenceSteps = 80,
    this.lmTemperature = 0.85,
    this.vocalLanguage = 'en',
    this.variants = 2,
    this.folderId,
  });

  final String title;
  final String prompt;
  final String style;
  final String lyrics;
  final bool instrumental;
  final double duration;
  final double bpm;
  final String keyscale;
  final String timesignature;
  final int inferenceSteps;
  final double lmTemperature;
  final String vocalLanguage;
  final int variants;
  final String? folderId;

  bool get hasPromptOrStyle =>
      prompt.trim().isNotEmpty || style.trim().isNotEmpty;

  GenerateRequest toRequest() {
    return GenerateRequest(
      title: title,
      prompt: prompt,
      style: style,
      lyrics: lyrics,
      instrumental: instrumental,
      duration: duration,
      bpm: bpm,
      keyscale: keyscale,
      timesignature: timesignature,
      inferenceSteps: inferenceSteps,
      lmTemperature: lmTemperature,
      vocalLanguage: vocalLanguage,
      variants: variants,
      folderId: folderId,
    );
  }

  GeneratorFormState copyWith({
    String? title,
    String? prompt,
    String? style,
    String? lyrics,
    bool? instrumental,
    double? duration,
    double? bpm,
    String? keyscale,
    String? timesignature,
    int? inferenceSteps,
    double? lmTemperature,
    String? vocalLanguage,
    int? variants,
    Object? folderId = _unset,
  }) {
    return GeneratorFormState(
      title: title ?? this.title,
      prompt: prompt ?? this.prompt,
      style: style ?? this.style,
      lyrics: lyrics ?? this.lyrics,
      instrumental: instrumental ?? this.instrumental,
      duration: duration ?? this.duration,
      bpm: bpm ?? this.bpm,
      keyscale: keyscale ?? this.keyscale,
      timesignature: timesignature ?? this.timesignature,
      inferenceSteps: inferenceSteps ?? this.inferenceSteps,
      lmTemperature: lmTemperature ?? this.lmTemperature,
      vocalLanguage: vocalLanguage ?? this.vocalLanguage,
      variants: variants ?? this.variants,
      folderId: identical(folderId, _unset) ? this.folderId : folderId as String?,
    );
  }
}

/// UI state of the generator feature.
class GeneratorState {
  const GeneratorState({
    this.form = const GeneratorFormState(),
    this.phase = GenerationPhase.idle,
    this.statusMessage,
    this.errorMessage,
    this.status,
    this.groupId,
    this.jobIds = const <String>[],
    this.tracks = const <MusicTrack>[],
    this.canRetry = false,
    this.canCancel = false,
  });

  final GeneratorFormState form;
  final GenerationPhase phase;
  final String? statusMessage;
  final String? errorMessage;
  final GenerationStatus? status;
  final String? groupId;
  final List<String> jobIds;
  final List<MusicTrack> tracks;
  final bool canRetry;
  final bool canCancel;

  bool get isBusy =>
      phase == GenerationPhase.submitting || phase == GenerationPhase.polling;

  GeneratorState copyWith({
    GeneratorFormState? form,
    GenerationPhase? phase,
    Object? statusMessage = _unset,
    Object? errorMessage = _unset,
    Object? status = _unset,
    Object? groupId = _unset,
    List<String>? jobIds,
    List<MusicTrack>? tracks,
    bool? canRetry,
    bool? canCancel,
  }) {
    return GeneratorState(
      form: form ?? this.form,
      phase: phase ?? this.phase,
      statusMessage: identical(statusMessage, _unset)
          ? this.statusMessage
          : statusMessage as String?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      status: identical(status, _unset)
          ? this.status
          : status as GenerationStatus?,
      groupId: identical(groupId, _unset) ? this.groupId : groupId as String?,
      jobIds: jobIds ?? this.jobIds,
      tracks: tracks ?? this.tracks,
      canRetry: canRetry ?? this.canRetry,
      canCancel: canCancel ?? this.canCancel,
    );
  }
}
