import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/utils/format_time.dart';
import '../../generator/domain/entities/folder.dart';
import '../../generator/domain/entities/generation_status.dart';
import '../../generator/domain/entities/music_track.dart';
import '../../player/presentation/providers/player_controller.dart';
import 'providers/library_controller.dart';
import 'providers/library_state.dart';

/// Library tab: search, favourite/folder filters, queue status and the list
/// of songs with play, rename, move, download, share, retry and delete actions.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, this.onOpenConnection});

  final VoidCallback? onOpenConnection;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  Timer? _queueTimer;

  @override
  void initState() {
    super.initState();
    _queueTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      unawaited(ref.read(libraryControllerProvider.notifier).pollQueue());
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queueTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      unawaited(
        ref.read(libraryControllerProvider.notifier).applyFilters(query: value),
      );
    });
    setState(() {});
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _rename(MusicTrack track) async {
    final controller = TextEditingController(text: track.displayTitle);
    final title = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Song umbenennen'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Titel'),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (title == null || !mounted) return;
    final ok = await ref
        .read(libraryControllerProvider.notifier)
        .rename(track, title);
    if (!mounted) return;
    if (!ok) {
      _showMessage(
        ref.read(libraryControllerProvider).error ?? 'Umbenennen fehlgeschlagen.',
      );
    }
  }

  Future<void> _delete(MusicTrack track) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Song löschen?'),
        content: Text(
          '„${track.displayTitle}“ wird vom Rechner und vom Gerät entfernt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await ref
        .read(libraryControllerProvider.notifier)
        .deleteTrack(track);
    if (!mounted) return;
    _showMessage(
      ok
          ? 'Song gelöscht.'
          : ref.read(libraryControllerProvider).error ?? 'Löschen fehlgeschlagen.',
    );
  }

  Future<void> _move(MusicTrack track, FolderList folders) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('In Ordner verschieben'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop('__none__'),
            child: Row(
              children: [
                Icon(
                  track.folderId == null ? Icons.check : Icons.inbox_outlined,
                  size: 18,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 10),
                const Text('Unsortiert'),
              ],
            ),
          ),
          ...folders.folders.map(
            (folder) => SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(folder.id),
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
          const Divider(),
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop('__new__'),
            child: const Row(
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
      ),
    );
    if (choice == null || !mounted) return;

    final controller = ref.read(libraryControllerProvider.notifier);
    if (choice == '__new__') {
      final nameController = TextEditingController();
      final name = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Neuer Ordner'),
          content: TextField(
            controller: nameController,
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
              onPressed: () =>
                  Navigator.of(dialogContext).pop(nameController.text),
              child: const Text('Anlegen'),
            ),
          ],
        ),
      );
      nameController.dispose();
      if (name == null || !mounted) return;
      final ok = await controller.createFolderAndMove(track, name);
      if (!mounted) return;
      _showMessage(
        ok
            ? 'In „${name.trim()}“ verschoben.'
            : ref.read(libraryControllerProvider).error ?? 'Fehler',
      );
      return;
    }

    final ok = await controller.moveToFolder(
      track,
      choice == '__none__' ? null : choice,
    );
    if (!mounted) return;
    if (!ok) {
      _showMessage(
        ref.read(libraryControllerProvider).error ?? 'Verschieben fehlgeschlagen.',
      );
    }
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
      if (confirmed != true || !mounted) return;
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
    final path = await ref
        .read(libraryControllerProvider.notifier)
        .shareTrack(track);
    if (!mounted) return;
    if (path == null) {
      _showMessage(
        ref.read(libraryControllerProvider).error ?? 'Teilen fehlgeschlagen.',
      );
      return;
    }
    try {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], title: track.displayTitle),
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage('Teilen fehlgeschlagen: $error');
    }
  }

  Future<void> _retry(MusicTrack track) async {
    final ok = await ref
        .read(libraryControllerProvider.notifier)
        .retryTrack(track);
    if (!mounted) return;
    if (!ok) {
      _showMessage(
        ref.read(libraryControllerProvider).error ?? 'Erneut versuchen fehlgeschlagen.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryControllerProvider);
    final controller = ref.read(libraryControllerProvider.notifier);
    final activeFilter = library.favoritesOnly || library.folder.isNotEmpty;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'BIBLIOTHEK',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 3,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Aktualisieren',
                    onPressed: library.loading ? null : () => controller.load(),
                    icon: const Icon(Icons.refresh, color: AppColors.text),
                  ),
                  if (widget.onOpenConnection != null)
                    IconButton(
                      tooltip: 'Verbindung',
                      onPressed: widget.onOpenConnection,
                      icon: const Icon(
                        Icons.settings_ethernet,
                        color: AppColors.text,
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Suchen',
                        prefixIcon: const Icon(
                          Icons.search,
                          size: 20,
                          color: AppColors.muted,
                        ),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Suche löschen',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                  unawaited(
                                    controller.applyFilters(query: ''),
                                  );
                                },
                                icon: const Icon(Icons.close, size: 18),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: library.favoritesOnly
                        ? 'Alle Songs zeigen'
                        : 'Nur Favoriten zeigen',
                    onPressed: () => controller.applyFilters(
                      favoritesOnly: !library.favoritesOnly,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: library.favoritesOnly
                          ? AppColors.gold.withValues(alpha: 0.18)
                          : AppColors.panel,
                      side: BorderSide(
                        color: library.favoritesOnly
                            ? AppColors.gold
                            : AppColors.border,
                      ),
                    ),
                    icon: Icon(
                      library.favoritesOnly ? Icons.star : Icons.star_border,
                      color: library.favoritesOnly
                          ? AppColors.gold
                          : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (library.folders.folders.isNotEmpty)
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  children: [
                    _folderChip(
                      label: 'Alle',
                      count: library.folders.allCount,
                      selected: library.folder.isEmpty,
                      onTap: () => controller.applyFilters(folder: ''),
                    ),
                    _folderChip(
                      label: 'Unsortiert',
                      count: library.folders.noneCount,
                      selected: library.folder == 'none',
                      onTap: () => controller.applyFilters(folder: 'none'),
                    ),
                    ...library.folders.folders.map(
                      (folder) => _folderChip(
                        label: folder.name,
                        count: folder.count,
                        selected: library.folder == folder.id,
                        onTap: () => controller.applyFilters(folder: folder.id),
                      ),
                    ),
                  ],
                ),
              ),
            if (library.queue.isBusy)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.panel,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _queueText(library),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (library.error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.error),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 18,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          library.error!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          controller.clearError();
                          unawaited(controller.load());
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.gold,
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('Erneut'),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: _buildList(library, activeFilter),
            ),
          ],
        ),
      ),
    );
  }

  String _queueText(LibraryState library) {
    final running = library.queue.current;
    final queued = library.queue.queued;
    final parts = <String>[];
    if (running != null) {
      final label = running.caption?.trim();
      parts.add(
        label == null || label.isEmpty
            ? 'Wird erzeugt …'
            : 'Wird erzeugt: $label',
      );
    }
    if (queued > 0) parts.add('$queued in der Warteschlange');
    return parts.join(' · ');
  }

  Widget _folderChip({
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.brand.withValues(alpha: 0.26)
                : AppColors.panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.gold : AppColors.border,
            ),
          ),
          child: Text(
            '$label · $count',
            style: TextStyle(
              color: selected ? AppColors.logoText : AppColors.muted,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList(LibraryState library, bool activeFilter) {
    if (library.loading && library.tracks.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (library.tracks.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.read(libraryControllerProvider.notifier).load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 80),
            Icon(
              activeFilter
                  ? Icons.filter_alt_off_outlined
                  : Icons.library_music_outlined,
              size: 48,
              color: AppColors.muted,
            ),
            const SizedBox(height: 12),
            Text(
              library.hasLoaded
                  ? (activeFilter
                        ? 'Keine Songs für diesen Filter.'
                        : 'Noch keine Songs in der Bibliothek.')
                  : 'Bibliothek wird geladen …',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 14),
            ),
            if (!library.hasLoaded && !library.loading)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Center(
                  child: OutlinedButton(
                    onPressed: () =>
                        ref.read(libraryControllerProvider.notifier).load(),
                    child: const Text('Erneut laden'),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(libraryControllerProvider.notifier).load(),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: library.tracks.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final track = library.tracks[index];
          return _TrackCard(
            key: ValueKey('track-${track.id}'),
            track: track,
            library: library,
            onPlay: () => ref
                .read(playerControllerProvider.notifier)
                .playTrack(track, library.tracks),
            onToggleFavorite: () => controllerToggleFavorite(track),
            onRename: () => _rename(track),
            onDelete: () => _delete(track),
            onRetry: () => _retry(track),
            onMove: () => _move(track, library.folders),
            onToggleDownload: () => _toggleDownload(track),
            onShare: () => _share(track),
          );
        },
      ),
    );
  }

  void controllerToggleFavorite(MusicTrack track) {
    final controller = ref.read(libraryControllerProvider.notifier);
    unawaited(
      controller.toggleFavorite(track).then((ok) {
        if (!ok && mounted) {
          _showMessage(
            ref.read(libraryControllerProvider).error ??
                'Favorit konnte nicht geändert werden.',
          );
        }
      }),
    );
  }
}

class _TrackCard extends ConsumerWidget {
  const _TrackCard({
    super.key,
    required this.track,
    required this.library,
    required this.onPlay,
    required this.onToggleFavorite,
    required this.onRename,
    required this.onDelete,
    required this.onRetry,
    required this.onMove,
    required this.onToggleDownload,
    required this.onShare,
  });

  final MusicTrack track;
  final LibraryState library;
  final VoidCallback onPlay;
  final VoidCallback onToggleFavorite;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final VoidCallback onRetry;
  final VoidCallback onMove;
  final VoidCallback onToggleDownload;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCurrent = ref.watch(
      playerControllerProvider.select(
        (state) => state.current?.id == track.id,
      ),
    );
    final isPlaying = ref.watch(
      playerControllerProvider.select(
        (state) => state.current?.id == track.id && state.isPlaying,
      ),
    );
    final downloading = library.isDownloading(track.id);
    final progress = library.downloadProgress[track.id];
    final folderName = library.folders.folderName(track.folderId);
    final isFailed = track.status == GenerationStatus.failed;
    final isActive =
        track.status == GenerationStatus.queued ||
        track.status == GenerationStatus.processing;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isCurrent ? AppColors.gold : AppColors.border,
        ),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.brand, Color(0xFF6D5E47)],
                  ),
                ),
                alignment: Alignment.center,
                child: track.letter?.isNotEmpty ?? false
                    ? Text(
                        track.letter!,
                        style: const TextStyle(
                          color: AppColors.bg,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    : Icon(
                        isFailed
                            ? Icons.error_outline
                            : isActive
                            ? Icons.hourglass_empty
                            : Icons.music_note,
                        color: AppColors.bg,
                        size: 24,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (track.description.isNotEmpty &&
                        track.description != track.displayTitle) ...[
                      const SizedBox(height: 2),
                      Text(
                        track.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    _statusLine(track, folderName, isFailed),
                  ],
                ),
              ),
              if (track.status == GenerationStatus.ready)
                IconButton(
                  tooltip: isPlaying ? 'Pause' : 'Abspielen',
                  onPressed: () {
                    if (isCurrent) {
                      ref.read(playerControllerProvider.notifier).toggle();
                    } else {
                      onPlay();
                    }
                  },
                  icon: Icon(
                    isPlaying
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_filled_rounded,
                    color: AppColors.logoText,
                    size: 36,
                  ),
                )
              else if (isFailed)
                IconButton(
                  tooltip: 'Erneut versuchen',
                  onPressed: onRetry,
                  icon: const Icon(
                    Icons.refresh,
                    color: AppColors.gold,
                    size: 24,
                  ),
                ),
            ],
          ),
          if (downloading)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: LinearProgressIndicator(value: progress, minHeight: 3),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (track.duration != null) ...[
                const Icon(
                  Icons.schedule,
                  size: 14,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 4),
                Text(
                  formatDuration(track.duration!),
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
                const SizedBox(width: 10),
              ],
              if (track.isDownloaded)
                const Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: Icon(
                    Icons.download_done_rounded,
                    size: 16,
                    color: AppColors.gold,
                  ),
                ),
              const Spacer(),
              if (track.status == GenerationStatus.ready)
                IconButton(
                  tooltip: track.favorite
                      ? 'Favorit entfernen'
                      : 'Als Favorit markieren',
                  onPressed: onToggleFavorite,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    track.favorite ? Icons.star : Icons.star_border,
                    color: track.favorite ? AppColors.gold : AppColors.muted,
                    size: 22,
                  ),
                ),
              PopupMenuButton<String>(
                tooltip: 'Aktionen',
                color: AppColors.panel,
                onSelected: (action) {
                  switch (action) {
                    case 'rename':
                      onRename();
                    case 'move':
                      onMove();
                    case 'download':
                      onToggleDownload();
                    case 'share':
                      onShare();
                    case 'delete':
                      onDelete();
                  }
                },
                itemBuilder: (context) => [
                  if (track.status == GenerationStatus.ready)
                    const PopupMenuItem(
                      value: 'rename',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.edit_outlined, size: 20),
                        title: Text('Umbenennen'),
                      ),
                    ),
                  if (track.status == GenerationStatus.ready)
                    const PopupMenuItem(
                      value: 'move',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.drive_file_move_outlined, size: 20),
                        title: Text('Ordner …'),
                      ),
                    ),
                  if (track.status == GenerationStatus.ready)
                    PopupMenuItem(
                      value: 'download',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          track.isDownloaded
                              ? Icons.delete_outline
                              : Icons.download_rounded,
                          size: 20,
                        ),
                        title: Text(
                          track.isDownloaded
                              ? 'Download entfernen'
                              : 'Aufs Gerät laden',
                        ),
                      ),
                    ),
                  if (track.status == GenerationStatus.ready)
                    const PopupMenuItem(
                      value: 'share',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.ios_share_rounded, size: 20),
                        title: Text('Teilen'),
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.delete_outline,
                        size: 20,
                        color: AppColors.error,
                      ),
                      title: Text(
                        'Löschen',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusLine(MusicTrack track, String folderName, bool isFailed) {
    String? text;
    Color color = AppColors.muted;
    switch (track.status) {
      case GenerationStatus.queued:
        text = 'In der Warteschlange …';
      case GenerationStatus.processing:
        text = 'Wird erzeugt …';
        color = AppColors.gold;
      case GenerationStatus.ready:
        final parts = <String>[
          if (track.style != null && track.style!.trim().isNotEmpty)
            track.style!.trim(),
          folderName,
        ];
        text = parts.join(' · ');
      case GenerationStatus.failed:
        final message = track.message?.trim();
        text = message == null || message.isEmpty
            ? 'Erzeugung fehlgeschlagen.'
            : message;
        color = AppColors.error;
    }
    if (text.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        if (track.status == GenerationStatus.processing) ...[
          const SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 11),
          ),
        ),
      ],
    );
  }
}
