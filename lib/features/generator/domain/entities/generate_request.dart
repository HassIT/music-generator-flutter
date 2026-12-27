/// Request payload for `POST /api/generate`, mirroring the iOS `GenerateRequest`
/// (form field names match the web app).
class GenerateRequest {
  const GenerateRequest({
    this.prompt = '',
    this.style = '',
    this.lyrics = '',
    this.instrumental = true,
    this.title = '',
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

  static const double minDurationSeconds = 10;
  static const double maxDurationSeconds = 600;
  static const double unsetBpm = 0;
  static const double minBpm = 51;
  static const double maxBpm = 200;
  static const int minInferenceSteps = 10;
  static const int maxInferenceSteps = 100;
  static const double minLmTemperature = 0.3;
  static const double maxLmTemperature = 1.5;
  static const int minVariants = 1;
  static const int maxVariants = 10;

  final String prompt;
  final String style;
  final String lyrics;
  final bool instrumental;
  final String title;

  /// Song length in seconds.
  final double duration;

  /// Beats per minute; `0` means automatic (model decides).
  final double bpm;

  /// Key scale, empty = automatic (set e.g. from audio analysis).
  final String keyscale;

  /// Time signature, empty = automatic.
  final String timesignature;
  final int inferenceSteps;
  final double lmTemperature;
  final String vocalLanguage;
  final int variants;
  final String? folderId;

  bool get hasPromptOrStyle =>
      prompt.trim().isNotEmpty || style.trim().isNotEmpty;

  /// Returns a user-facing validation message or `null` when valid.
  String? validate() {
    if (!hasPromptOrStyle) {
      return 'Bitte Prompt oder Stil angeben.';
    }
    if (duration < minDurationSeconds || duration > maxDurationSeconds) {
      return 'Länge muss zwischen 10 und 600 Sekunden liegen.';
    }
    if (bpm != unsetBpm && (bpm < minBpm || bpm > maxBpm)) {
      return 'BPM muss zwischen 51 und 200 liegen (0 = Auto).';
    }
    if (inferenceSteps < minInferenceSteps ||
        inferenceSteps > maxInferenceSteps) {
      return 'Iterationen müssen zwischen 10 und 100 liegen.';
    }
    if (lmTemperature < minLmTemperature ||
        lmTemperature > maxLmTemperature) {
      return 'Varianz muss zwischen 0.3 und 1.5 liegen.';
    }
    if (variants < minVariants || variants > maxVariants) {
      return 'Versionen müssen zwischen 1 und 10 liegen.';
    }
    return null;
  }

  GenerateRequest copyWith({
    String? prompt,
    String? style,
    String? lyrics,
    bool? instrumental,
    String? title,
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
    return GenerateRequest(
      prompt: prompt ?? this.prompt,
      style: style ?? this.style,
      lyrics: lyrics ?? this.lyrics,
      instrumental: instrumental ?? this.instrumental,
      title: title ?? this.title,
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

const Object _unset = Object();

/// Response of `POST /api/generate`.
class GenerateResult {
  const GenerateResult({required this.groupId, required this.ids});

  final String groupId;
  final List<String> ids;
}
