import '../../../generator/domain/entities/folder.dart';
import '../../../generator/domain/entities/music_track.dart';
import '../../../generator/domain/entities/queue_state.dart';

const Object _unset = Object();

/// UI state of the library screen.
class LibraryState {
  const LibraryState({
    this.tracks = const <MusicTrack>[],
    this.folders = const FolderList(),
    this.queue = QueueState.empty,
    this.loading = false,
    this.hasLoaded = false,
    this.error,
    this.query = '',
    this.favoritesOnly = false,
    this.folder = '',
    this.downloading = const <String>{},
    this.downloadProgress = const <String, double>{},
  });

  final List<MusicTrack> tracks;
  final FolderList folders;
  final QueueState queue;
  final bool loading;
  final bool hasLoaded;
  final String? error;
  final String query;
  final bool favoritesOnly;

  /// Folder filter: `''` = all, `'none'` = unsorted, otherwise folder id.
  final String folder;
  final Set<String> downloading;
  final Map<String, double> downloadProgress;

  bool get hasActiveFilter => favoritesOnly || folder.isNotEmpty;

  bool isDownloading(String id) => downloading.contains(id);

  LibraryState copyWith({
    List<MusicTrack>? tracks,
    FolderList? folders,
    QueueState? queue,
    bool? loading,
    bool? hasLoaded,
    Object? error = _unset,
    String? query,
    bool? favoritesOnly,
    String? folder,
    Set<String>? downloading,
    Map<String, double>? downloadProgress,
  }) {
    return LibraryState(
      tracks: tracks ?? this.tracks,
      folders: folders ?? this.folders,
      queue: queue ?? this.queue,
      loading: loading ?? this.loading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      error: identical(error, _unset) ? this.error : error as String?,
      query: query ?? this.query,
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      folder: folder ?? this.folder,
      downloading: downloading ?? this.downloading,
      downloadProgress: downloadProgress ?? this.downloadProgress,
    );
  }
}
