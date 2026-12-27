import 'package:flutter_test/flutter_test.dart';
import 'package:music_generator/features/generator/data/dto/folder_dto.dart';
import 'package:music_generator/features/generator/data/dto/generate_request_dto.dart';
import 'package:music_generator/features/generator/data/dto/generate_response_dto.dart';
import 'package:music_generator/features/generator/data/dto/queue_dto.dart';
import 'package:music_generator/features/generator/data/dto/song_dto.dart';
import 'package:music_generator/features/generator/domain/entities/generate_request.dart';
import 'package:music_generator/features/generator/domain/entities/generation_status.dart';

void main() {
  group('SongDto', () {
    test('parses a complete song payload and resolves relative audio URL', () {
      final dto = SongDto.fromJson({
        'id': 'abc',
        'title': 'Neon Drive',
        'caption': 'trip hop, dark',
        'lyrics': '[verse]\nhello',
        'status': 'done',
        'message': null,
        'favorite': true,
        'letter': 'A',
        'url': '/api/songs/abc/audio',
        'folder_id': 'folder-1',
        'created_at': '2026-12-26T01:02:03Z',
        'params': {'style': 'trip hop', 'prompt': 'night drive'},
        'result_meta': {
          'duration': 95.5,
          'bpm': '88',
          'keyscale': 'A minor',
          'vocal_language': 'en',
        },
      });

      expect(dto.id, 'abc');
      expect(dto.title, 'Neon Drive');
      expect(dto.caption, 'trip hop, dark');
      expect(dto.favorite, isTrue);
      expect(dto.letter, 'A');
      expect(dto.folderId, 'folder-1');
      expect(dto.resultMeta!.duration, 95.5);
      expect(dto.resultMeta!.bpm, 88.0);

      final track = dto.toEntity(baseUrl: 'http://music.local:8766');
      expect(track.title, 'Neon Drive');
      expect(track.prompt, 'trip hop, dark');
      expect(track.status, GenerationStatus.ready);
      expect(track.audioUrl.toString(), 'http://music.local:8766/api/songs/abc/audio');
      expect(track.duration, const Duration(milliseconds: 95500));
      expect(track.bpm, 88.0);
      expect(track.keyscale, 'A minor');
      expect(track.vocalLanguage, 'en');
      expect(track.favorite, isTrue);
      expect(track.folderId, 'folder-1');
      expect(track.createdAt, DateTime.utc(2026, 12, 26, 1, 2, 3));
      expect(track.isPlayable, isTrue);
      expect(track.displayTitle, 'Neon Drive A');
    });

    test('handles minimal payload with defaults', () {
      final dto = SongDto.fromJson({
        'id': 'x',
        'caption': 'lo-fi, piano',
        'status': 'running',
        'created_at': 'not-a-date',
      });
      final track = dto.toEntity();
      expect(track.title, 'lo-fi, piano');
      expect(track.status, GenerationStatus.processing);
      expect(track.audioUrl, isNull);
      expect(track.favorite, isFalse);
      expect(track.createdAt, DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));
      expect(track.isPlayable, isFalse);
    });

    test('throws when id is missing', () {
      expect(
        () => SongDto.fromJson({'caption': 'x', 'status': 'done'}),
        throwsFormatException,
      );
    });

    test('resolves absolute and relative URLs', () {
      expect(
        SongDto.resolveAudioUrl('http://host:1', 'https://cdn/x.wav').toString(),
        'https://cdn/x.wav',
      );
      expect(
        SongDto.resolveAudioUrl('http://host:1/', 'api/songs/1/audio').toString(),
        'http://host:1/api/songs/1/audio',
      );
      expect(SongDto.resolveAudioUrl('http://host:1', null), isNull);
      expect(SongDto.resolveAudioUrl('http://host:1', '  '), isNull);
    });
  });

  group('GenerateRequestDto', () {
    test('serialises form values to backend JSON', () {
      const request = GenerateRequest(
        prompt: '  neon city  ',
        style: ' synthwave ',
        lyrics: ' [instrumental] ',
        instrumental: false,
        title: ' Night ',
        duration: 120,
        bpm: 120.4,
        keyscale: 'A minor',
        timesignature: '4',
        inferenceSteps: 70,
        lmTemperature: 0.9,
        vocalLanguage: 'de',
        variants: 3,
        folderId: ' folder-1 ',
      );
      final json = GenerateRequestDto.toJson(request);
      expect(json['prompt'], 'neon city');
      expect(json['style'], 'synthwave');
      expect(json['lyrics'], '[instrumental]');
      expect(json['instrumental'], isFalse);
      expect(json['title'], 'Night');
      expect(json['duration'], 120);
      expect(json['bpm'], 120);
      expect(json['keyscale'], 'A minor');
      expect(json['timesignature'], '4');
      expect(json['inference_steps'], 70);
      expect(json['lm_temperature'], 0.9);
      expect(json['vocal_language'], 'de');
      expect(json['variants'], 3);
      expect(json['folder_id'], 'folder-1');
    });

    test('omits empty folder id', () {
      final json = GenerateRequestDto.toJson(
        const GenerateRequest(prompt: 'x'),
      );
      expect(json.containsKey('folder_id'), isFalse);
    });
  });

  test('GenerateResponseDto parses ids and group id', () {
    final dto = GenerateResponseDto.fromJson({
      'group_id': 'g1',
      'ids': ['a', 2, null],
    });
    expect(dto.groupId, 'g1');
    expect(dto.ids, ['a', '2']);
  });

  test('QueueStateDto parses running jobs and queued count', () {
    final dto = QueueStateDto.fromJson({
      'running': [
        {'id': 'job-1', 'message': 'Wird erzeugt', 'caption': 'Night'},
        {'id': ''},
      ],
      'queued': '3',
    });
    final queue = dto.toEntity();
    expect(queue.running, hasLength(1));
    expect(queue.running.first.id, 'job-1');
    expect(queue.running.first.caption, 'Night');
    expect(queue.queued, 3);
    expect(queue.isBusy, isTrue);
    expect(queue.current?.id, 'job-1');
  });

  test('FolderListDto parses folders and counts', () {
    final dto = FolderListDto.fromJson({
      'folders': [
        {'id': 'f1', 'name': 'Chill', 'count': 2},
        {'name': 'invalid'},
      ],
      'all': 5,
      'none': '1',
    });
    final folders = dto.toEntity();
    expect(folders.folders, hasLength(1));
    expect(folders.folders.first.name, 'Chill');
    expect(folders.allCount, 5);
    expect(folders.noneCount, 1);
    expect(folders.folderName('f1'), 'Chill');
    expect(folders.folderName(null), 'Unsortiert');
    expect(folders.folderName('unknown'), 'Unsortiert');
  });
}
