import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/auth/connection_screen.dart';
import 'core/theme/app_theme.dart';
import 'features/generator/presentation/generator_screen.dart';
import 'features/library/presentation/library_screen.dart';
import 'features/player/presentation/full_player.dart';
import 'features/player/presentation/mini_player.dart';

/// Root widget of the Music Generator app.
class MusicGeneratorApp extends StatelessWidget {
  const MusicGeneratorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Music Generator',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: const HomeShell(),
    );
  }
}

/// Main navigation shell: Generator / Bibliothek tabs, the persistent mini
/// player and access to the connection/setup screen.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  Future<void> _openConnection() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ConnectionScreen()),
    );
  }

  Future<void> _openPlayer() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.92,
        child: FullPlayer(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: IndexedStack(
        index: _index,
        children: [
          GeneratorScreen(onOpenConnection: _openConnection),
          LibraryScreen(onOpenConnection: _openConnection),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MiniPlayer(onOpen: _openPlayer),
          DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (index) =>
                  setState(() => _index = index),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.auto_awesome_outlined),
                  selectedIcon: Icon(Icons.auto_awesome),
                  label: 'Generator',
                ),
                NavigationDestination(
                  icon: Icon(Icons.library_music_outlined),
                  selectedIcon: Icon(Icons.library_music),
                  label: 'Bibliothek',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
