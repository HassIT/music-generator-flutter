import 'generation_status.dart';

const Object _unset = Object();

/// Returns a new list sorted by creation date, newest first. Ties keep their
/// original relative order.
List<MusicTrack> sortTracksNewestFirst(Iterable<MusicTrack> tracks) {
  final indexed = tracks.toList().asMap().entries.toList();
  indexed.sort((a, b) {
    final byDate = b.value.createdAt.compareTo(a.value.createdAt);
    if (byDate != 0) return byDate;
    return a.key.compareTo(b.key);
  });
  return indexed.map((entry) => entry.value).toList();
}

/// Domain entity for a song / generation result.
///
/// The required fields follow the Flutter specification. The optional fields
/// are ported from the iOS `Song` model (favourites, folders, lyrics, …).
class MusicTrack {
  const MusicTrack({
    required this.id,
    required this.title,
    required this.prompt,
    required this.status,
    this.audioUrl,
    this.localFilePath,
    this.duration,
    required this.createdAt,
    this.caption,
    this.lyrics,
    this.message,
    this.favorite = false,
    this.letter,
    this.folderId,
    this.style,
    this.vocalLanguage,
    this.bpm,
    this.keyscale,
  });

  final String id;
  final String title;
  final String prompt;
  final GenerationStatus status;
  final Uri? audioUrl;
  final String? localFilePath;
  final Duration? duration;
  final DateTime createdAt;

  /// Description/caption from the backend (style + prompt combined).
  final String? caption;
  final String? lyrics;
  final String? message;
  final bool favorite;

  /// Variant letter (A, B, C …) assigned by the backend for multi-variant jobs.
  final String? letter;
  final String? folderId;
  final String? style;
  final String? vocalLanguage;
  final double? bpm;
  final String? keyscale;

  /// Title shown in lists and the player: title or caption, plus variant letter.
  String get displayTitle {
    final base = title.trim().isNotEmpty ? title.trim() : prompt.trim();
    final safeBase = base.isEmpty ? 'Ohne Titel' : base;
    final variant = letter?.trim() ?? '';
    return variant.isEmpty ? safeBase : '$safeBase $variant';
  }

  /// Description line shown under the title when a separate title exists.
  String get description => prompt.trim();

  bool get isPlayable =>
      status == GenerationStatus.ready &&
      (audioUrl != null || (localFilePath?.isNotEmpty ?? false));

  bool get isDownloaded => (localFilePath?.isNotEmpty ?? false);

  /// Lyrics for display; pure instrumentals have none.
  String? get visibleLyrics {
    final value = lyrics?.trim();
    if (value == null || value.isEmpty) return null;
    if (value.toLowerCase() == '[instrumental]') return null;
    return value;
  }

  MusicTrack copyWith({
    String? id,
    String? title,
    String? prompt,
    GenerationStatus? status,
    Object? audioUrl = _unset,
    Object? localFilePath = _unset,
    Object? duration = _unset,
    DateTime? createdAt,
    Object? caption = _unset,
    Object? lyrics = _unset,
    Object? message = _unset,
    bool? favorite,
    Object? letter = _unset,
    Object? folderId = _unset,
    Object? style = _unset,
    Object? vocalLanguage = _unset,
    Object? bpm = _unset,
    Object? keyscale = _unset,
  }) {
    return MusicTrack(
      id: id ?? this.id,
      title: title ?? this.title,
      prompt: prompt ?? this.prompt,
      status: status ?? this.status,
      audioUrl: identical(audioUrl, _unset) ? this.audioUrl : audioUrl as Uri?,
      localFilePath: identical(localFilePath, _unset)
          ? this.localFilePath
          : localFilePath as String?,
      duration: identical(duration, _unset)
          ? this.duration
          : duration as Duration?,
      createdAt: createdAt ?? this.createdAt,
      caption: identical(caption, _unset) ? this.caption : caption as String?,
      lyrics: identical(lyrics, _unset) ? this.lyrics : lyrics as String?,
      message: identical(message, _unset) ? this.message : message as String?,
      favorite: favorite ?? this.favorite,
      letter: identical(letter, _unset) ? this.letter : letter as String?,
      folderId: identical(folderId, _unset)
          ? this.folderId
          : folderId as String?,
      style: identical(style, _unset) ? this.style : style as String?,
      vocalLanguage: identical(vocalLanguage, _unset)
          ? this.vocalLanguage
          : vocalLanguage as String?,
      bpm: identical(bpm, _unset) ? this.bpm : bpm as double?,
      keyscale: identical(keyscale, _unset)
          ? this.keyscale
          : keyscale as String?,
    );
  }

  @override
  String toString() => 'MusicTrack(id: $id, title: $title, status: $status)';
}
