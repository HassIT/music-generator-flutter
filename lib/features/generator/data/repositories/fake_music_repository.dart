import 'dart:io';
import 'dart:typed_data';

import '../../../../core/error/failure.dart';
import '../../domain/entities/folder.dart';
import '../../domain/entities/generate_request.dart';
import '../../domain/entities/generation_status.dart';
import '../../domain/entities/music_track.dart';
import '../../domain/entities/queue_state.dart';
import '../../domain/repositories/music_repository.dart';

/// Deterministic in-memory [MusicRepository] for tests and demo mode
/// (`--dart-define=USE_FAKE_REPOSITORY=true`).
///
/// Jobs progress through `queued -> processing -> ready` based on the injected
/// [clock] and the configurable [queuedDuration] / [processingDuration]. Tests
/// can pass a mutable clock to advance time without real delays.
class FakeMusicRepository implements MusicRepository {
  FakeMusicRepository({
    DateTime Function()? clock,
    this.queuedDuration = const Duration(seconds: 2),
    this.processingDuration = const Duration(seconds: 4),
    bool seedDemoData = true,
  }) : _clock = clock ?? DateTime.now {
    if (seedDemoData) _seed();
  }

  final DateTime Function() _clock;
  final Duration queuedDuration;
  final Duration processingDuration;

  final List<MusicTrack> _tracks = <MusicTrack>[];
  final Map<String, Duration> _pendingDurations = <String, Duration>{};
  final Map<String, String> _folders = <String, String>{
    'folder-chill': 'Chill',
    'folder-focus': 'Fokus',
  };

  int _idCounter = 0;
  int _groupCounter = 0;
  int _folderCounter = 0;
  int _fileCounter = 0;
  Directory? _downloadDir;

  void _seed() {
    final now = _clock();
    _tracks.addAll(<MusicTrack>[
      MusicTrack(
        id: 'demo-1',
        title: 'Midnight Neon',
        prompt: 'trip hop, dark, dub bass, a late night drive through a neon city',
        caption: 'trip hop, dark, dub bass, a late night drive through a neon city',
        style: 'trip hop, dark, dub bass',
        status: GenerationStatus.ready,
        audioUrl: Uri.parse('https://demo.invalid/audio/demo-1.wav'),
        duration: const Duration(seconds: 95),
        createdAt: now.subtract(const Duration(hours: 2)),
        favorite: true,
        folderId: 'folder-chill',
        lyrics: '[Instrumental]',
      ),
      MusicTrack(
        id: 'demo-2',
        title: 'Golden Harbor',
        prompt: 'lo-fi, warm, piano, a rainy afternoon in an empty café',
        caption: 'lo-fi, warm, piano, a rainy afternoon in an empty café',
        style: 'lo-fi, piano',
        status: GenerationStatus.ready,
        audioUrl: Uri.parse('https://demo.invalid/audio/demo-2.wav'),
        duration: const Duration(seconds: 120),
        createdAt: now.subtract(const Duration(days: 1)),
        folderId: 'folder-focus',
        lyrics: 'Rain on the window, quiet afternoon',
        vocalLanguage: 'en',
      ),
      MusicTrack(
        id: 'demo-3',
        title: 'Velvet Drift',
        prompt: 'dreamy, hypnotic, downtempo',
        caption: 'dreamy, hypnotic, downtempo',
        style: 'dreamy, downtempo',
        status: GenerationStatus.failed,
        message: 'Modellserver nicht erreichbar (Demo).',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
    ]);
  }

  void _refresh() {
    final now = _clock();
    for (var i = 0; i < _tracks.length; i++) {
      final track = _tracks[i];
      if (!track.status.isActive) continue;
      final elapsed = now.difference(track.createdAt);
      if (elapsed.isNegative) continue;

      if (track.status == GenerationStatus.queued &&
          elapsed >= queuedDuration) {
        _tracks[i] = track.copyWith(status: GenerationStatus.processing);
      }

      final current = _tracks[i];
      if (current.status == GenerationStatus.processing &&
          elapsed >= queuedDuration + processingDuration) {
        _tracks[i] = current.copyWith(
          status: GenerationStatus.ready,
          audioUrl: Uri.parse('https://demo.invalid/audio/${current.id}.wav'),
          duration: _pendingDurations[current.id] ?? const Duration(seconds: 90),
          message: null,
        );
      }
    }
  }

  int _indexOf(String id) {
    final index = _tracks.indexWhere((track) => track.id == id);
    if (index < 0) throw const NotFoundFailure('Song nicht gefunden.');
    return index;
  }

  @override
  Future<List<MusicTrack>> fetchTracks({
    String query = '',
    bool favoritesOnly = false,
    String folder = '',
  }) async {
    _refresh();
    final needle = query.trim().toLowerCase();
    final filtered = _tracks.where((track) {
      if (favoritesOnly && !track.favorite) return false;
      if (folder == 'none') {
        if (track.folderId != null) return false;
      } else if (folder.isNotEmpty && track.folderId != folder) {
        return false;
      }
      if (needle.isEmpty) return true;
      final haystack = [
        track.title,
        track.prompt,
        track.caption ?? '',
        track.lyrics ?? '',
      ].join(' ').toLowerCase();
      return haystack.contains(needle);
    });
    return sortTracksNewestFirst(filtered);
  }

  @override
  Future<List<MusicTrack>> cachedTracks() async {
    _refresh();
    return sortTracksNewestFirst(_tracks);
  }

  @override
  Future<FolderList> fetchFolders() async {
    _refresh();
    final counts = <String, int>{};
    var none = 0;
    for (final track in _tracks) {
      final folderId = track.folderId;
      if (folderId == null || !_folders.containsKey(folderId)) {
        none++;
      } else {
        counts[folderId] = (counts[folderId] ?? 0) + 1;
      }
    }
    final folders = _folders.entries
        .map(
          (entry) => Folder(
            id: entry.key,
            name: entry.value,
            count: counts[entry.key] ?? 0,
          ),
        )
        .toList()
      ..sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    return FolderList(
      folders: folders,
      allCount: _tracks.length,
      noneCount: none,
    );
  }

  @override
  Future<QueueState> fetchQueue() async {
    _refresh();
    final runningTracks = _tracks
        .where((track) => track.status == GenerationStatus.processing)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final running = runningTracks
        .map(
          (track) => RunningJob(
            id: track.id,
            message: 'Demo',
            caption: track.prompt,
          ),
        )
        .toList();
    final queued = _tracks
        .where((track) => track.status == GenerationStatus.queued)
        .length;
    return QueueState(running: running, queued: queued);
  }

  @override
  Future<GenerateResult> generate(GenerateRequest request) async {
    final validation = request.validate();
    if (validation != null) throw ValidationFailure(validation);

    final now = _clock();
    final groupId = 'fake-group-${++_groupCounter}';
    final ids = <String>[];
    final parts = <String>[
      request.style.trim(),
      request.prompt.trim(),
    ].where((part) => part.isNotEmpty).toList();
    final caption = parts.join(', ');
    final requestedTitle = request.title.trim();
    final title = requestedTitle.isNotEmpty ? requestedTitle : caption;

    for (var i = 0; i < request.variants; i++) {
      final id = 'fake-${++_idCounter}';
      ids.add(id);
      _pendingDurations[id] = Duration(seconds: request.duration.round());
      _tracks.add(
        MusicTrack(
          id: id,
          title: title,
          prompt: caption,
          caption: caption.isEmpty ? null : caption,
          style: request.style.trim().isEmpty ? null : request.style.trim(),
          lyrics: request.instrumental
              ? null
              : (request.lyrics.trim().isEmpty ? null : request.lyrics.trim()),
          status: GenerationStatus.queued,
          createdAt: now,
          letter: request.variants > 1
              ? String.fromCharCode(65 + i)
              : null,
          folderId: request.folderId,
          vocalLanguage: request.instrumental ? null : request.vocalLanguage,
        ),
      );
    }
    return GenerateResult(groupId: groupId, ids: ids);
  }

  @override
  Future<MusicTrack> fetchTrack(String id) async {
    _refresh();
    return _tracks[_indexOf(id)];
  }

  @override
  Future<MusicTrack> updateTrack(
    String id, {
    bool? favorite,
    String? title,
    String? folderId,
    bool updateFolder = false,
  }) async {
    _refresh();
    final index = _indexOf(id);
    var updated = _tracks[index];
    if (favorite != null) updated = updated.copyWith(favorite: favorite);
    if (title != null) {
      final trimmed = title.trim();
      updated = updated.copyWith(title: trimmed.isEmpty ? updated.prompt : trimmed);
    }
    if (updateFolder) {
      updated = updated.copyWith(
        folderId: (folderId == null || folderId.isEmpty) ? null : folderId,
      );
    }
    _tracks[index] = updated;
    return updated;
  }

  @override
  Future<MusicTrack> retryTrack(String id) async {
    _refresh();
    final index = _indexOf(id);
    final track = _tracks[index];
    if (track.status != GenerationStatus.failed) return track;
    _pendingDurations.putIfAbsent(
      id,
      () => track.duration ?? const Duration(seconds: 90),
    );
    final restarted = track.copyWith(
      status: GenerationStatus.queued,
      message: null,
      audioUrl: null,
      duration: null,
      createdAt: _clock(),
    );
    _tracks[index] = restarted;
    return restarted;
  }

  @override
  Future<void> deleteTrack(String id) async {
    final index = _indexOf(id);
    final removed = _tracks.removeAt(index);
    _pendingDurations.remove(id);
    final path = removed.localFilePath;
    if (path != null) {
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
  }

  @override
  Future<Folder> createFolder(String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty) {
      throw const ValidationFailure('Ordnername darf nicht leer sein.');
    }
    final id = 'folder-${++_folderCounter}';
    _folders[id] = cleaned;
    return Folder(id: id, name: cleaned, count: 0);
  }

  @override
  Future<MusicTrack> downloadTrack(
    MusicTrack track, {
    void Function(int received, int? total)? onProgress,
  }) async {
    _refresh();
    final index = _indexOf(track.id);
    final current = _tracks[index];
    if (current.localFilePath != null &&
        await File(current.localFilePath!).exists()) {
      return current;
    }

    final dir = _downloadDir ??= await Directory.systemTemp.createTemp(
      'music_generator_fake_',
    );
    final file = File('${dir.path}/${track.id}_${++_fileCounter}.wav');
    final bytes = _silentWav();
    await file.writeAsBytes(bytes, flush: true);
    onProgress?.call(bytes.length, bytes.length);

    final updated = current.copyWith(localFilePath: file.path);
    _tracks[index] = updated;
    return updated;
  }

  @override
  Future<String> fileForSharing(MusicTrack track) async {
    final refreshed = await fetchTrack(track.id);
    if (refreshed.localFilePath != null &&
        await File(refreshed.localFilePath!).exists()) {
      return refreshed.localFilePath!;
    }
    final downloaded = await downloadTrack(refreshed);
    return downloaded.localFilePath!;
  }

  @override
  Future<void> removeDownload(MusicTrack track) async {
    final index = _indexOf(track.id);
    final current = _tracks[index];
    final path = current.localFilePath;
    if (path != null) {
      final file = File(path);
      if (await file.exists()) await file.delete();
      _tracks[index] = current.copyWith(localFilePath: null);
    }
  }

  @override
  Map<String, String> get audioHeaders => const <String, String>{};

  /// Generates a tiny valid silent WAV file (8 kHz mono 16-bit, 0.25 s).
  static Uint8List _silentWav() {
    const sampleRate = 8000;
    const numChannels = 1;
    const bitsPerSample = 16;
    const numSamples = 2000;
    const dataSize = numSamples * (bitsPerSample ~/ 8) * numChannels;
    final data = ByteData(44 + dataSize);
    void writeAscii(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        data.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    data.setUint32(4, 36 + dataSize, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, numChannels, Endian.little);
    data.setUint32(24, sampleRate, Endian.little);
    data.setUint32(28, sampleRate * numChannels * (bitsPerSample ~/ 8), Endian.little);
    data.setUint16(32, numChannels * (bitsPerSample ~/ 8), Endian.little);
    data.setUint16(34, bitsPerSample, Endian.little);
    writeAscii(36, 'data');
    data.setUint32(40, dataSize, Endian.little);
    return data.buffer.asUint8List();
  }
}
