import 'dart:io';

import '../../../../core/error/failure.dart';
import '../../../library/data/local_library_store.dart';
import '../../domain/entities/folder.dart';
import '../../domain/entities/generate_request.dart';
import '../../domain/entities/music_track.dart';
import '../../domain/entities/queue_state.dart';
import '../../domain/repositories/music_repository.dart';
import '../datasources/music_remote_data_source.dart';
import '../dto/song_dto.dart';

/// Repository backed by the Music Generator backend (via [MusicRemoteDataSource])
/// plus local metadata/download persistence ([LocalLibraryStore]).
class RemoteMusicRepository implements MusicRepository {
  RemoteMusicRepository({
    required MusicRemoteDataSource remote,
    required LocalLibraryStore localStore,
    required String baseUrl,
    required Map<String, String> streamHeaders,
    required Future<Directory> Function() documentsDirectory,
    required Future<Directory> Function() temporaryDirectory,
  }) : // ignore: prefer_initializing_formals
       // ignore: prefer_initializing_formals
       _remote = remote,
       // ignore: prefer_initializing_formals
       _localStore = localStore,
       // ignore: prefer_initializing_formals
       _baseUrl = baseUrl,
       _streamHeaders = Map<String, String>.unmodifiable(streamHeaders),
       // ignore: prefer_initializing_formals
       _documentsDirectory = documentsDirectory,
       // ignore: prefer_initializing_formals
       _temporaryDirectory = temporaryDirectory;

  final MusicRemoteDataSource _remote;
  final LocalLibraryStore _localStore;
  final String _baseUrl;
  final Map<String, String> _streamHeaders;
  final Future<Directory> Function() _documentsDirectory;
  final Future<Directory> Function() _temporaryDirectory;

  Map<String, String>? _localFiles;
  Future<Map<String, String>>? _localFilesFuture;

  @override
  Map<String, String> get audioHeaders => _streamHeaders;

  void _ensureConfigured() {
    if (_baseUrl.isEmpty) {
      throw const ConfigurationFailure(
        'Keine Serveradresse eingestellt. Öffne „Verbindung“ und trage die '
        'Adresse des Music Generator ein.',
      );
    }
  }

  Future<Map<String, String>> _files() {
    final cached = _localFiles;
    if (cached != null) return Future<Map<String, String>>.value(cached);
    return _localFilesFuture ??= _loadFiles();
  }

  Future<Map<String, String>> _loadFiles() async {
    final loaded = await _localStore.loadLocalFiles();
    loaded.removeWhere((_, path) => !File(path).existsSync());
    _localFiles = loaded;
    if (loaded.isNotEmpty) {
      try {
        await _localStore.saveLocalFiles(loaded);
      } catch (_) {
        // Best effort cleanup.
      }
    }
    return loaded;
  }

  Future<void> _saveFiles(Map<String, String> files) async {
    _localFiles = files;
    _localFilesFuture = Future<Map<String, String>>.value(files);
    await _localStore.saveLocalFiles(files);
  }

  MusicTrack _withLocalFile(MusicTrack track, Map<String, String> files) {
    final path = files[track.id];
    if (path != null && File(path).existsSync()) {
      return track.copyWith(localFilePath: path);
    }
    if (track.localFilePath != null) {
      return track.copyWith(localFilePath: null);
    }
    return track;
  }

  @override
  Future<List<MusicTrack>> fetchTracks({
    String query = '',
    bool favoritesOnly = false,
    String folder = '',
  }) async {
    _ensureConfigured();
    final dtos = await _remote.fetchSongs(
      search: query.trim(),
      favorites: favoritesOnly,
      folder: folder,
    );
    final files = await _files();
    final tracks = sortTracksNewestFirst(
      dtos.map(
        (dto) => _withLocalFile(dto.toEntity(baseUrl: _baseUrl), files),
      ),
    );
    try {
      await _localStore.saveTracks(tracks);
    } on StorageFailure {
      // A cache write failure must not hide the freshly loaded library.
    }
    return tracks;
  }

  @override
  Future<List<MusicTrack>> cachedTracks() async {
    final cached = await _localStore.loadTracks();
    final files = await _files();
    return sortTracksNewestFirst(
      cached.map((track) => _withLocalFile(track, files)),
    );
  }

  @override
  Future<FolderList> fetchFolders() async {
    _ensureConfigured();
    final dto = await _remote.fetchFolders();
    final folders = dto.toEntity();
    try {
      await _localStore.saveFolders(folders);
    } on StorageFailure {
      // ignore cache errors
    }
    return folders;
  }

  @override
  Future<QueueState> fetchQueue() async {
    _ensureConfigured();
    final dto = await _remote.fetchQueue();
    return dto.toEntity();
  }

  @override
  Future<GenerateResult> generate(GenerateRequest request) async {
    final validation = request.validate();
    if (validation != null) throw ValidationFailure(validation);
    _ensureConfigured();
    final dto = await _remote.generate(request);
    return dto.toEntity();
  }

  @override
  Future<MusicTrack> fetchTrack(String id) async {
    _ensureConfigured();
    final dto = await _remote.fetchSong(id);
    final files = await _files();
    return _withLocalFile(dto.toEntity(baseUrl: _baseUrl), files);
  }

  @override
  Future<MusicTrack> updateTrack(
    String id, {
    bool? favorite,
    String? title,
    String? folderId,
    bool updateFolder = false,
  }) async {
    _ensureConfigured();
    final body = <String, dynamic>{};
    if (favorite != null) body['favorite'] = favorite;
    if (title != null) body['title'] = title.trim();
    if (updateFolder) {
      body['folder_id'] = (folderId == null || folderId.isEmpty)
          ? null
          : folderId;
    }
    if (body.isEmpty) return fetchTrack(id);

    final dto = await _remote.patchSong(id, body);
    final files = await _files();
    final track = _withLocalFile(dto.toEntity(baseUrl: _baseUrl), files);
    await _cacheUpsert(track);
    return track;
  }

  @override
  Future<MusicTrack> retryTrack(String id) async {
    _ensureConfigured();
    final dto = await _remote.retrySong(id);
    final files = await _files();
    final track = _withLocalFile(dto.toEntity(baseUrl: _baseUrl), files);
    await _cacheUpsert(track);
    return track;
  }

  @override
  Future<void> deleteTrack(String id) async {
    _ensureConfigured();
    await _remote.deleteSong(id);

    final files = await _files();
    final path = files.remove(id);
    if (path != null) {
      await _deleteIfExists(File(path));
      await _saveFiles(files);
    }

    final cached = await _localStore.loadTracks();
    final next = cached.where((track) => track.id != id).toList();
    if (next.length != cached.length) {
      try {
        await _localStore.saveTracks(next);
      } on StorageFailure {
        // ignore cache errors
      }
    }
  }

  @override
  Future<Folder> createFolder(String name) async {
    _ensureConfigured();
    final cleaned = name.trim();
    if (cleaned.isEmpty) {
      throw const ValidationFailure('Ordnername darf nicht leer sein.');
    }
    final dto = await _remote.createFolder(cleaned);
    return dto.toEntity();
  }

  @override
  Future<MusicTrack> downloadTrack(
    MusicTrack track, {
    void Function(int received, int? total)? onProgress,
  }) async {
    _ensureConfigured();
    final files = await _files();
    final existing = files[track.id];
    if (existing != null && File(existing).existsSync()) {
      return track.copyWith(localFilePath: existing);
    }

    final documents = await _documentsDirectory();
    final downloadsDir = Directory('${documents.path}/downloads');
    await downloadsDir.create(recursive: true);
    final partFile = File('${downloadsDir.path}/.${track.id}.part');

    try {
      final downloaded = await _remote.downloadAudio(
        track.id,
        partFile,
        onProgress: onProgress,
      );
      final suggested = downloaded.suggestedFilename;
      final originalName = (suggested == null || suggested.isEmpty)
          ? '${track.id}.wav'
          : suggested;

      var candidateName = originalName;
      var target = File('${downloadsDir.path}/$candidateName');
      var counter = 0;
      while (await target.exists()) {
        counter++;
        candidateName = '${track.id}_${counter}_$originalName';
        target = File('${downloadsDir.path}/$candidateName');
      }

      await _moveFile(partFile, target);
      files[track.id] = target.path;
      await _saveFiles(files);

      final updated = track.copyWith(localFilePath: target.path);
      await _cacheUpsert(updated);
      return updated;
    } catch (error) {
      await _deleteIfExists(partFile);
      throw Failure.from(error);
    }
  }

  @override
  Future<String> fileForSharing(MusicTrack track) async {
    _ensureConfigured();
    final files = await _files();
    final existing = files[track.id];
    if (existing != null && File(existing).existsSync()) {
      return existing;
    }

    final temporary = await _temporaryDirectory();
    final shareDir = Directory('${temporary.path}/share');
    if (await shareDir.exists()) {
      await shareDir.delete(recursive: true);
    }
    await shareDir.create(recursive: true);
    final partFile = File('${shareDir.path}/.${track.id}.part');

    try {
      final downloaded = await _remote.downloadAudio(track.id, partFile);
      final suggested = downloaded.suggestedFilename;
      final name = (suggested == null || suggested.isEmpty)
          ? '${track.id}.wav'
          : suggested;
      final target = File('${shareDir.path}/$name');
      await _moveFile(partFile, target);
      return target.path;
    } catch (error) {
      await _deleteIfExists(partFile);
      throw Failure.from(error);
    }
  }

  @override
  Future<void> removeDownload(MusicTrack track) async {
    final files = await _files();
    final path = files.remove(track.id);
    if (path != null) {
      await _deleteIfExists(File(path));
      await _saveFiles(files);
    }
    final cached = await _localStore.loadTracks();
    final index = cached.indexWhere((entry) => entry.id == track.id);
    if (index >= 0) {
      cached[index] = cached[index].copyWith(localFilePath: null);
      try {
        await _localStore.saveTracks(cached);
      } on StorageFailure {
        // ignore cache errors
      }
    }
  }

  Future<void> _cacheUpsert(MusicTrack track) async {
    try {
      final cached = await _localStore.loadTracks();
      final index = cached.indexWhere((entry) => entry.id == track.id);
      if (index >= 0) {
        cached[index] = track;
      } else {
        cached.add(track);
      }
      await _localStore.saveTracks(sortTracksNewestFirst(cached));
    } on StorageFailure {
      // Never fail a network mutation because the cache could not be updated.
    }
  }

  Future<void> _moveFile(File source, File target) async {
    try {
      await source.rename(target.path);
    } on FileSystemException {
      await source.copy(target.path);
      await _deleteIfExists(source);
    }
  }

  Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // ignore
    }
  }
}

/// Re-exported for callers that only need URL resolution.
Uri? resolveTrackAudioUrl(String baseUrl, String? rawUrl) =>
    SongDto.resolveAudioUrl(baseUrl, rawUrl);
