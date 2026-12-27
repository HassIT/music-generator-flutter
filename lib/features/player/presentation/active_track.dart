import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../generator/domain/entities/music_track.dart';
import '../../library/presentation/providers/library_controller.dart';
import 'providers/player_controller.dart';

/// Returns the freshest version of the currently playing track: library
/// updates (rename, favourite, download) are reflected immediately.
MusicTrack? activeTrackFrom(WidgetRef ref) {
  final current = ref.watch(
    playerControllerProvider.select((state) => state.current),
  );
  if (current == null) return null;
  final tracks = ref.watch(
    libraryControllerProvider.select((state) => state.tracks),
  );
  for (final track in tracks) {
    if (track.id == current.id) return track;
  }
  return current;
}
