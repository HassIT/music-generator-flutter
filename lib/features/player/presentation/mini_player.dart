import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../library/presentation/providers/library_controller.dart';
import 'active_track.dart';
import 'providers/player_controller.dart';

/// Compact player bar above the bottom navigation. Tapping it opens the
/// full player.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerControllerProvider);
    final track = activeTrackFrom(ref) ?? player.current;
    if (track == null) return const SizedBox.shrink();

    final playerController = ref.read(playerControllerProvider.notifier);
    final libraryController = ref.read(libraryControllerProvider.notifier);

    return Material(
      color: AppColors.panel,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: player.progress,
              minHeight: 2,
              backgroundColor: AppColors.border,
              color: AppColors.gold,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.graphic_eq,
                    color: AppColors.gold,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      track.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: track.favorite
                        ? 'Favorit entfernen'
                        : 'Als Favorit markieren',
                    onPressed: () => libraryController.toggleFavorite(track),
                    icon: Icon(
                      track.favorite ? Icons.star : Icons.star_border,
                      color: track.favorite ? AppColors.gold : AppColors.muted,
                      size: 20,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    tooltip: player.isPlaying ? 'Pause' : 'Abspielen',
                    onPressed: playerController.toggle,
                    icon: Icon(
                      player.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: AppColors.text,
                      size: 26,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    tooltip: 'Nächster Song',
                    onPressed: player.hasNext ? playerController.next : null,
                    icon: const Icon(
                      Icons.skip_next_rounded,
                      color: AppColors.text,
                      size: 24,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
