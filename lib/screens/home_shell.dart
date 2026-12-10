import 'package:flutter/material.dart';

import 'backlog_screen.dart';
import 'catalog_screen.dart';
import 'my_games_screen.dart';
import 'perfect_screen.dart';
import 'settings_screen.dart';
import 'sync_screen.dart';
import 'top_screen.dart';

/// Pantalla principal: barra inferior en el teléfono, riel lateral en la PC.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.notice});

  /// Cuando recibe un texto, lo muestra como aviso.
  final ValueNotifier<String?>? notice;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

typedef _Destination = ({IconData icon, IconData selected, String label});

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    widget.notice?.addListener(_showNotice);
  }

  @override
  void dispose() {
    widget.notice?.removeListener(_showNotice);
    super.dispose();
  }

  void _showNotice() {
    final text = widget.notice?.value;
    if (text == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 10)),
    );
  }

  static const List<_Destination> _destinations = [
    (
      icon: Icons.travel_explore_outlined,
      selected: Icons.travel_explore,
      label: 'Catálogo',
    ),
    (
      icon: Icons.bookmarks_outlined,
      selected: Icons.bookmarks,
      label: 'Mis juegos',
    ),
    (
      icon: Icons.hourglass_empty,
      selected: Icons.hourglass_full,
      label: 'Pendientes',
    ),
    (
      icon: Icons.workspace_premium_outlined,
      selected: Icons.workspace_premium,
      label: '100%',
    ),
    (
      icon: Icons.leaderboard_outlined,
      selected: Icons.leaderboard,
      label: 'Top',
    ),
  ];

  Widget _page(int i) => switch (i) {
    0 => const CatalogScreen(),
    1 => const MyGamesScreen(),
    2 => const BacklogScreen(),
    3 => const PerfectScreen(),
    _ => const TopScreen(),
  };

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final appBar = AppBar(
      title: Text(_index == 0 ? 'GameShelf' : _destinations[_index].label),
      actions: [
        IconButton(
          tooltip: 'Sincronizar con otro dispositivo',
          icon: const Icon(Icons.sync),
          onPressed: () => _open(const SyncScreen()),
        ),
        IconButton(
          tooltip: 'Ajustes',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => _open(const SettingsScreen()),
        ),
      ],
    );
    final body = _page(_index);
    if (wide) {
      return Scaffold(
        appBar: appBar,
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selected),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: appBar,
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final d in _destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selected),
              label: d.label,
            ),
        ],
      ),
    );
  }
}
