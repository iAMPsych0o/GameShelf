import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/game_widgets.dart';
import 'game_detail_screen.dart';

/// Juegos completados al 100%, y los terminados que aún no lo están.
class PerfectScreen extends StatelessWidget {
  const PerfectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DbListener(
      builder: (context) {
        final db = AppScope.of(context).db;
        final theme = Theme.of(context);
        final all = db.games();
        final perfect = all.where((g) => g.perfect).toList()
          ..sort((a, b) => (b.perfectDay ?? '').compareTo(a.perfectDay ?? ''));
        final pending =
            all
                .where((g) => g.status == GameStatus.done && !g.perfect)
                .toList()
              ..sort((a, b) => (b.finished ?? '').compareTo(a.finished ?? ''));
        final finished = perfect.length + pending.length;
        final year = DateTime.now().year;
        final thisYear = perfect
            .where((g) => g.perfectDay?.startsWith('$year') ?? false)
            .length;
        void open(Game g) => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => GameDetailScreen(uid: g.uid)),
        );
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                Card(
                  margin: const EdgeInsets.all(12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.workspace_premium,
                          color: gold,
                          size: 48,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${perfect.length} al 100%',
                                style: theme.textTheme.headlineSmall,
                              ),
                              Text(
                                finished == 0
                                    ? 'Marca un juego terminado como 100% '
                                          'desde su ficha.'
                                    : '${(perfect.length * 100 / finished).round()}% '
                                          'de tus $finished juegos terminados'
                                          '${thisYear > 0 ? ' · $thisYear en $year' : ''}',
                                style: theme.textTheme.bodySmall,
                              ),
                              if (finished > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: LinearProgressIndicator(
                                    value: perfect.length / finished,
                                    color: gold,
                                    minHeight: 6,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                for (final g in perfect)
                  ListTile(
                    leading: CoverThumb(g.coverUrl, width: 64),
                    title: Text(g.title),
                    subtitle: Text(
                      [
                        ?g.platform,
                        if (g.perfectDay != null) formatDay(g.perfectDay),
                        if (g.hoursPlayed != null) '${g.hoursPlayed} h',
                      ].join(' · '),
                    ),
                    trailing: const Badge100(small: true),
                    onTap: () => open(g),
                  ),
                if (pending.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                    child: Text(
                      'Terminados sin el 100% (${pending.length})',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                for (final g in pending)
                  ListTile(
                    leading: CoverThumb(g.coverUrl, width: 64),
                    title: Text(g.title),
                    subtitle: Text(
                      [
                        ?g.platform,
                        if (g.finished != null)
                          'terminado ${formatDay(g.finished)}',
                      ].join(' · '),
                    ),
                    trailing: IconButton(
                      tooltip: 'Marcar 100%',
                      icon: const Icon(Icons.workspace_premium_outlined),
                      onPressed: () => db.setPerfect(g, true),
                    ),
                    onTap: () => open(g),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
