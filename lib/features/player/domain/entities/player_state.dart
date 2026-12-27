import '../../../generator/domain/entities/music_track.dart';

const Object _unset = Object();

/// Immutable playback state exposed to the UI.
class PlayerState {
  const PlayerState({
    this.current,
    this.queue = const <MusicTrack>[],
    this.isPlaying = false,
    this.isLoading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 1.0,
    this.error,
  });

  final MusicTrack? current;
  final List<MusicTrack> queue;
  final bool isPlaying;
  final bool isLoading;
  final Duration position;
  final Duration duration;

  /// App volume (0…1), independent of hardware volume keys.
  final double volume;
  final String? error;

  bool get hasTrack => current != null;

  int get currentIndex {
    final track = current;
    if (track == null) return -1;
    return queue.indexWhere((entry) => entry.id == track.id);
  }

  bool get hasNext {
    final index = currentIndex;
    return index >= 0 && index < queue.length - 1;
  }

  bool get hasPrevious {
    final index = currentIndex;
    if (index < 0) return false;
    return index > 0 || position > Duration.zero;
  }

  double get progress {
    if (duration.inMilliseconds <= 0) return 0;
    final value = position.inMilliseconds / duration.inMilliseconds;
    return value.clamp(0.0, 1.0);
  }

  PlayerState copyWith({
    Object? current = _unset,
    List<MusicTrack>? queue,
    bool? isPlaying,
    bool? isLoading,
    Duration? position,
    Duration? duration,
    double? volume,
    Object? error = _unset,
  }) {
    return PlayerState(
      current: identical(current, _unset)
          ? this.current
          : current as MusicTrack?,
      queue: queue ?? this.queue,
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      volume: volume ?? this.volume,
      error: identical(error, _unset) ? this.error : error as String?,
    );
  }
}
