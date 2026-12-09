import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../db/app_database.dart';
import '../models.dart';
import '../widgets/game_widgets.dart';
import 'add_game_screen.dart';
import 'game_detail_screen.dart';

/// Tu colección: todos tus juegos, con filtros por estado y plataforma.
class MyGamesScreen extends StatefulWidget {
  const MyGamesScreen({super.key});

  @override
  State<MyGamesScreen> createState() => _MyGamesScreenState();
}

class _MyGamesScreenState extends State<MyGamesScreen> {
  String _query = '';
  GameStatus? _status;
  String? _platform;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_game',
        icon: const Icon(Icons.add),
        label: const Text('Agregar'),
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const AddGameScreen())),
      ),
      body: DbListener(
        builder: (context) {
          final db = AppScope.of(context).db;
          final all = db.games();
          if (all.isEmpty) {
            return const EmptyHint(
              icon: Icons.bookmarks_outlined,
              text:
                  'Aún no tienes juegos.\nAgrégalos desde el catálogo o con '
                  'el botón Agregar.',
            );
          }
          final words = normalizeTitle(_query).split(' ')
            ..removeWhere((w) => w.isEmpty);
          final shown = all.where((g) {
            if (_status != null && g.status != _status) return false;
            if (_platform != null && g.platform != _platform) return false;
            final t = normalizeTitle(g.title);
            return words.every(t.contains);
          }).toList();
          final platforms = {
            for (final g in all)
              if (g.platform != null) g.platform!,
          }.toList()..sort();
          int count(GameStatus s) => all.where((g) => g.status == s).length;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Buscar en tus ${all.length} juegos',
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      for (final s in GameStatus.values)
                        if (count(s) > 0)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: FilterChip(
                              label: Text('${s.label} (${count(s)})'),
                              selected: _status == s,
                              onSelected: (on) =>
                                  setState(() => _status = on ? s : null),
                            ),
                          ),
                      if (platforms.length > 1)
                        PopupMenuButton<String>(
                          tooltip: 'Plataforma',
                          onSelected: (v) => setState(
                            () => _platform = v.isEmpty ? null : v,
                          ),
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: '', child: Text('Todas')),
                            for (final p in platforms)
                              CheckedPopupMenuItem(
                                value: p,
                                checked: _platform == p,
                                child: Text(p),
                              ),
                          ],
                          child: Chip(
                            avatar: const Icon(Icons.devices_other, size: 18),
                            label: Text(_platform ?? 'Plataforma'),
                            backgroundColor: _platform == null
                                ? null
                                : Theme.of(
                                    context,
                                  ).colorScheme.secondaryContainer,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (shown.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyHint(
                    icon: Icons.search_off,
                    text: 'Ningún juego con esos filtros.',
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  sliver: SliverGrid.builder(
                    gridDelegate: coverGrid(),
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final g = shown[i];
                      return CoverCard(
                        title: g.title,
                        coverUrl: g.coverUrl,
                        subtitle: [?g.platform, if (g.year != null) '${g.year}']
                            .join(' · '),
                        topLeft: StatusPill(g.status),
                        topRight: g.perfect ? const Badge100(small: true) : null,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => GameDetailScreen(uid: g.uid),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
