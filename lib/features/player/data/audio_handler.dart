import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/error/failure.dart';
import '../../generator/domain/entities/music_track.dart';

/// Single `just_audio` player wrapped in an `audio_service` handler so
/// playback continues in the background with lock-screen / notification
/// controls.
///
/// The underlying [AudioPlayer] is disposed deterministically in [dispose],
/// which is wired to the provider lifecycle in `PlayerController`.
class MusicAudioHandler extends BaseAudioHandler with SeekHandler {
  MusicAudioHandler({AudioPlayer? player})
    : _player = player ?? AudioPlayer() {
    unawaited(_configureSession());

    _subscriptions.add(
      _player.playbackEventStream.listen(
        (_) => _broadcastState(),
        onError: (Object error, StackTrace _) {
          _emitError(friendlyMessage(error));
        },
      ),
    );
    _subscriptions.add(
      _player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          _handleCompleted();
        }
        _broadcastState();
      }),
    );
    _subscriptions.add(
      _player.errorStream.listen((error) {
        _emitError(error.message ?? 'Wiedergabe fehlgeschlagen.');
      }),
    );
  }

  final AudioPlayer _player;
  final List<StreamSubscription<dynamic>> _subscriptions =
      <StreamSubscription<dynamic>>[];
  final StreamController<MusicTrack?> _trackController =
      StreamController<MusicTrack?>.broadcast();
  final StreamController<String> _errorController =
      StreamController<String>.broadcast();

  List<MusicTrack> _tracks = const <MusicTrack>[];
  int _index = -1;
  int _playRequest = 0;
  bool _disposed = false;
  bool _handlingCompleted = false;
  Map<String, String> _headers = const <String, String>{};

  Stream<Duration> get positionStream => _player.positionStream;

  Stream<PlayerState> get justAudioStateStream => _player.playerStateStream;

  Stream<Duration?> get durationStream => _player.durationStream;

  Stream<MusicTrack?> get trackStream => _trackController.stream;

  Stream<String> get errorStream => _errorController.stream;

  MusicTrack? get currentTrack =>
      (_index >= 0 && _index < _tracks.length) ? _tracks[_index] : null;

  Future<void> _configureSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (_) {
      // Audio session configuration is best-effort (not available in tests).
    }
  }

  MediaItem _mediaItem(MusicTrack track) {
    return MediaItem(
      id: track.id,
      title: track.displayTitle,
      album: track.prompt.isEmpty ? null : track.prompt,
      artist: 'Music Generator',
      duration: track.duration,
    );
  }

  void _emitTrack(MusicTrack? track) {
    if (!_trackController.isClosed) _trackController.add(track);
  }

  void _emitError(String message) {
    if (!_errorController.isClosed) _errorController.add(message);
  }

  /// Plays [track] and remembers [playlist] for next/previous navigation.
  Future<void> playTrack(
    MusicTrack track,
    List<MusicTrack> playlist, {
    Map<String, String> headers = const <String, String>{},
  }) async {
    final playable = playlist.where((entry) => entry.isPlayable).toList();
    var targetIndex = playable.indexWhere((entry) => entry.id == track.id);
    if (targetIndex < 0) {
      if (!track.isPlayable) {
        _emitError('Dieser Song ist noch nicht fertig.');
        return;
      }
      playable.insert(0, track);
      targetIndex = 0;
    }

    _tracks = List<MusicTrack>.unmodifiable(playable);
    _index = targetIndex;
    _headers = Map<String, String>.unmodifiable(headers);

    queue.add(_tracks.map(_mediaItem).toList());
    mediaItem.add(_mediaItem(track));
    _emitTrack(track);
    _broadcastState();
    await _loadAndPlay(track);
  }

  Future<void> _loadAndPlay(MusicTrack track) async {
    final requestId = ++_playRequest;
    try {
      final localPath = track.localFilePath;
      final Duration? resolvedDuration;
      if (localPath != null && await File(localPath).exists()) {
        resolvedDuration = await _player.setFilePath(localPath);
      } else if (track.audioUrl != null) {
        resolvedDuration = await _player.setAudioSource(
          AudioSource.uri(
            track.audioUrl!,
            headers: _headers.isEmpty ? null : _headers,
          ),
        );
      } else {
        throw const AudioFailure('Keine Audiodatei verfügbar.');
      }

      if (_disposed || requestId != _playRequest) return;
      if (resolvedDuration != null && resolvedDuration > Duration.zero) {
        mediaItem.add(_mediaItem(track).copyWith(duration: resolvedDuration));
      }
      unawaited(_player.play());
    } catch (error) {
      if (_disposed || requestId != _playRequest) return;
      _emitError(friendlyMessage(error));
      try {
        await _player.pause();
      } catch (_) {
        // ignore
      }
    }
    _broadcastState();
  }

  Future<void> toggle() async {
    if (_index < 0) return;
    if (_player.playing) {
      await _player.pause();
    } else {
      unawaited(_player.play());
    }
  }

  Future<void> setVolume(double volume) async {
    await _player.setVolume(volume.clamp(0.0, 1.0));
  }

  /// Updates the metadata of a track without interrupting playback.
  void refreshTrack(MusicTrack updated) {
    final idx = _tracks.indexWhere((entry) => entry.id == updated.id);
    if (idx >= 0) {
      final nextTracks = List<MusicTrack>.of(_tracks);
      nextTracks[idx] = updated;
      _tracks = List<MusicTrack>.unmodifiable(nextTracks);
      final items = List<MediaItem>.of(queue.value);
      if (idx < items.length) {
        items[idx] = _mediaItem(updated);
        queue.add(items);
      }
    }
    final current = currentTrack;
    if (current != null && current.id == updated.id) {
      mediaItem.add(_mediaItem(updated));
      _emitTrack(updated);
    }
  }

  /// Stops playback and clears the current track/queue.
  Future<void> clear() async {
    _playRequest++;
    _tracks = const <MusicTrack>[];
    _index = -1;
    await _player.stop();
    queue.add(const <MediaItem>[]);
    mediaItem.add(null);
    _emitTrack(null);
    _broadcastState();
  }

  void _handleCompleted() {
    if (_handlingCompleted) return;
    _handlingCompleted = true;
    scheduleMicrotask(() async {
      _handlingCompleted = false;
      if (_disposed) return;
      final current = currentTrack;
      if (current == null) return;
      if (_index + 1 < _tracks.length) {
        await skipToNext();
      } else {
        try {
          await _player.pause();
        } catch (_) {
          // ignore
        }
        _broadcastState();
      }
    });
  }

  @override
  Future<void> play() async {
    if (_index < 0) return;
    await _player.play();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => clear();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() => _step(1);

  @override
  Future<void> skipToPrevious() async {
    if (_player.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
      return;
    }
    await _step(-1);
  }

  Future<void> _step(int delta) async {
    if (_tracks.isEmpty || _index < 0) return;
    final next = _index + delta;
    if (next < 0 || next >= _tracks.length) {
      await _player.pause();
      _broadcastState();
      return;
    }
    _index = next;
    final track = _tracks[_index];
    mediaItem.add(_mediaItem(track));
    _emitTrack(track);
    _broadcastState();
    await _loadAndPlay(track);
  }

  void _broadcastState() {
    if (_disposed) return;
    final playing = _player.playing;
    playbackState.add(
      PlaybackState(
        controls: <MediaControl>[
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
        ],
        androidCompactActionIndices: const <int>[0, 1, 2],
        systemActions: const <MediaAction>{MediaAction.seek},
        processingState: _mapProcessingState(_player.processingState),
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _index >= 0 ? _index : null,
      ),
    );
  }

  AudioProcessingState _mapProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  /// Releases all subscriptions and disposes the underlying [AudioPlayer].
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _playRequest++;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _trackController.close();
    await _errorController.close();
    await _player.dispose();
  }
}
