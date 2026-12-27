import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' show ProcessingState;

import '../../../../core/providers.dart';
import '../../../../core/storage/key_value_store.dart';
import '../../../generator/domain/entities/music_track.dart';
import '../../data/audio_handler.dart';
import '../../domain/entities/player_state.dart';

/// Bridges the [MusicAudioHandler] streams to Riverpod state and exposes
/// playback commands.
class PlayerController extends Notifier<PlayerState> {
  late final MusicAudioHandler _handler;

  static const String _volumeKey = 'player.volume';

  @override
  PlayerState build() {
    final handler = ref.read(audioHandlerProvider);
    _handler = handler;

    final subscriptions = <StreamSubscription<dynamic>>[];

    subscriptions.add(
      handler.trackStream.listen((track) {
        if (!ref.mounted) return;
        if (track == null) {
          state = state.copyWith(
            current: null,
            isPlaying: false,
            isLoading: false,
            position: Duration.zero,
            duration: Duration.zero,
          );
        } else {
          state = state.copyWith(
            current: track,
            position: Duration.zero,
            duration: track.duration ?? Duration.zero,
          );
        }
      }),
    );

    subscriptions.add(
      handler.justAudioStateStream.listen((playerState) {
        if (!ref.mounted) return;
        final loading =
            playerState.processingState == ProcessingState.loading ||
            playerState.processingState == ProcessingState.buffering;
        state = state.copyWith(
          isPlaying: playerState.playing,
          isLoading: loading,
        );
      }),
    );

    subscriptions.add(
      handler.positionStream.listen((position) {
        if (!ref.mounted) return;
        state = state.copyWith(position: position);
      }),
    );

    subscriptions.add(
      handler.durationStream.listen((duration) {
        if (!ref.mounted) return;
        if (duration != null && duration > Duration.zero) {
          state = state.copyWith(duration: duration);
        }
      }),
    );

    subscriptions.add(
      handler.errorStream.listen((message) {
        if (!ref.mounted) return;
        state = state.copyWith(error: message, isPlaying: false);
      }),
    );

    unawaited(_restoreVolume());

    ref.onDispose(() {
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
      unawaited(handler.dispose());
    });

    return const PlayerState();
  }

  Future<void> _restoreVolume() async {
    try {
      final raw = await ref.read(keyValueStoreProvider).read(_volumeKey);
      final value = raw == null ? null : double.tryParse(raw);
      if (value == null || !ref.mounted) return;
      final clamped = value.clamp(0.0, 1.0);
      state = state.copyWith(volume: clamped);
      await _handler.setVolume(clamped);
    } catch (_) {
      // ignore
    }
  }

  /// Plays [track] using [playlist] as the next/previous queue.
  Future<void> playTrack(MusicTrack track, List<MusicTrack> playlist) async {
    if (!track.isPlayable) {
      state = state.copyWith(error: 'Dieser Song ist noch nicht fertig.');
      return;
    }
    final playable = playlist.where((entry) => entry.isPlayable).toList();
    if (!playable.any((entry) => entry.id == track.id)) {
      playable.insert(0, track);
    }
    state = state.copyWith(
      current: track,
      queue: List<MusicTrack>.unmodifiable(playable),
      error: null,
      position: Duration.zero,
      duration: track.duration ?? Duration.zero,
      isLoading: true,
    );
    final headers = ref.read(musicRepositoryProvider).audioHeaders;
    await _handler.playTrack(track, playable, headers: headers);
  }

  Future<void> toggle() async {
    if (state.current == null) return;
    await _handler.toggle();
  }

  Future<void> seek(Duration position) async {
    if (state.current == null) return;
    final clamped = position.isNegative
        ? Duration.zero
        : (state.duration > Duration.zero && position > state.duration
              ? state.duration
              : position);
    state = state.copyWith(position: clamped);
    await _handler.seek(clamped);
  }

  Future<void> next() async {
    if (state.current == null) return;
    await _handler.skipToNext();
  }

  Future<void> previous() async {
    if (state.current == null) return;
    await _handler.skipToPrevious();
  }

  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    state = state.copyWith(volume: clamped);
    await _handler.setVolume(clamped);
    try {
      await ref.read(keyValueStoreProvider).write(_volumeKey, '$clamped');
    } catch (_) {
      // Volume persistence is best-effort.
    }
  }

  /// Updates title/favourite/folder/download state of the playing track and
  /// queue entries without interrupting playback.
  void refreshTrack(MusicTrack updated) {
    MusicTrack replace(MusicTrack track) =>
        track.id == updated.id ? updated : track;
    final current = state.current;
    final nextQueue = state.queue.map(replace).toList(growable: false);
    state = state.copyWith(
      current: current?.id == updated.id ? updated : current,
      queue: nextQueue,
    );
    _handler.refreshTrack(updated);
  }

  Future<void> clear() async {
    await _handler.clear();
    state = state.copyWith(
      current: null,
      queue: const <MusicTrack>[],
      isPlaying: false,
      isLoading: false,
      position: Duration.zero,
      duration: Duration.zero,
      error: null,
    );
  }

  void clearError() {
    state = state.copyWith(error: null);
  }
}

final playerControllerProvider =
    NotifierProvider<PlayerController, PlayerState>(PlayerController.new);
