import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_generator/core/config/app_config.dart';
import 'package:music_generator/core/error/failure.dart';
import 'package:music_generator/core/providers.dart';
import 'package:music_generator/core/storage/key_value_store.dart';
import 'package:music_generator/features/generator/data/repositories/fake_music_repository.dart';
import 'package:music_generator/features/generator/domain/entities/folder.dart';
import 'package:music_generator/features/generator/domain/entities/generate_request.dart';
import 'package:music_generator/features/generator/domain/entities/generation_status.dart';
import 'package:music_generator/features/generator/domain/entities/music_track.dart';
import 'package:music_generator/features/generator/domain/repositories/music_repository.dart';
import 'package:music_generator/features/generator/presentation/providers/generator_controller.dart';
import 'package:music_generator/features/generator/presentation/providers/generator_state.dart';
import 'package:music_generator/features/library/data/local_library_store.dart';
import 'package:music_generator/shared/utils/format_time.dart';

class _FailingRepository implements MusicRepository {
  @override
  Future<GenerateResult> generate(GenerateRequest request) async {
    throw const ValidationFailure('Server lehnt ab.');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('GenerationStatus', () {
    test('maps backend strings', () {
      expect(GenerationStatus.fromBackend('queued'), GenerationStatus.queued);
      expect(GenerationStatus.fromBackend('pending'), GenerationStatus.queued);
      expect(GenerationStatus.fromBackend('running'), GenerationStatus.processing);
      expect(GenerationStatus.fromBackend('processing'), GenerationStatus.processing);
      expect(GenerationStatus.fromBackend('done'), GenerationStatus.ready);
      expect(GenerationStatus.fromBackend('ready'), GenerationStatus.ready);
      expect(GenerationStatus.fromBackend('error'), GenerationStatus.failed);
      expect(GenerationStatus.fromBackend('cancelled'), GenerationStatus.failed);
      expect(GenerationStatus.fromBackend('unknown'), GenerationStatus.failed);
    });

    test('aggregates variant statuses', () {
      expect(
        GenerationStatus.aggregate([
          GenerationStatus.queued,
          GenerationStatus.queued,
        ]),
        GenerationStatus.queued,
      );
      expect(
        GenerationStatus.aggregate([
          GenerationStatus.processing,
          GenerationStatus.queued,
        ]),
        GenerationStatus.processing,
      );
      expect(
        GenerationStatus.aggregate([
          GenerationStatus.ready,
          GenerationStatus.failed,
        ]),
        GenerationStatus.failed,
      );
      expect(
        GenerationStatus.aggregate([
          GenerationStatus.ready,
          GenerationStatus.ready,
        ]),
        GenerationStatus.ready,
      );
      expect(GenerationStatus.aggregate([]), GenerationStatus.queued);
    });
  });

  group('GenerateRequest validation', () {
    test('requires prompt or style', () {
      expect(const GenerateRequest().validate(), 'Bitte Prompt oder Stil angeben.');
      expect(const GenerateRequest(style: 'jazz').validate(), isNull);
      expect(const GenerateRequest(prompt: 'night').validate(), isNull);
    });

    test('validates ranges', () {
      expect(
        const GenerateRequest(prompt: 'x', duration: 9).validate(),
        contains('Länge'),
      );
      expect(
        const GenerateRequest(prompt: 'x', duration: 601).validate(),
        contains('Länge'),
      );
      expect(
        const GenerateRequest(prompt: 'x', bpm: 50).validate(),
        contains('BPM'),
      );
      expect(
        const GenerateRequest(prompt: 'x', inferenceSteps: 5).validate(),
        contains('Iterationen'),
      );
      expect(
        const GenerateRequest(prompt: 'x', lmTemperature: 2).validate(),
        contains('Varianz'),
      );
      expect(
        const GenerateRequest(prompt: 'x', variants: 11).validate(),
        contains('Versionen'),
      );
      expect(
        const GenerateRequest(
          prompt: 'x',
          duration: 600,
          bpm: 200,
          inferenceSteps: 100,
          lmTemperature: 1.5,
          variants: 10,
        ).validate(),
        isNull,
      );
    });
  });

  test('AppConfig normalizes base URLs', () {
    expect(AppConfig.normalizeBaseUrl(' 192.168.1.5:8766/ '), 'http://192.168.1.5:8766');
    expect(AppConfig.normalizeBaseUrl('https://music.example.com///'), 'https://music.example.com');
    expect(AppConfig.normalizeBaseUrl('http://host:1'), 'http://host:1');
    expect(AppConfig.normalizeBaseUrl(''), '');
    expect(AppConfig.normalizeBaseUrl('ftp://host'), 'http://ftp://host');
  });

  test('formatTime formats seconds and durations', () {
    expect(formatTime(0), '0:00');
    expect(formatTime(65), '1:05');
    expect(formatTime(-3), '0:00');
    expect(formatTime(double.nan), '0:00');
    expect(formatDuration(const Duration(milliseconds: 120500)), '2:01');
  });

  test('sortTracksNewestFirst sorts descending and keeps tie order', () {
    final base = DateTime.utc(2026, 1, 1);
    MusicTrack track(String id, int minute) => MusicTrack(
      id: id,
      title: id,
      prompt: 'p',
      status: GenerationStatus.ready,
      createdAt: base.add(Duration(minutes: minute)),
    );
    final sorted = sortTracksNewestFirst([
      track('a', 1),
      track('b', 3),
      track('c', 1),
      track('d', 2),
    ]);
    expect(sorted.map((t) => t.id).toList(), ['b', 'd', 'a', 'c']);
  });

  group('FakeMusicRepository', () {
    test('progresses jobs with injected clock', () async {
      var now = DateTime.utc(2026, 1, 1);
      final repo = FakeMusicRepository(
        clock: () => now,
        seedDemoData: false,
        queuedDuration: const Duration(seconds: 1),
        processingDuration: const Duration(seconds: 2),
      );

      final result = await repo.generate(
        const GenerateRequest(
          prompt: 'night drive',
          style: 'synthwave',
          duration: 30,
          variants: 2,
        ),
      );
      expect(result.ids, hasLength(2));
      expect((await repo.fetchTrack(result.ids.first)).status, GenerationStatus.queued);
      expect((await repo.fetchQueue()).queued, 2);

      now = now.add(const Duration(seconds: 1));
      expect(
        (await repo.fetchTrack(result.ids.first)).status,
        GenerationStatus.processing,
      );

      now = now.add(const Duration(seconds: 2));
      final done = await repo.fetchTrack(result.ids.first);
      expect(done.status, GenerationStatus.ready);
      expect(done.audioUrl, isNotNull);
      expect(done.duration, const Duration(seconds: 30));
      expect(done.letter, 'A');
      expect((await repo.fetchTrack(result.ids.last)).letter, 'B');
    });

    test('supports filtering, folders, favourites and retry', () async {
      final repo = FakeMusicRepository(seedDemoData: true);
      final all = await repo.fetchTracks();
      expect(all, hasLength(3));
      expect((await repo.fetchTracks(favoritesOnly: true)).single.id, 'demo-1');
      expect((await repo.fetchTracks(folder: 'folder-focus')).single.id, 'demo-2');
      expect((await repo.fetchTracks(query: 'neon')).single.id, 'demo-1');

      final folders = await repo.fetchFolders();
      expect(folders.allCount, 3);
      expect(folders.folders.map((f) => f.name), containsAll(['Chill', 'Fokus']));

      final created = await repo.createFolder('Neu');
      expect(created.name, 'Neu');

      final moved = await repo.updateTrack('demo-3', folderId: created.id, updateFolder: true);
      expect(moved.folderId, created.id);
      final unsorted = await repo.updateTrack('demo-3', folderId: null, updateFolder: true);
      expect(unsorted.folderId, isNull);

      final retried = await repo.retryTrack('demo-3');
      expect(retried.status, GenerationStatus.queued);
      expect(retried.message, isNull);

      await repo.deleteTrack('demo-3');
      expect(await repo.fetchTracks(), hasLength(2));
    });

    test('downloads a playable file and removes it again', () async {
      final repo = FakeMusicRepository(seedDemoData: true);
      final track = (await repo.fetchTracks(query: 'Midnight')).single;
      final progress = <double>[];
      final downloaded = await repo.downloadTrack(
        track,
        onProgress: (received, total) {
          progress.add(received / total!);
        },
      );
      expect(downloaded.isDownloaded, isTrue);
      expect(progress, isNotEmpty);
      expect(await repo.fileForSharing(downloaded), downloaded.localFilePath);

      await repo.removeDownload(downloaded);
      final refreshed = await repo.fetchTrack(downloaded.id);
      expect(refreshed.isDownloaded, isFalse);
    });
  });

  group('LocalLibraryStore', () {
    test('round-trips tracks and folders through KeyValueStore', () async {
      final store = LocalLibraryStore(MemoryKeyValueStore());
      final track = MusicTrack(
        id: 't1',
        title: 'Title',
        prompt: 'Prompt',
        status: GenerationStatus.ready,
        audioUrl: Uri.parse('http://host/audio.wav'),
        localFilePath: '/tmp/a.wav',
        duration: const Duration(seconds: 42),
        createdAt: DateTime.utc(2026, 2, 3, 4, 5, 6),
        caption: 'cap',
        lyrics: 'la',
        message: 'msg',
        favorite: true,
        letter: 'B',
        folderId: 'f1',
        style: 'jazz',
        vocalLanguage: 'de',
        bpm: 100,
        keyscale: 'C major',
      );
      await store.saveTracks([track]);
      final loaded = await store.loadTracks();
      expect(loaded, hasLength(1));
      final restored = loaded.single;
      expect(restored.id, 't1');
      expect(restored.title, 'Title');
      expect(restored.prompt, 'Prompt');
      expect(restored.status, GenerationStatus.ready);
      expect(restored.audioUrl.toString(), 'http://host/audio.wav');
      expect(restored.localFilePath, '/tmp/a.wav');
      expect(restored.duration, const Duration(seconds: 42));
      expect(restored.createdAt, DateTime.utc(2026, 2, 3, 4, 5, 6));
      expect(restored.caption, 'cap');
      expect(restored.lyrics, 'la');
      expect(restored.message, 'msg');
      expect(restored.favorite, isTrue);
      expect(restored.letter, 'B');
      expect(restored.folderId, 'f1');
      expect(restored.style, 'jazz');
      expect(restored.vocalLanguage, 'de');
      expect(restored.bpm, 100);
      expect(restored.keyscale, 'C major');

      await store.clearCache();
      expect(await store.loadTracks(), isEmpty);

      await store.saveFolders(
        const FolderList(
          folders: [Folder(id: 'f1', name: 'Jazz', count: 2)],
          allCount: 4,
          noneCount: 1,
        ),
      );
      final folders = await store.loadFolders();
      expect(folders.allCount, 4);
      expect(folders.noneCount, 1);
      expect(folders.folders.single.name, 'Jazz');

      await store.saveLocalFiles({'t1': '/tmp/a.wav'});
      expect(await store.loadLocalFiles(), {'t1': '/tmp/a.wav'});
    });

    test('ignores corrupt cache data', () async {
      final raw = MemoryKeyValueStore();
      await raw.write(LocalLibraryStore.tracksKey, '{not json');
      await raw.write(LocalLibraryStore.foldersKey, '[]');
      await raw.write(LocalLibraryStore.localFilesKey, 'oops');
      final store = LocalLibraryStore(raw);
      expect(await store.loadTracks(), isEmpty);
      expect((await store.loadFolders()).folders, isEmpty);
      expect(await store.loadLocalFiles(), isEmpty);
    });
  });

  group('GeneratorController state transitions', () {
    ProviderContainer containerWith(MusicRepository repository) {
      final container = ProviderContainer(
        overrides: [
          musicRepositoryProvider.overrideWithValue(repository),
          appConfigProvider.overrideWithValue(
            const AppConfig(
              pollInitialDelay: Duration.zero,
              pollMaxDelay: Duration.zero,
              pollTimeout: Duration(seconds: 5),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('validates empty form', () async {
      final container = containerWith(FakeMusicRepository(seedDemoData: false));
      final controller = container.read(generatorControllerProvider.notifier);
      await controller.submit();
      final state = container.read(generatorControllerProvider);
      expect(state.phase, GenerationPhase.idle);
      expect(state.errorMessage, 'Bitte Prompt oder Stil angeben.');
    });

    test('submits and polls until ready then exposes tracks', () async {
      final repository = FakeMusicRepository(
        seedDemoData: false,
        queuedDuration: Duration.zero,
        processingDuration: Duration.zero,
      );
      final container = containerWith(repository);
      final controller = container.read(generatorControllerProvider.notifier);
      controller.setPrompt('night drive');
      controller.setStyle('synthwave');
      controller.setVariants(2);
      controller.setDuration(15);

      await controller.submit();

      final state = container.read(generatorControllerProvider);
      expect(state.phase, GenerationPhase.success);
      expect(state.status, GenerationStatus.ready);
      expect(state.tracks, hasLength(2));
      expect(state.jobIds, hasLength(2));
      expect(state.canRetry, isFalse);
      expect(state.statusMessage, contains('Fertig'));
      expect(
        (await repository.fetchTracks()).every(
          (t) => t.status == GenerationStatus.ready,
        ),
        isTrue,
      );
    });

    test('shows failure message and allows retry', () async {
      final container = containerWith(_FailingRepository());
      final controller = container.read(generatorControllerProvider.notifier);
      controller.setPrompt('night drive');
      await controller.submit();
      final state = container.read(generatorControllerProvider);
      expect(state.phase, GenerationPhase.failed);
      expect(state.errorMessage, 'Server lehnt ab.');
      expect(state.canRetry, isTrue);
      expect(state.canCancel, isFalse);
    });

    test('setAutoLyrics switches to vocals and clears lyrics', () {
      final container = containerWith(FakeMusicRepository(seedDemoData: false));
      final controller = container.read(generatorControllerProvider.notifier);
      controller.setLyrics('old lyrics');
      expect(container.read(generatorControllerProvider).form.instrumental, isTrue);
      controller.setAutoLyrics();
      final form = container.read(generatorControllerProvider).form;
      expect(form.instrumental, isFalse);
      expect(form.lyrics, isEmpty);
    });
  });
}
