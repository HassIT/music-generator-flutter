import '../../domain/entities/generate_request.dart';

/// Serialises [GenerateRequest] to the JSON body accepted by
/// `POST /api/generate`.
class GenerateRequestDto {
  const GenerateRequestDto._();

  static Map<String, dynamic> toJson(GenerateRequest request) {
    final map = <String, dynamic>{
      'prompt': request.prompt.trim(),
      'style': request.style.trim(),
      'lyrics': request.lyrics.trim(),
      'instrumental': request.instrumental,
      'title': request.title.trim(),
      'duration': request.duration,
      'bpm': request.bpm.round(),
      'keyscale': request.keyscale.trim(),
      'timesignature': request.timesignature.trim(),
      'inference_steps': request.inferenceSteps,
      'lm_temperature': request.lmTemperature,
      'vocal_language': request.vocalLanguage,
      'variants': request.variants,
    };
    final folderId = request.folderId?.trim();
    if (folderId != null && folderId.isNotEmpty) {
      map['folder_id'] = folderId;
    }
    return map;
  }
}
