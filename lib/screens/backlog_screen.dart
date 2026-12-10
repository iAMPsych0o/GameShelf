import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import '../widgets/game_widgets.dart';
import 'game_detail_screen.dart';
import 'random_backlog.dart';

/// Pendientes por jugar, en el orden en que quieres jugarlos, y lo que
/// estás jugando ahora.
class BacklogScreen extends StatelessWidget {
  const BacklogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DbListener(
      builder: (context) {
        final db = AppScope.of(context).db;
        final theme = Theme.of(context);
        final all = db.games();
        final playing = all
            .where((g) => g.status == GameStatus.playing)
            .toList();
        final backlog =
            all.where((g) => g.status == GameStatus.backlog).toList()
              ..sort((a, b) => a.backlogPosition.compareTo(b.backlogPosition));
        if (playing.isEmpty && backlog.isEmpty) {
          return const EmptyHint(
            icon: Icons.hourglass_empty,
            text:
                'No tienes pendientes.\nLos juegos que marques como '
                '"Pendiente" aparecen aquí para que los acomodes en el orden '
                'en que quieres jugarlos.',
          );
        }
        final hours = backlog.fold(0, (a, g) => a + (g.hoursToBeat ?? 0));
        Widget header(String t, [String? extra]) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Row(
            children: [
              Expanded(child: Text(t, style: theme.textTheme.titleSmall)),
              if (extra != null) Text(extra, style: theme.textTheme.bodySmall),
            ],
          ),
        );
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (playing.isNotEmpty) header('Jugando ahora'),
                      for (final g in playing) _BacklogTile(game: g),
                      if (backlog.isNotEmpty)
                        header(
                          'Pendientes (${backlog.length})',
                          hours > 0 ? '~$hours h en total' : null,
                        ),
                      if (backlog.length > 1)
                        RandomBacklogButtons(backlog: backlog),
                    ],
                  ),
                ),
                SliverReorderableList(
                  itemCount: backlog.length,
                  onReorderItem: (from, to) {
                    final ids = [for (final g in backlog) g.uid];
                    ids.insert(to, ids.removeAt(from));
                    db.reorderBacklog(ids);
                  },
                  itemBuilder: (context, i) =>
                      ReorderableDelayedDragStartListener(
                        key: ValueKey(backlog[i].uid),
                        index: i,
                        child: _BacklogTile(
                          game: backlog[i],
                          position: i + 1,
                          trailing: ReorderableDragStartListener(
                            index: i,
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: Icon(Icons.drag_handle),
                            ),
                          ),
                        ),
                      ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BacklogTile extends StatelessWidget {
  const _BacklogTile({required this.game, this.position, this.trailing});

  final Game game;
  final int? position;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final db = AppScope.of(context).db;
    final details = [
      ?game.platformLabel,
      if (game.hoursToBeat != null) '~${game.hoursToBeat} h',
      if (game.hoursPlayed != null) '${game.hoursPlayed} h jugadas',
    ];
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: ListTile(
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (position != null)
              SizedBox(
                width: 28,
                child: Text(
                  '$position',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            CoverThumb(game.coverUrl, width: 64),
          ],
        ),
        title: Text(game.title),
        subtitle: details.isEmpty ? null : Text(details.join(' · ')),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => GameDetailScreen(uid: game.uid)),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PopupMenuButton<GameStatus>(
              tooltip: 'Cambiar estado',
              icon: const Icon(Icons.more_vert),
              onSelected: (s) => db.setStatus(game, s),
              itemBuilder: (_) => [
                for (final s in GameStatus.values)
                  if (s != game.status)
                    PopupMenuItem(
                      value: s,
                      child: Row(
                        children: [
                          Icon(statusIcon(s), size: 18),
                          const SizedBox(width: 10),
                          Text(s.label),
                        ],
                      ),
                    ),
              ],
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
