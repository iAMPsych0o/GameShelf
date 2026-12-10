import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/game_widgets.dart';
import '../widgets/platform_picker.dart';

/// Cambia estado, 100%, plataformas, formato y saga a varios juegos tuyos a la vez.
/// Lo que no se elige se queda como está en cada uno. Devuelve false si se
/// canceló.
Future<bool> showBulkEdit(BuildContext context, List<Game> games) async {
  final db = AppScope.of(context).db;
  // Las plataformas que ya usas y en las que salieron los elegidos.
  final platforms = {
    for (final g in db.games()) ...g.platforms,
    for (final g in games)
      if (g.rawgId case final id?) ...?db.catalogGame(id)?.platforms,
  }.toList()..sort();
  var chosen = const <String>[];
  var replace = false;
  String? saga;
  var leaveSaga = false;
  GameStatus? status;
  GameFormat? format;
  bool? perfect;

  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) {
        final changes =
            status != null ||
            format != null ||
            perfect != null ||
            chosen.isNotEmpty ||
            saga != null ||
            leaveSaga;
        // Lo que se pierde con el cambio, para avisar antes.
        final leavesDone = status != null && status != GameStatus.done;
        final losesDone = leavesDone
            ? games.where((g) => g.status == GameStatus.done).length
            : 0;
        final losesTop = games
            .where(
              (g) =>
                  !leavesDone &&
                  replace &&
                  chosen.isNotEmpty &&
                  g.platformTops.keys.any((p) => !chosen.contains(p)),
            )
            .length;
        return AlertDialog(
          title: Text(
            games.length == 1
                ? 'Editar 1 juego'
                : 'Editar ${games.length} juegos',
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Elige solo lo que quieras cambiar; lo demás se queda como '
                    'está en cada juego.',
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
                          onSelected: (on) => setState(() {
                            status = on ? s : null;
                            // El 100% es solo de juegos terminados.
                            if (status != GameStatus.done) perfect = null;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('100%'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        avatar: const Icon(
                          Icons.workspace_premium,
                          size: 16,
                          color: gold,
                        ),
                        label: const Text('Con 100%'),
                        selected: perfect == true,
                        onSelected: (on) => setState(() {
                          perfect = on ? true : null;
                          if (on) status = GameStatus.done;
                        }),
                      ),
                      ChoiceChip(
                        label: const Text('Sin 100%'),
                        selected: perfect == false,
                        onSelected: (on) =>
                            setState(() => perfect = on ? false : null),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Formato'),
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
                  const Text('Saga'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      SagaPicker(
                        value: saga,
                        onChanged: (v) => setState(() {
                          saga = v;
                          leaveSaga = false;
                        }),
                      ),
                      if (games.any((g) => g.sagaUid != null))
                        ChoiceChip(
                          label: const Text('Sin saga'),
                          visualDensity: VisualDensity.compact,
                          selected: leaveSaga,
                          onSelected: (on) => setState(() {
                            leaveSaga = on;
                            if (on) saga = null;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Consolas'),
                  const SizedBox(height: 6),
                  PlatformPicker(
                    values: chosen,
                    suggested: platforms,
                    onChanged: (v) => setState(() => chosen = v),
                  ),
                  if (chosen.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Agregar')),
                        ButtonSegment(value: true, label: Text('Reemplazar')),
                      ],
                      selected: {replace},
                      onSelectionChanged: (v) =>
                          setState(() => replace = v.first),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      replace
                          ? 'Quita las consolas que tenga cada juego y deja '
                                'solo estas.'
                          : 'Se suman a las consolas que ya tenga cada juego.',
                      style: Theme.of(d).textTheme.bodySmall,
                    ),
                  ],
                  if (losesDone > 0 || losesTop > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        losesDone > 0
                            ? 'Ojo: $losesDone de estos juegos ya no estarán '
                                  'como terminados. Pierden su fecha de fin, '
                                  'su 100% y su lugar en los tops.'
                            : 'Ojo: $losesTop de estos juegos pierden su lugar '
                                  'en el top de su plataforma anterior.',
                        style: TextStyle(color: Theme.of(d).colorScheme.error),
                      ),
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
              onPressed: changes ? () => Navigator.pop(d, true) : null,
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    ),
  );
  if (ok != true) return false;
  final sagaName = saga;
  db.updateGames(
    [for (final g in games) g.uid],
    status: status,
    perfect: perfect,
    platforms: chosen,
    replacePlatforms: replace,
    sagaUid: leaveSaga
        ? ''
        : sagaName == null
        ? null
        : db.ensureSaga(sagaName),
    format: format,
  );
  if (context.mounted) {
    showSnack(
      context,
      games.length == 1
          ? '1 juego actualizado'
          : '${games.length} juegos actualizados',
    );
  }
  return true;
}
