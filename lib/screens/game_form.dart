import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/game_widgets.dart';
import '../widgets/platform_picker.dart';

/// Alta o edición de un juego de tu colección. Con [from] toma los datos del
/// catálogo; sin [from] ni [game] es un alta a mano. Devuelve el uid
/// guardado (o null si se canceló).
Future<String?> showGameForm(
  BuildContext context, {
  CatalogGame? from,
  Game? game,
}) async {
  final db = AppScope.of(context).db;
  final title = TextEditingController(text: game?.title ?? from?.title);
  var platforms = game?.platforms ?? const <String>[];
  var saga = db.saga(game?.sagaUid)?.name;
  final played = TextEditingController(text: game?.hoursPlayed?.toString());
  final toBeat = TextEditingController(
    text: (game?.hoursToBeat ?? from?.playtime)?.toString(),
  );
  final note = TextEditingController(text: game?.note);
  var status = game?.status ?? GameStatus.backlog;
  var format = game?.format;
  var perfect = game?.perfect ?? false;
  var finished = game?.finished;
  // Las consolas en las que salió el juego; si no se sabe, las que ya usas.
  final rawgId = game?.rawgId;
  final released =
      from?.platforms ??
      (rawgId == null ? null : db.catalogGame(rawgId)?.platforms) ??
      const <String>[];
  final choices = released.isEmpty ? db.platformNames() : released;
  if (game == null && released.length == 1) platforms = released;
  final manual = from == null && game?.rawgId == null;

  Future<void> pickDay(
    BuildContext d,
    String? current,
    void Function(String) set,
  ) async {
    final picked = await showDatePicker(
      context: d,
      initialDate: DateTime.tryParse(current ?? '') ?? DateTime.now(),
      firstDate: DateTime(1980),
      lastDate: DateTime.now(),
    );
    if (picked != null) set(dayKey(picked));
  }

  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) => AlertDialog(
        title: Text(game == null ? 'Agregar a mis juegos' : 'Editar juego'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (manual)
                  TextField(
                    controller: title,
                    autofocus: game == null,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Juego'),
                  )
                else
                  Text(title.text, style: Theme.of(d).textTheme.titleMedium),
                const SizedBox(height: 12),
                const Text('¿En qué consolas lo tienes?'),
                const SizedBox(height: 6),
                PlatformPicker(
                  values: platforms,
                  suggested: choices,
                  onChanged: (v) => setState(() => platforms = v),
                ),
                const SizedBox(height: 12),
                const Text('Saga (opcional)'),
                const SizedBox(height: 6),
                SagaPicker(
                  value: saga,
                  onChanged: (v) => setState(() => saga = v),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final f in GameFormat.values)
                      ChoiceChip(
                        avatar: Icon(formatIcon(f), size: 16),
                        label: Text(f.label),
                        selected: format == f,
                        // Tocar el elegido lo quita.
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
                        onSelected: (_) => setState(() {
                          status = s;
                          if (s != GameStatus.done) perfect = false;
                          if (s == GameStatus.done) {
                            finished ??= dayKey(DateTime.now());
                          }
                        }),
                      ),
                  ],
                ),
                if (status == GameStatus.done) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_available),
                    title: Text(
                      finished == null
                          ? 'Fecha en que lo terminaste'
                          : 'Terminado el ${formatDay(finished)}',
                    ),
                    onTap: () => pickDay(
                      d,
                      finished,
                      (v) => setState(() => finished = v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.workspace_premium, color: gold),
                    title: const Text('Completado al 100%'),
                    value: perfect,
                    onChanged: (v) => setState(() => perfect = v),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: played,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Horas jugadas',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: toBeat,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Horas para terminarlo',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  maxLines: 3,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Nota'),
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
            onPressed: () {
              if (title.text.trim().isEmpty) return;
              Navigator.pop(d, true);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return null;
  final today = dayKey(DateTime.now());
  // La fecha de hoy solo va en lo que cambió ahora: un juego que ya estaba
  // terminado sin fecha se queda sin fecha.
  final newStatus = game?.status != status;
  final sagaName = saga;
  return db.saveGame(
    Game(
      uid: game?.uid ?? '',
      title: title.text.trim(),
      rawgId: game?.rawgId ?? from?.rawgId,
      coverUrl: game?.coverUrl ?? from?.coverUrl,
      released: game?.released ?? from?.released,
      genres: game?.genres ?? from?.genres ?? const [],
      developer: game?.developer ?? from?.developers.firstOrNull,
      platforms: platforms,
      sagaUid: sagaName == null ? null : db.ensureSaga(sagaName),
      status: status,
      perfect: perfect,
      perfectDay: perfect
          ? (game?.perfectDay ?? (game?.perfect == true ? null : today))
          : null,
      started:
          game?.started ??
          (newStatus &&
                  (status == GameStatus.playing || status == GameStatus.done)
              ? today
              : null),
      finished: status == GameStatus.done
          ? (finished ?? (newStatus ? today : null))
          : null,
      hoursPlayed: int.tryParse(played.text),
      hoursToBeat: int.tryParse(toBeat.text),
      backlogPosition: game?.backlogPosition ?? 0,
      topPosition: game?.topPosition,
      platformTops: game?.platformTops ?? const {},
      note: note.text,
      added: game?.added ?? today,
      format: format,
    ),
  );
}
