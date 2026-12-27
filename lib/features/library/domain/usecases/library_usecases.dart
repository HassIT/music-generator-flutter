import '../../../../core/error/failure.dart';
import '../../../generator/domain/entities/folder.dart';
import '../../../generator/domain/entities/music_track.dart';
import '../../../generator/domain/entities/queue_state.dart';
import '../../../generator/domain/repositories/music_repository.dart';

class LoadLibraryResult {
  const LoadLibraryResult({
    required this.tracks,
    required this.folders,
    required this.queue,
  });

  final List<MusicTrack> tracks;
  final FolderList folders;
  final QueueState queue;
}

/// Loads tracks, folders and queue in parallel.
class LoadLibrary {
  const LoadLibrary(this._repository);

  final MusicRepository _repository;

  Future<LoadLibraryResult> call({
    String query = '',
    bool favoritesOnly = false,
    String folder = '',
  }) async {
    final tracksFuture = _repository.fetchTracks(
      query: query,
      favoritesOnly: favoritesOnly,
      folder: folder,
    );
    final foldersFuture = _repository.fetchFolders();
    final queueFuture = _repository.fetchQueue();

    final tracks = await tracksFuture;
    final folders = await foldersFuture;
    final queue = await queueFuture;
    return LoadLibraryResult(
      tracks: tracks,
      folders: folders,
      queue: queue,
    );
  }
}

class ToggleFavoriteTrack {
  const ToggleFavoriteTrack(this._repository);

  final MusicRepository _repository;

  Future<MusicTrack> call(MusicTrack track, {bool? value}) {
    return _repository.updateTrack(track.id, favorite: value ?? !track.favorite);
  }
}

class RenameTrack {
  const RenameTrack(this._repository);

  final MusicRepository _repository;

  Future<MusicTrack> call(MusicTrack track, String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure('Titel darf nicht leer sein.');
    }
    return _repository.updateTrack(track.id, title: trimmed);
  }
}

class DeleteTrack {
  const DeleteTrack(this._repository);

  final MusicRepository _repository;

  Future<void> call(String id) => _repository.deleteTrack(id);
}

class MoveTrackToFolder {
  const MoveTrackToFolder(this._repository);

  final MusicRepository _repository;

  Future<MusicTrack> call(String id, String? folderId) {
    return _repository.updateTrack(
      id,
      folderId: folderId,
      updateFolder: true,
    );
  }
}

class CreateFolder {
  const CreateFolder(this._repository);

  final MusicRepository _repository;

  Future<Folder> call(String name) => _repository.createFolder(name);
}

class DownloadTrack {
  const DownloadTrack(this._repository);

  final MusicRepository _repository;

  Future<MusicTrack> call(
    MusicTrack track, {
    void Function(int received, int? total)? onProgress,
  }) {
    return _repository.downloadTrack(track, onProgress: onProgress);
  }
}

class ShareTrack {
  const ShareTrack(this._repository);

  final MusicRepository _repository;

  Future<String> call(MusicTrack track) => _repository.fileForSharing(track);
}

class RemoveDownload {
  const RemoveDownload(this._repository);

  final MusicRepository _repository;

  Future<void> call(MusicTrack track) => _repository.removeDownload(track);
}

class RetryTrack {
  const RetryTrack(this._repository);

  final MusicRepository _repository;

  Future<MusicTrack> call(String id) => _repository.retryTrack(id);
}
