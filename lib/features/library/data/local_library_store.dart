import 'dart:convert';

import '../../../core/error/failure.dart';
import '../../../core/storage/key_value_store.dart';
import '../../generator/domain/entities/folder.dart';
import '../../generator/domain/entities/generation_status.dart';
import '../../generator/domain/entities/music_track.dart';

/// Local metadata persistence (Hive CE via [KeyValueStore]): caches the
/// library, folder list and downloaded audio file mapping.
class LocalLibraryStore {
  LocalLibraryStore(this._store);

  final KeyValueStore _store;

  static const String tracksKey = 'library.tracks';
  static const String foldersKey = 'library.folders';
  static const String localFilesKey = 'library.local_files';

  Future<List<MusicTrack>> loadTracks() async {
    try {
      final raw = await _store.read(tracksKey);
      if (raw == null || raw.isEmpty) return const <MusicTrack>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <MusicTrack>[];
      final tracks = <MusicTrack>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        try {
          tracks.add(_trackFromJson(Map<String, dynamic>.from(entry)));
        } catch (_) {
          // Skip corrupt entries instead of losing the whole cache.
        }
      }
      return tracks;
    } catch (_) {
      return const <MusicTrack>[];
    }
  }

  Future<void> saveTracks(List<MusicTrack> tracks) async {
    try {
      final encoded = jsonEncode(tracks.map(_trackToJson).toList());
      await _store.write(tracksKey, encoded);
    } catch (error) {
      throw StorageFailure('Bibliothek konnte nicht gespeichert werden: $error');
    }
  }

  Future<FolderList> loadFolders() async {
    try {
      final raw = await _store.read(foldersKey);
      if (raw == null || raw.isEmpty) return const FolderList();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const FolderList();
      final map = Map<String, dynamic>.from(decoded);
      final rawFolders = map['folders'];
      final folders = <Folder>[];
      if (rawFolders is List) {
        for (final entry in rawFolders) {
          if (entry is! Map) continue;
          final f = Map<String, dynamic>.from(entry);
          final id = f['id']?.toString();
          if (id == null || id.isEmpty) continue;
          folders.add(
            Folder(
              id: id,
              name: f['name']?.toString() ?? '',
              count: (f['count'] as num?)?.toInt() ?? 0,
            ),
          );
        }
      }
      return FolderList(
        folders: folders,
        allCount: (map['all'] as num?)?.toInt() ?? 0,
        noneCount: (map['none'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return const FolderList();
    }
  }

  Future<void> saveFolders(FolderList folders) async {
    try {
      final encoded = jsonEncode(<String, dynamic>{
        'folders': folders.folders
            .map(
              (f) => <String, dynamic>{
                'id': f.id,
                'name': f.name,
                'count': f.count,
              },
            )
            .toList(),
        'all': folders.allCount,
        'none': folders.noneCount,
      });
      await _store.write(foldersKey, encoded);
    } catch (error) {
      throw StorageFailure('Ordner konnten nicht gespeichert werden: $error');
    }
  }

  Future<Map<String, String>> loadLocalFiles() async {
    try {
      final raw = await _store.read(localFilesKey);
      if (raw == null || raw.isEmpty) return <String, String>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, String>{};
      final result = <String, String>{};
      decoded.forEach((key, value) {
        if (value != null) result[key.toString()] = value.toString();
      });
      return result;
    } catch (_) {
      return <String, String>{};
    }
  }

  Future<void> saveLocalFiles(Map<String, String> files) async {
    try {
      await _store.write(localFilesKey, jsonEncode(files));
    } catch (error) {
      throw StorageFailure(
        'Lokale Dateizuordnung konnte nicht gespeichert werden: $error',
      );
    }
  }

  Future<void> clearCache() async {
    await _store.delete(tracksKey);
    await _store.delete(foldersKey);
  }

  static Map<String, dynamic> _trackToJson(MusicTrack track) {
    return <String, dynamic>{
      'id': track.id,
      'title': track.title,
      'prompt': track.prompt,
      'status': track.status.name,
      'audioUrl': track.audioUrl?.toString(),
      'localFilePath': track.localFilePath,
      'durationMs': track.duration?.inMilliseconds,
      'createdAt': track.createdAt.toIso8601String(),
      'caption': track.caption,
      'lyrics': track.lyrics,
      'message': track.message,
      'favorite': track.favorite,
      'letter': track.letter,
      'folderId': track.folderId,
      'style': track.style,
      'vocalLanguage': track.vocalLanguage,
      'bpm': track.bpm,
      'keyscale': track.keyscale,
    };
  }

  static MusicTrack _trackFromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString();
    if (id == null || id.isEmpty) {
      throw const FormatException('Track ohne id.');
    }
    final statusName = json['status']?.toString();
    final status = GenerationStatus.values.firstWhere(
      (value) => value.name == statusName,
      orElse: () => GenerationStatus.failed,
    );
    final durationMs = json['durationMs'];
    final audioUrlRaw = json['audioUrl']?.toString();
    final createdAtRaw = json['createdAt']?.toString();
    return MusicTrack(
      id: id,
      title: json['title']?.toString() ?? '',
      prompt: json['prompt']?.toString() ?? '',
      status: status,
      audioUrl: audioUrlRaw == null || audioUrlRaw.isEmpty
          ? null
          : Uri.tryParse(audioUrlRaw),
      localFilePath: json['localFilePath']?.toString(),
      duration: durationMs is num
          ? Duration(milliseconds: durationMs.toInt())
          : null,
      createdAt:
          (createdAtRaw == null ? null : DateTime.tryParse(createdAtRaw)) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      caption: json['caption']?.toString(),
      lyrics: json['lyrics']?.toString(),
      message: json['message']?.toString(),
      favorite: json['favorite'] == true,
      letter: json['letter']?.toString(),
      folderId: json['folderId']?.toString(),
      style: json['style']?.toString(),
      vocalLanguage: json['vocalLanguage']?.toString(),
      bpm: (json['bpm'] as num?)?.toDouble(),
      keyscale: json['keyscale']?.toString(),
    );
  }
}
