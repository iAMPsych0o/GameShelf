import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../db/app_database.dart';
import '../models.dart';
import '../widgets/game_widgets.dart';

/// Pregunta plataforma, formato y estado, y agrega [games] a tu colección.
/// [platform] es la sugerida (la del filtro). Devuelve false si se canceló.
Future<bool> showBulkAdd(
  BuildContext context,
  List<CatalogGame> games, {
  String? platform,
}) async {
  final db = AppScope.of(context).db;
  // Plataformas de los juegos elegidos, de la que cubre más a la que menos.
  final counts = <String, int>{};
  for (final g in games) {
    for (final p in g.platforms) {
      counts[p] = (counts[p] ?? 0) + 1;
    }
  }
  final platforms = counts.keys.toList()
    ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  final chosen = [if (counts.containsKey(platform)) platform!];
  var status = GameStatus.backlog;
  GameFormat? format;

  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) {
        final without = games
            .where((g) => AppDatabase.bulkPlatforms(g, chosen).isEmpty)
            .length;
        return AlertDialog(
          title: Text(
            games.length == 1
                ? 'Agregar 1 juego'
                : 'Agregar ${games.length} juegos',
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Se aplica a todos; luego puedes editar cada uno.',
                  ),
                  if (platforms.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text('Plataformas'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final p in platforms)
                          FilterChip(
                            label: Text(
                              counts[p] == games.length
                                  ? p
                                  : '$p (${counts[p]})',
                            ),
                            selected: chosen.contains(p),
                            onSelected: (on) => setState(
                              () => on ? chosen.add(p) : chosen.remove(p),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (without > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        without == games.length
                            ? 'Se agregan sin plataforma.'
                            : '$without sin plataforma: no salieron en la '
                                  'elegida.',
                        style: Theme.of(d).textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 16),
                  const Text('Formato (opcional)'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final f in GameFormat.values)
                        ChoiceChip(
                          avatar: Icon(formatIcon(f), size: 16),
                          label: Text(f.label),
                          selected: format == f,
                          onSelected: (on) =>
                              setState(() => format = on ? f : null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Estado'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final s in GameStatus.values)
                        ChoiceChip(
                          avatar: Icon(statusIcon(s), size: 16),
                          label: Text(s.label),
                          selected: status == s,
                          onSelected: (_) => setState(() => status = s),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Agregar'),
            ),
          ],
        );
      },
    ),
  );
  if (ok != true) return false;
  final added = db.addFromCatalog(
    games,
    platforms: chosen,
    status: status,
    format: format,
  );
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added.length == 1
              ? '1 juego agregado a Mis juegos'
              : '${added.length} juegos agregados a Mis juegos',
        ),
        duration: const Duration(seconds: 8),
        persist: false,
        action: added.isEmpty
            ? null
            : SnackBarAction(
                label: 'Deshacer',
                onPressed: () => db.deleteGames(added),
              ),
      ),
    );
  }
  return true;
}
