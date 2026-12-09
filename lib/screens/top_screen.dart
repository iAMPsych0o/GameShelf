import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../db/app_database.dart';
import '../models.dart';
import '../widgets/game_widgets.dart';
import 'game_detail_screen.dart';

/// Tu top de juegos, acomodado a mano.
class TopScreen extends StatelessWidget {
  const TopScreen({super.key});

  Future<void> _add(BuildContext context) async {
    final db = AppScope.of(context).db;
    final candidates = db.games().where((g) => g.topPosition == null).toList()
      ..sort((a, b) {
        // Primero los que ya jugaste.
        final byPlayed = (b.played ? 1 : 0).compareTo(a.played ? 1 : 0);
        return byPlayed != 0 ? byPlayed : a.title.compareTo(b.title);
      });
    final picked = await showModalBottomSheet<Game>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (d) => _Picker(games: candidates),
    );
    if (picked != null) db.addToTop(picked.uid);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_top',
        icon: const Icon(Icons.add),
        label: const Text('Al top'),
        onPressed: () => _add(context),
      ),
      body: DbListener(
        builder: (context) {
          final db = AppScope.of(context).db;
          final top = db.top();
          if (top.isEmpty) {
            return const EmptyHint(
              icon: Icons.leaderboard_outlined,
              text:
                  'Arma tu top de juegos.\nAgrega los que hayas jugado y '
                  'arrástralos para acomodarlos.',
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                padding: const EdgeInsets.only(top: 8, bottom: 96),
                itemCount: top.length,
                onReorderItem: (from, to) {
                  final ids = [for (final g in top) g.uid];
                  ids.insert(to, ids.removeAt(from));
                  db.reorderTop(ids);
                },
                itemBuilder: (context, i) {
                  final g = top[i];
                  return ReorderableDelayedDragStartListener(
                    key: ValueKey(g.uid),
                    index: i,
                    child: _TopTile(game: g, place: i),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TopTile extends StatelessWidget {
  const _TopTile({required this.game, required this.place});

  final Game game;
  final int place;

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
                        ?.copyWith(
                          color: medal,
                          fontWeight: FontWeight.w800,
                        ),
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
          [?game.platform, if (game.year != null) '${game.year}'].join(' · '),
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => GameDetailScreen(uid: game.uid)),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'remove') db.removeFromTop(game.uid);
                if (v == 'first') db.addToTop(game.uid, place: 0);
              },
              itemBuilder: (_) => [
                if (place > 0)
                  const PopupMenuItem(
                    value: 'first',
                    child: Text('Subir al primer lugar'),
                  ),
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Quitar del top'),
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

/// Elige un juego de tu colección para el top.
class _Picker extends StatefulWidget {
  const _Picker({required this.games});
  final List<Game> games;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final words = normalizeTitle(_q).split(' ')..removeWhere((w) => w.isEmpty);
    final shown = widget.games
        .where((g) => words.every(normalizeTitle(g.title).contains))
        .toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar en tus juegos',
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? const EmptyHint(
                    icon: Icons.bookmarks_outlined,
                    text:
                        'No hay más juegos en tu colección.\nAgrega juegos en '
                        'Mis juegos.',
                  )
                : ListView.builder(
                    controller: scroll,
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final g = shown[i];
                      return ListTile(
                        leading: CoverThumb(g.coverUrl, width: 64),
                        title: Text(g.title),
                        subtitle: Text(
                          [g.status.label, ?g.platform].join(' · '),
                        ),
                        trailing: g.perfect ? const Badge100(small: true) : null,
                        onTap: () => Navigator.pop(context, g),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
