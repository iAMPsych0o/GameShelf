import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/game_widgets.dart';
import 'catalog_detail_screen.dart';
import 'game_form.dart';

/// Un juego de tu colección: estado, 100%, lugar en el top y notas.
class GameDetailScreen extends StatelessWidget {
  const GameDetailScreen({super.key, required this.uid});

  final String uid;

  Future<void> _delete(BuildContext context, Game g) async {
    final db = AppScope.of(context).db;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('¿Quitar ${g.title} de tus juegos?'),
        content: const Text(
          'Se borra de tu colección, pendientes y top. En el catálogo se '
          'queda la información.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      db.deleteGame(g.uid);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DbListener(
      builder: (context) {
        final db = AppScope.of(context).db;
        final g = db.game(uid);
        if (g == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyHint(
              icon: Icons.help_outline,
              text: 'Este juego ya no está en tu colección.',
            ),
          );
        }
        final theme = Theme.of(context);
        final inCatalog = g.rawgId != null && db.catalogGame(g.rawgId!) != null;
        final facts = <(IconData, String)>[
          if (g.platform != null) (Icons.devices_other, g.platform!),
          if (g.year != null || g.developer != null)
            (
              Icons.business_outlined,
              [?g.developer, if (g.year != null) '${g.year}'].join(' · '),
            ),
          if (g.genres.isNotEmpty) (Icons.category_outlined, g.genres.join(', ')),
          if (g.hoursPlayed != null || g.hoursToBeat != null)
            (
              Icons.timer_outlined,
              [
                if (g.hoursPlayed != null) '${g.hoursPlayed} h jugadas',
                if (g.hoursToBeat != null) '~${g.hoursToBeat} h para terminarlo',
              ].join(' · '),
            ),
          if (g.started != null)
            (Icons.play_circle_outline, 'Empezado el ${formatDay(g.started)}'),
          if (g.finished != null)
            (Icons.flag_outlined, 'Terminado el ${formatDay(g.finished)}'),
          (Icons.bookmark_added_outlined, 'Agregado el ${formatDay(g.added)}'),
        ];
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 220,
                actions: [
                  IconButton(
                    tooltip: 'Editar',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => showGameForm(context, game: g),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'catalog') {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                CatalogDetailScreen(rawgId: g.rawgId!),
                          ),
                        );
                      } else if (v == 'delete') {
                        _delete(context, g);
                      }
                    },
                    itemBuilder: (_) => [
                      if (inCatalog)
                        const PopupMenuItem(
                          value: 'catalog',
                          child: Text('Ver ficha del catálogo'),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Quitar de mis juegos'),
                      ),
                    ],
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      CoverImage(g.coverUrl),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xEE0A0A0A)],
                            stops: [0.5, 1],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(g.title, style: theme.textTheme.headlineSmall),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final s in GameStatus.values)
                                ChoiceChip(
                                  avatar: Icon(statusIcon(s), size: 16),
                                  label: Text(s.label),
                                  selected: g.status == s,
                                  onSelected: (_) => db.setStatus(g, s),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(child: _PerfectCard(game: g)),
                              const SizedBox(width: 8),
                              Expanded(child: _TopCard(game: g)),
                            ],
                          ),
                          const SizedBox(height: 16),
                          for (final (icon, text) in facts)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Icon(
                                    icon,
                                    size: 20,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text(text)),
                                ],
                              ),
                            ),
                          if (g.note != null) ...[
                            const SizedBox(height: 8),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.notes, size: 20),
                                    const SizedBox(width: 12),
                                    Expanded(child: Text(g.note!)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PerfectCard extends StatelessWidget {
  const _PerfectCard({required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final db = AppScope.of(context).db;
    final on = game.perfect;
    return Card(
      color: on ? gold.withValues(alpha: 0.18) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: on ? gold : Colors.transparent),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => db.setPerfect(game, !on),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Icon(
                on ? Icons.workspace_premium : Icons.workspace_premium_outlined,
                color: on ? gold : null,
                size: 32,
              ),
              const SizedBox(height: 4),
              Text(
                on ? 'Completado al 100%' : 'Marcar 100%',
                textAlign: TextAlign.center,
              ),
              if (on && game.perfectDay != null)
                Text(
                  formatDay(game.perfectDay),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopCard extends StatelessWidget {
  const _TopCard({required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final db = AppScope.of(context).db;
    final pos = game.topPosition;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (pos == null) {
            db.addToTop(game.uid);
            showSnack(
              context,
              'Agregado al final de tu top. Acomódalo en la pestaña Top.',
            );
          } else {
            db.removeFromTop(game.uid);
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              pos == null
                  ? const Icon(Icons.leaderboard_outlined, size: 32)
                  : Text(
                      '#${pos + 1}',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(color: medalColor(pos)),
                    ),
              const SizedBox(height: 4),
              Text(
                pos == null ? 'Agregar al top' : 'En tu top · quitar',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Oro, plata y bronce para los tres primeros lugares.
Color? medalColor(int position) => switch (position) {
  0 => gold,
  1 => silver,
  2 => bronze,
  _ => null,
};
