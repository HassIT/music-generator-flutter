import 'dart:io';

import 'package:dio/dio.dart';

import '../../../../core/error/failure.dart';
import '../../domain/entities/generate_request.dart';
import '../dto/folder_dto.dart';
import '../dto/generate_request_dto.dart';
import '../dto/generate_response_dto.dart';
import '../dto/queue_dto.dart';
import '../dto/song_dto.dart';

/// Result of downloading an audio file.
class DownloadedAudio {
  const DownloadedAudio({required this.file, this.suggestedFilename});

  final File file;
  final String? suggestedFilename;
}

/// Remote data source for the Music Generator backend. Endpoints and payloads
/// mirror the iOS `APIClient.swift` (which talks to the Music Generator web app
/// / desktop app over the local network).
class MusicRemoteDataSource {
  // ignore: prefer_initializing_formals
  MusicRemoteDataSource({required this._dio});

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      throw Failure.fromDioException(error);
    } on Failure {
      rethrow;
    } catch (error) {
      throw ParseFailure('Ungültige Server-Antwort: $error');
    }
  }

  Map<String, dynamic> _asMap(Object? data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const FormatException('Antwort ist kein JSON-Objekt.');
  }

  SongDto _parseSong(Object? data) {
    return SongDto.fromJson(_asMap(data));
  }

  Future<List<SongDto>> fetchSongs({
    String search = '',
    bool favorites = false,
    String folder = '',
  }) {
    return _guard(() async {
      final query = <String, dynamic>{};
      if (search.isNotEmpty) query['q'] = search;
      if (favorites) query['favorites'] = 'true';
      if (folder.isNotEmpty) query['folder'] = folder;
      final response = await _dio.get<dynamic>(
        '/api/songs',
        queryParameters: query.isEmpty ? null : query,
      );
      final data = response.data;
      if (data is! List) {
        throw const FormatException('Song-Liste erwartet.');
      }
      return data.map(_parseSong).toList();
    });
  }

  Future<FolderListDto> fetchFolders() {
    return _guard(() async {
      final response = await _dio.get<dynamic>('/api/folders');
      return FolderListDto.fromJson(_asMap(response.data));
    });
  }

  Future<QueueStateDto> fetchQueue() {
    return _guard(() async {
      final response = await _dio.get<dynamic>('/api/queue');
      return QueueStateDto.fromJson(_asMap(response.data));
    });
  }

  Future<GenerateResponseDto> generate(GenerateRequest request) {
    return _guard(() async {
      final response = await _dio.post<dynamic>(
        '/api/generate',
        data: GenerateRequestDto.toJson(request),
      );
      return GenerateResponseDto.fromJson(_asMap(response.data));
    });
  }

  Future<SongDto> fetchSong(String id) {
    return _guard(() async {
      final response = await _dio.get<dynamic>(
        '/api/songs/${Uri.encodeComponent(id)}',
      );
      return _parseSong(response.data);
    });
  }

  Future<SongDto> patchSong(String id, Map<String, dynamic> body) {
    return _guard(() async {
      final response = await _dio.patch<dynamic>(
        '/api/songs/${Uri.encodeComponent(id)}',
        data: body,
      );
      return _parseSong(response.data);
    });
  }

  Future<SongDto> retrySong(String id) {
    return _guard(() async {
      final response = await _dio.post<dynamic>(
        '/api/songs/${Uri.encodeComponent(id)}/retry',
      );
      return _parseSong(response.data);
    });
  }

  Future<void> deleteSong(String id) {
    return _guard(() async {
      await _dio.delete<dynamic>('/api/songs/${Uri.encodeComponent(id)}');
    });
  }

  Future<FolderDto> createFolder(String name) {
    return _guard(() async {
      final response = await _dio.post<dynamic>(
        '/api/folders',
        data: <String, dynamic>{'name': name},
      );
      final map = _asMap(response.data);
      final id = map['id']?.toString();
      if (id == null || id.isEmpty) {
        throw const FormatException('Ordner-Antwort enthält keine id.');
      }
      return FolderDto(
        id: id,
        name: map['name']?.toString() ?? name,
        count: 0,
      );
    });
  }

  Future<DownloadedAudio> downloadAudio(
    String id,
    File target, {
    void Function(int received, int? total)? onProgress,
  }) {
    return _guard(() async {
      final response = await _dio.download(
        '/api/songs/${Uri.encodeComponent(id)}/audio',
        target.path,
        queryParameters: const <String, dynamic>{'download': 'true'},
        options: Options(receiveTimeout: const Duration(minutes: 2)),
        onReceiveProgress: onProgress,
      );
      final disposition = response.headers.value('content-disposition');
      return DownloadedAudio(
        file: target,
        suggestedFilename: parseFilenameFromDisposition(disposition),
      );
    });
  }

  /// Extracts the filename from a `Content-Disposition` header.
  static String? parseFilenameFromDisposition(String? header) {
    if (header == null || header.trim().isEmpty) return null;
    final starMatch = RegExp(
      r"filename\*\s*=\s*(?:UTF-8''|utf-8'')?([^;]+)",
      caseSensitive: false,
    ).firstMatch(header);
    if (starMatch != null) {
      final decoded = Uri.decodeComponent(starMatch.group(1)!.trim());
      return _sanitizeFilename(decoded);
    }
    final match = RegExp(
      r'filename\s*=\s*"?([^";]+)"?',
      caseSensitive: false,
    ).firstMatch(header);
    if (match == null) return null;
    return _sanitizeFilename(match.group(1)!.trim());
  }

  static String? _sanitizeFilename(String raw) {
    final base = raw.split(RegExp(r'[/\\]')).last.trim();
    if (base.isEmpty || base == '.' || base == '..') return null;
    return base;
  }
}
