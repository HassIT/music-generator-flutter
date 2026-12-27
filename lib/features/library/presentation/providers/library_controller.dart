import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/providers.dart';
import '../../../generator/domain/entities/music_track.dart';
import '../../../player/presentation/providers/player_controller.dart';
import '../../domain/usecases/library_usecases.dart';
import 'library_state.dart';

/// Manages the library list, filters, queue polling and track actions.
class LibraryController extends Notifier<LibraryState> {
  int _loadGeneration = 0;

  @override
  LibraryState build() {
    // Rebuild/reload whenever the repository changes (e.g. after saving new
    // connection settings).
    ref.watch(musicRepositoryProvider);
    Future<void>.microtask(() {
      if (ref.mounted) {
        unawaited(load(loadCacheFirst: true));
      }
    });
    return const LibraryState();
  }

  /// Loads tracks, folders and queue. When [loadCacheFirst] is true the
  /// locally persisted library is shown immediately while the network request
  /// is running.
  Future<void> load({
    bool showLoading = true,
    bool loadCacheFirst = false,
  }) async {
    final generation = ++_loadGeneration;
    final repository = ref.read(musicRepositoryProvider);

    if (showLoading) {
      state = state.copyWith(loading: true, error: null);
    }

    if (loadCacheFirst && state.tracks.isEmpty) {
      try {
        final cached = await repository.cachedTracks();
        if (!ref.mounted || generation != _loadGeneration) return;
        if (cached.isNotEmpty && state.tracks.isEmpty) {
          state = state.copyWith(tracks: cached);
        }
      } catch (_) {
        // Cached library is optional.
      }
    }

    try {
      final result = await LoadLibrary(repository)(
        query: state.query,
        favoritesOnly: state.favoritesOnly,
        folder: state.folder,
      );
      if (!ref.mounted || generation != _loadGeneration) return;
      state = state.copyWith(
        tracks: result.tracks,
        folders: result.folders,
        queue: result.queue,
        loading: false,
        hasLoaded: true,
        error: null,
      );
    } catch (error) {
      if (!ref.mounted || generation != _loadGeneration) return;
      state = state.copyWith(
        loading: false,
        hasLoaded: true,
        error: friendlyMessage(error),
      );
    }
  }

  /// Updates filters and reloads from the backend.
  Future<void> applyFilters({
    String? query,
    bool? favoritesOnly,
    String? folder,
  }) async {
    state = state.copyWith(
      query: query ?? state.query,
      favoritesOnly: favoritesOnly ?? state.favoritesOnly,
      folder: folder ?? state.folder,
    );
    await load();
  }

  /// Polls `/api/queue` (mirrors the iOS 3-second timer). Reloads the list
  /// when a running job changed or finished.
  Future<void> pollQueue() async {
    if (state.loading) return;
    final repository = ref.read(musicRepositoryProvider);
    try {
      final previous = state.queue;
      final next = await repository.fetchQueue();
      if (!ref.mounted) return;
      final progressed = next.hasProgressedSince(previous);
      state = state.copyWith(queue: next);
      if (progressed) {
        await load(showLoading: false);
      }
    } catch (_) {
      // Queue polling is silent; explicit refreshes surface errors.
    }
  }

  Future<bool> toggleFavorite(MusicTrack track) async {
    final updated = await _guard(
      () => ToggleFavoriteTrack(ref.read(musicRepositoryProvider))(track),
    );
    if (updated == null) return false;
    _replaceTrack(updated);
    ref.read(playerControllerProvider.notifier).refreshTrack(updated);
    return true;
  }

  Future<bool> rename(MusicTrack track, String title) async {
    final updated = await _guard(
      () => RenameTrack(ref.read(musicRepositoryProvider))(track, title),
    );
    if (updated == null) return false;
    _replaceTrack(updated);
    ref.read(playerControllerProvider.notifier).refreshTrack(updated);
    return true;
  }

  Future<bool> deleteTrack(MusicTrack track) async {
    final done = await _guardBool(
      () => DeleteTrack(ref.read(musicRepositoryProvider))(track.id),
    );
    if (!done) return false;

    final nextTracks = state.tracks
        .where((entry) => entry.id != track.id)
        .toList(growable: false);
    state = state.copyWith(tracks: nextTracks, error: null);

    final player = ref.read(playerControllerProvider.notifier);
    if (ref.read(playerControllerProvider).current?.id == track.id) {
      await player.clear();
    }
    await load(showLoading: false);
    return true;
  }

  Future<bool> retryTrack(MusicTrack track) async {
    final updated = await _guard(
      () => RetryTrack(ref.read(musicRepositoryProvider))(track.id),
    );
    if (updated == null) return false;
    _replaceTrack(updated);
    await pollQueue();
    return true;
  }

  Future<bool> moveToFolder(MusicTrack track, String? folderId) async {
    final updated = await _guard(
      () =>
          MoveTrackToFolder(ref.read(musicRepositoryProvider))(track.id, folderId),
    );
    if (updated == null) return false;

    final stillMatches =
        state.folder.isEmpty ||
        (state.folder == 'none'
            ? updated.folderId == null
            : updated.folderId == state.folder);
    if (stillMatches) {
      _replaceTrack(updated);
    } else {
      state = state.copyWith(
        tracks: state.tracks
            .where((entry) => entry.id != updated.id)
            .toList(growable: false),
      );
    }
    ref.read(playerControllerProvider.notifier).refreshTrack(updated);
    await _refreshFolders();
    return true;
  }

  Future<bool> createFolderAndMove(MusicTrack track, String name) async {
    final folder = await _guard(
      () => CreateFolder(ref.read(musicRepositoryProvider))(name),
    );
    if (folder == null) return false;
    return moveToFolder(track, folder.id);
  }

  Future<MusicTrack?> downloadTrack(MusicTrack track) async {
    _setDownloading(track.id, true);
    try {
      final updated = await DownloadTrack(ref.read(musicRepositoryProvider))(
        track,
        onProgress: (received, total) {
          if (!ref.mounted) return;
          final progress = (total != null && total > 0)
              ? (received / total).clamp(0.0, 1.0)
              : null;
          final nextProgress = Map<String, double>.of(
            state.downloadProgress,
          );
          if (progress != null) nextProgress[track.id] = progress;
          state = state.copyWith(downloadProgress: nextProgress);
        },
      );
      if (!ref.mounted) return updated;
      _clearDownloading(track.id);
      _replaceTrack(updated);
      ref.read(playerControllerProvider.notifier).refreshTrack(updated);
      return updated;
    } catch (error) {
      if (ref.mounted) {
        _clearDownloading(track.id);
        state = state.copyWith(error: friendlyMessage(error));
      }
      return null;
    }
  }

  Future<bool> removeDownload(MusicTrack track) async {
    final done = await _guardBool(
      () => RemoveDownload(ref.read(musicRepositoryProvider))(track),
    );
    if (!done) return false;
    final updated = track.copyWith(localFilePath: null);
    _replaceTrack(updated);
    ref.read(playerControllerProvider.notifier).refreshTrack(updated);
    return true;
  }

  /// Prepares a local file for sharing and returns its path.
  Future<String?> shareTrack(MusicTrack track) async {
    return _guard(
      () => ShareTrack(ref.read(musicRepositoryProvider))(track),
    );
  }

  void clearError() {
    state = state.copyWith(error: null);
  }

  Future<void> _refreshFolders() async {
    try {
      final folders = await ref.read(musicRepositoryProvider).fetchFolders();
      if (!ref.mounted) return;
      state = state.copyWith(folders: folders);
    } catch (_) {
      // ignore
    }
  }

  void _replaceTrack(MusicTrack updated) {
    final index = state.tracks.indexWhere((track) => track.id == updated.id);
    if (index < 0) return;
    final next = List<MusicTrack>.of(state.tracks);
    next[index] = updated;
    state = state.copyWith(tracks: next, error: null);
  }

  void _setDownloading(String id, bool active) {
    final next = Set<String>.of(state.downloading);
    final progress = Map<String, double>.of(state.downloadProgress);
    if (active) {
      next.add(id);
    } else {
      next.remove(id);
    }
    state = state.copyWith(downloading: next, downloadProgress: progress);
  }

  void _clearDownloading(String id) {
    final next = Set<String>.of(state.downloading)..remove(id);
    final progress = Map<String, double>.of(state.downloadProgress)
      ..remove(id);
    state = state.copyWith(downloading: next, downloadProgress: progress);
  }

  Future<T?> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(error: friendlyMessage(error));
      }
      return null;
    }
  }

  Future<bool> _guardBool(Future<void> Function() action) async {
    try {
      await action();
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(error: friendlyMessage(error));
      }
      return false;
    }
  }
}

final libraryControllerProvider =
    NotifierProvider<LibraryController, LibraryState>(LibraryController.new);
