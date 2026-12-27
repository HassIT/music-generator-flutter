import '../../../../core/error/failure.dart';
import '../entities/generate_request.dart';
import '../repositories/music_repository.dart';

/// Validates the form request and submits it to the backend.
class GenerateMusic {
  const GenerateMusic(this._repository);

  final MusicRepository _repository;

  Future<GenerateResult> call(GenerateRequest request) async {
    final error = request.validate();
    if (error != null) throw ValidationFailure(error);
    return _repository.generate(request);
  }
}
