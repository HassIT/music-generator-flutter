import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/utils/format_time.dart';
import '../../../shared/widgets/bubble_slider.dart';
import '../../../shared/widgets/seek_bar.dart';
import '../../generator/domain/entities/music_track.dart';
import '../../library/presentation/providers/library_controller.dart';
import '../../library/presentation/providers/library_state.dart';
import '../domain/entities/player_state.dart';
import 'active_track.dart';
import 'providers/player_controller.dart';

/// Full-screen player shown as a modal bottom sheet.
class FullPlayer extends ConsumerStatefulWidget {
  const FullPlayer({super.key});

  @override
  ConsumerState<FullPlayer> createState() => _FullPlayerState();
}

class _FullPlayerState extends ConsumerState<FullPlayer> {
  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleDownload(MusicTrack track) async {
    final controller = ref.read(libraryControllerProvider.notifier);
    if (track.isDownloaded) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Vom Gerät entfernen?'),
          content: const Text('Auf dem Rechner bleibt der Song erhalten.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Entfernen'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      final ok = await controller.removeDownload(track);
      if (!mounted) return;
      _showMessage(
        ok
            ? 'Download entfernt.'
            : ref.read(libraryControllerProvider).error ?? 'Fehler',
      );
      return;
    }

    final updated = await controller.downloadTrack(track);
    if (!mounted) return;
    _showMessage(
      updated != null
          ? 'Aufs Gerät geladen.'
          : ref.read(libraryControllerProvider).error ??
                'Laden fehlgeschlagen.',
    );
  }

  Future<void> _share(MusicTrack track) async {
    final controller = ref.read(libraryControllerProvider.notifier);
    final path = await controller.shareTrack(track);
    if (!mounted) return;
    if (path == null) {
      _showMessage(
        ref.read(libraryControllerProvider).error ?? 'Teilen fehlgeschlagen.',
      );
      return;
    }
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path)],
          title: track.displayTitle,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage('Teilen fehlgeschlagen: $error');
    }
  }

  Future<void> _moveToFolder(MusicTrack track, String? folderId) async {
    final ok = await ref
        .read(libraryControllerProvider.notifier)
        .moveToFolder(track, folderId);
    if (!mounted) return;
    if (!ok) {
      _showMessage(
        ref.read(libraryControllerProvider).error ?? 'Verschieben fehlgeschlagen.',
      );
    }
  }

  Future<void> _createFolderAndMove(MusicTrack track) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Neuer Ordner'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Name'),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Anlegen'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null) return;
    final ok = await ref
        .read(libraryControllerProvider.notifier)
        .createFolderAndMove(track, name);
    if (!mounted) return;
    _showMessage(
      ok
          ? 'In „${name.trim()}“ verschoben.'
          : ref.read(libraryControllerProvider).error ?? 'Fehler',
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerControllerProvider);
    final library = ref.watch(libraryControllerProvider);
    final track = activeTrackFrom(ref) ?? player.current;
    final playerController = ref.read(playerControllerProvider.notifier);

    return Container(
      color: AppColors.bg,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Expanded(
              child: track == null
                  ? const Center(
                      child: Text(
                        'Kein Song ausgewählt.',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                      child: Column(
                        children: [
                          _artwork(),
                          const SizedBox(height: 18),
                          _titles(track),
                          const SizedBox(height: 12),
                          _ratingRow(track, library),
                          const SizedBox(height: 10),
                          SeekBar(
                            position: player.position,
                            duration: player.duration,
                            onSeek: playerController.seek,
                          ),
                          const SizedBox(height: 6),
                          _controls(player, playerController),
                          const SizedBox(height: 14),
                          _volumeBar(player, playerController),
                          const SizedBox(height: 12),
                          _actionsRow(track, library),
                          if (player.isLoading)
                            const Padding(
                              padding: EdgeInsets.only(top: 10),
                              child: LinearProgressIndicator(minHeight: 2),
                            ),
                          if (player.error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                player.error!,
                                style: const TextStyle(
                                  color: AppColors.error,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          if (track.visibleLyrics != null) ...[
                            const SizedBox(height: 18),
                            _lyrics(track.visibleLyrics!),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _artwork() {
    return Container(
      width: 150,
      height: 150,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.brand, Color(0xFF6D5E47)],
        ),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.graphic_eq_rounded,
        size: 76,
        color: AppColors.bg,
      ),
    );
  }

  Widget _titles(MusicTrack track) {
    final hasSeparateTitle =
        track.prompt.trim().isNotEmpty &&
        track.title.trim() != track.prompt.trim();
    return Column(
      children: [
        Text(
          track.displayTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.text,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (hasSeparateTitle) ...[
          const SizedBox(height: 6),
          Text(
            track.prompt,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ],
        if (track.duration != null) ...[
          const SizedBox(height: 4),
          Text(
            formatDuration(track.duration!),
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ],
      ],
    );
  }

  Widget _ratingRow(MusicTrack track, LibraryState library) {
    final folderName = library.folders.folderName(track.folderId);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _ToolButton(
          active: track.favorite,
          onPressed: () =>
              ref.read(libraryControllerProvider.notifier).toggleFavorite(track),
          child: Icon(
            track.favorite ? Icons.star : Icons.star_border,
            size: 24,
            color: track.favorite ? AppColors.gold : AppColors.text,
          ),
        ),
        const SizedBox(width: 12),
        PopupMenuButton<String>(
          tooltip: 'Ordner: $folderName, verschieben',
          color: AppColors.panel,
          onSelected: (value) {
            if (value == '__new__') {
              _createFolderAndMove(track);
            } else if (value == '__unsorted__') {
              _moveToFolder(track, null);
            } else {
              _moveToFolder(track, value);
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem<String>(
              value: '__unsorted__',
              child: Row(
                children: [
                  Icon(
                    track.folderId == null ? Icons.check : Icons.inbox,
                    size: 18,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 10),
                  const Text('Unsortiert'),
                ],
              ),
            ),
            ...library.folders.folders.map(
              (folder) => PopupMenuItem<String>(
                value: folder.id,
                child: Row(
                  children: [
                    Icon(
                      track.folderId == folder.id
                          ? Icons.check
                          : Icons.folder_outlined,
                      size: 18,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 10),
                    Text(folder.name),
                  ],
                ),
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem<String>(
              value: '__new__',
              child: Row(
                children: [
                  Icon(
                    Icons.create_new_folder_outlined,
                    size: 18,
                    color: AppColors.muted,
                  ),
                  SizedBox(width: 10),
                  Text('Neuer Ordner …'),
                ],
              ),
            ),
          ],
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.folder_outlined,
                  size: 18,
                  color: AppColors.text,
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    folderName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _controls(PlayerState player, PlayerController controller) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Zurück',
          iconSize: 34,
          color: AppColors.text,
          onPressed: player.current == null ? null : controller.previous,
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        const SizedBox(width: 20),
        IconButton(
          tooltip: player.isPlaying ? 'Pause' : 'Abspielen',
          iconSize: 70,
          padding: EdgeInsets.zero,
          color: AppColors.logoText,
          onPressed: player.current == null ? null : controller.toggle,
          icon: Icon(
            player.isPlaying
                ? Icons.pause_circle_filled_rounded
                : Icons.play_circle_filled_rounded,
          ),
        ),
        const SizedBox(width: 20),
        IconButton(
          tooltip: 'Vor',
          iconSize: 34,
          color: AppColors.text,
          onPressed: player.hasNext ? controller.next : null,
          icon: const Icon(Icons.skip_next_rounded),
        ),
      ],
    );
  }

  Widget _volumeBar(PlayerState player, PlayerController controller) {
    return Row(
      children: [
        const Icon(Icons.volume_mute, color: AppColors.muted, size: 20),
        Expanded(
          child: BubbleSlider(
            value: player.volume * 100,
            min: 0,
            max: 100,
            step: 1,
            label: 'Lautstärke',
            onChanged: (value) => controller.setVolume(value / 100),
          ),
        ),
        const Icon(Icons.volume_up, color: AppColors.muted, size: 20),
      ],
    );
  }

  Widget _actionsRow(MusicTrack track, LibraryState library) {
    final downloading = library.isDownloading(track.id);
    final progress = library.downloadProgress[track.id];
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _ToolButton(
              active: track.isDownloaded,
              onPressed: downloading ? null : () => _toggleDownload(track),
              child: downloading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 2,
                        color: AppColors.gold,
                      ),
                    )
                  : Icon(
                      track.isDownloaded
                          ? Icons.download_done_rounded
                          : Icons.download_rounded,
                      size: 22,
                      color: track.isDownloaded ? AppColors.gold : AppColors.text,
                    ),
            ),
            const SizedBox(width: 12),
            _ToolButton(
              onPressed: () => _share(track),
              child: const Icon(
                Icons.ios_share_rounded,
                size: 22,
                color: AppColors.text,
              ),
            ),
          ],
        ),
        if (downloading && progress != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(value: progress, minHeight: 2),
          ),
      ],
    );
  }

  Widget _lyrics(String lyrics) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'LYRICS',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            lyrics,
            style: const TextStyle(color: AppColors.muted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.child,
    required this.onPressed,
    this.active = false,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 54,
        height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? AppColors.gold : AppColors.border),
        ),
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}


