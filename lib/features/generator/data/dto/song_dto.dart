import '../../domain/entities/generation_status.dart';
import '../../domain/entities/music_track.dart';

/// Optional metadata from `result_meta` of a song.
class SongMetaDto {
  const SongMetaDto({
    this.duration,
    this.bpm,
    this.keyscale,
    this.vocalLanguage,
  });

  factory SongMetaDto.fromJson(Map<String, dynamic> json) {
    return SongMetaDto(
      duration: _asDouble(json['duration']),
      bpm: _asDouble(json['bpm']),
      keyscale: _asString(json['keyscale']),
      vocalLanguage: _asString(json['vocal_language']),
    );
  }

  final double? duration;
  final double? bpm;
  final String? keyscale;
  final String? vocalLanguage;
}

/// DTO for a song returned by `GET /api/songs`, `GET /api/songs/{id}` and
/// `PATCH /api/songs/{id}` (matches the iOS `Song` model).
class SongDto {
  const SongDto({
    required this.id,
    this.title,
    required this.caption,
    this.lyrics,
    required this.status,
    this.message,
    this.favorite = false,
    this.letter,
    this.url,
    this.folderId,
    required this.createdAt,
    this.resultMeta,
    this.style,
    this.prompt,
  });

  factory SongDto.fromJson(Map<String, dynamic> json) {
    final id = _asString(json['id']);
    if (id == null || id.isEmpty) {
      throw const FormatException('Song JSON enthält keine id.');
    }

    final metaRaw = json['result_meta'];
    final SongMetaDto? meta = metaRaw is Map
        ? SongMetaDto.fromJson(Map<String, dynamic>.from(metaRaw))
        : null;

    final paramsRaw = json['params'];
    String? style;
    String? prompt;
    if (paramsRaw is Map) {
      style = _asString(paramsRaw['style']);
      prompt = _asString(paramsRaw['prompt']);
    }

    return SongDto(
      id: id,
      title: _asString(json['title']),
      caption: _asString(json['caption']) ?? '',
      lyrics: _asString(json['lyrics']),
      status: _asString(json['status']) ?? 'queued',
      message: _asString(json['message']),
      favorite: _asBool(json['favorite']),
      letter: _asString(json['letter']),
      url: _asString(json['url']),
      folderId: _asString(json['folder_id']),
      createdAt: _asString(json['created_at']) ?? '',
      resultMeta: meta,
      style: style,
      prompt: prompt,
    );
  }

  final String id;
  final String? title;
  final String caption;
  final String? lyrics;
  final String status;
  final String? message;
  final bool favorite;
  final String? letter;
  final String? url;
  final String? folderId;
  final String createdAt;
  final SongMetaDto? resultMeta;
  final String? style;
  final String? prompt;

  MusicTrack toEntity({String baseUrl = ''}) {
    final trimmedTitle = title?.trim() ?? '';
    final captionText = caption.trim();
    final styleText = style?.trim() ?? '';
    final promptText = prompt?.trim() ?? '';
    final description = captionText.isNotEmpty
        ? captionText
        : [styleText, promptText].where((part) => part.isNotEmpty).join(', ');

    final durationSeconds = resultMeta?.duration;
    final Duration? duration = durationSeconds != null && durationSeconds.isFinite
        ? Duration(milliseconds: (durationSeconds * 1000).round())
        : null;

    final (double? bpm, String? keyscale) = (
      resultMeta?.bpm,
      resultMeta?.keyscale,
    );

    return MusicTrack(
      id: id,
      title: trimmedTitle.isNotEmpty ? trimmedTitle : description,
      prompt: description,
      status: GenerationStatus.fromBackend(status),
      audioUrl: resolveAudioUrl(baseUrl, url),
      duration: duration,
      createdAt:
          DateTime.tryParse(createdAt) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      caption: captionText.isEmpty ? null : captionText,
      lyrics: lyrics,
      message: message,
      favorite: favorite,
      letter: letter,
      folderId: folderId,
      style: styleText.isEmpty ? null : styleText,
      vocalLanguage: resultMeta?.vocalLanguage,
      bpm: bpm,
      keyscale: keyscale,
    );
  }

  /// Resolves the relative audio URL returned by the backend
  /// (`/api/songs/{id}/audio`) against [baseUrl].
  static Uri? resolveAudioUrl(String baseUrl, String? rawUrl) {
    final value = rawUrl?.trim();
    if (value == null || value.isEmpty) return null;
    final parsed = Uri.tryParse(value);
    if (parsed == null) return null;
    if (parsed.hasScheme) return parsed;
    final base = Uri.tryParse(baseUrl.trim());
    if (base == null || !base.hasScheme) return parsed;
    final path = value.startsWith('/') ? value : '/$value';
    return base.resolve(path);
  }
}

String? _asString(Object? value) {
  if (value is String) return value;
  if (value == null) return null;
  return value.toString();
}

double? _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

bool _asBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.toLowerCase();
    return lower == 'true' || lower == '1';
  }
  return false;
}
