import '../entities/folder.dart';
import '../entities/generate_request.dart';
import '../entities/music_track.dart';
import '../entities/queue_state.dart';

/// Domain repository contract. Implemented by `RemoteMusicRepository` (talks
/// to the Music Generator backend) and `FakeMusicRepository` (deterministic
/// in-memory implementation for tests and demo mode).
abstract class MusicRepository {
  /// Fetches the library, newest first.
  ///
  /// [folder] follows the backend convention: `''` = all songs, `'none'` =
  /// unsorted, otherwise a folder id.
  Future<List<MusicTrack>> fetchTracks({
    String query = '',
    bool favoritesOnly = false,
    String folder = '',
  });

  /// Locally cached library (offline persistence), newest first.
  Future<List<MusicTrack>> cachedTracks();

  Future<FolderList> fetchFolders();

  Future<QueueState> fetchQueue();

  Future<GenerateResult> generate(GenerateRequest request);

  Future<MusicTrack> fetchTrack(String id);

  /// Updates title, favourite flag and/or folder.
  ///
  /// Set [updateFolder] to true (and [folderId] to null for "unsorted") to
  /// explicitly move a track, because the backend distinguishes "field absent"
  /// from "field set to null".
  Future<MusicTrack> updateTrack(
    String id, {
    bool? favorite,
    String? title,
    String? folderId,
    bool updateFolder = false,
  });

  Future<MusicTrack> retryTrack(String id);

  Future<void> deleteTrack(String id);

  Future<Folder> createFolder(String name);

  /// Downloads the audio of [track] for offline playback and persists the
  /// local file path. Returns the updated track.
  Future<MusicTrack> downloadTrack(
    MusicTrack track, {
    void Function(int received, int? total)? onProgress,
  });

  /// Returns a local file path suitable for sharing. May create a temporary
  /// copy without marking the track as downloaded.
  Future<String> fileForSharing(MusicTrack track);

  Future<void> removeDownload(MusicTrack track);

  /// Headers required for streaming the audio URL (e.g. bearer token).
  Map<String, String> get audioHeaders;
}
