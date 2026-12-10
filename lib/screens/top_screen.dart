import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/game_picker.dart';
import '../widgets/game_widgets.dart';
import 'game_detail_screen.dart';

/// Tus tops, acomodados a mano: el super top (todas las plataformas) y uno
/// por plataforma. Solo entran juegos terminados.
class TopScreen extends StatefulWidget {
  const TopScreen({super.key});

  @override
  State<TopScreen> createState() => _TopScreenState();
}

class _TopScreenState extends State<TopScreen> {
  /// null = super top.
  String? _platform;

  Future<void> _add(BuildContext context) async {
    final db = AppScope.of(context).db;
    final platform = _platform;
    // Terminados que aún no están en este top; primero los más recientes.
    final candidates =
        db
            .games()
            .where(
              (g) =>
                  g.status == GameStatus.done &&
                  (platform == null
                      ? g.topPosition == null
                      : g.platforms.contains(platform) &&
                            g.platformTops[platform] == null),
            )
            .toList()
          ..sort((a, b) => (b.finished ?? '').compareTo(a.finished ?? ''));
    final picked = await pickGames(
      context,
      games: candidates,
      title: platform == null
          ? 'Agregar al super top'
          : 'Agregar al top de $platform',
      hint: 'Buscar en tus juegos terminados',
      emptyText:
          'No hay más juegos terminados.\nEn el top solo van los que marcaste '
          'como Terminado.',
      subtitle: (g) => [
        ?g.platformLabel,
        if (g.finished != null) 'terminado ${formatDay(g.finished)}',
      ].join(' · '),
    );
    for (final g in picked ?? const <Game>[]) {
      db.addToTop(g.uid, platform: platform);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_top',
        icon: const Icon(Icons.add),
        label: const Text('Agregar'),
        onPressed: () => _add(context),
      ),
      body: DbListener(
        builder: (context) {
          final db = AppScope.of(context).db;
          final platforms = db.topPlatforms();
          if (_platform != null && !platforms.contains(_platform)) {
            _platform = null;
          }
          final platform = _platform;
          final top = db.top(platform: platform);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: Row(
                      children: [
                        ChoiceChip(
                          avatar: const Icon(
                            Icons.emoji_events,
                            size: 18,
                            color: gold,
                          ),
                          label: const Text('Super top'),
                          selected: platform == null,
                          onSelected: (_) => setState(() => _platform = null),
                        ),
                        for (final p in platforms)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: ChoiceChip(
                              label: Text(p),
                              selected: platform == p,
                              onSelected: (_) => setState(() => _platform = p),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        platform == null
                            ? 'Tus mejores juegos terminados de todas las '
                                  'plataformas.'
                            : 'Tus mejores juegos terminados de $platform.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ),
                  Expanded(
                    child: top.isEmpty
                        ? EmptyHint(
                            icon: Icons.leaderboard_outlined,
                            text: platform == null
                                ? 'Arma tu super top.\nAgrega tus juegos '
                                      'terminados de cualquier plataforma y '
                                      'arrástralos para acomodarlos.'
                                : 'Arma tu top de $platform.\nAgrega tus '
                                      'juegos terminados de $platform y '
                                      'arrástralos para acomodarlos.',
                          )
                        : ReorderableListView.builder(
                            buildDefaultDragHandles: false,
                            padding: const EdgeInsets.only(top: 4, bottom: 96),
                            itemCount: top.length,
                            onReorderItem: (from, to) {
                              final ids = [for (final g in top) g.uid];
                              ids.insert(to, ids.removeAt(from));
                              db.reorderTop(ids, platform: platform);
                            },
                            itemBuilder: (context, i) =>
                                ReorderableDelayedDragStartListener(
                                  key: ValueKey(top[i].uid),
                                  index: i,
                                  child: _TopTile(
                                    game: top[i],
                                    place: i,
                                    platform: platform,
                                  ),
                                ),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TopTile extends StatelessWidget {
  const _TopTile({
    required this.game,
    required this.place,
    required this.platform,
  });

  final Game game;
  final int place;
  final String? platform;

  @override
  Widget build(BuildContext context) {
    final db = AppScope.of(context).db;
    final theme = Theme.of(context);
    final medal = medalColor(place);
    final big = place < 3;
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 40,
              child: Text(
                '${place + 1}',
                textAlign: TextAlign.center,
                style:
                    (big
                            ? theme.textTheme.headlineSmall
                            : theme.textTheme.titleMedium)
                        ?.copyWith(color: medal, fontWeight: FontWeight.w800),
              ),
            ),
            CoverThumb(game.coverUrl, width: big ? 96 : 72),
          ],
        ),
        title: Row(
          children: [
            Flexible(child: Text(game.title)),
            if (game.perfect) ...[
              const SizedBox(width: 6),
              const Badge100(small: true),
            ],
          ],
        ),
        subtitle: Text(
          [
            if (platform == null) ?game.platformLabel,
            if (game.year != null) '${game.year}',
          ].join(' · '),
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => GameDetailScreen(uid: game.uid)),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'remove') {
                  db.removeFromTop(game.uid, platform: platform);
                }
                if (v == 'first') {
                  db.addToTop(game.uid, place: 0, platform: platform);
                }
              },
              itemBuilder: (_) => [
                if (place > 0)
                  const PopupMenuItem(
                    value: 'first',
                    child: Text('Subir al primer lugar'),
                  ),
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Quitar de este top'),
                ),
              ],
            ),
            ReorderableDragStartListener(
              index: place,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_handle),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
