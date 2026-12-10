import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import '../widgets/game_picker.dart';
import '../widgets/game_widgets.dart';
import 'game_detail_screen.dart';

/// Pide el nombre de una saga (null si se canceló).
Future<String?> askSagaName(
  BuildContext context, {
  String? current,
  String? help,
}) {
  var name = current ?? '';
  return showDialog<String>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) {
        final ok = name.trim().isNotEmpty;
        void save() => Navigator.pop(d, name.trim());
        return AlertDialog(
          title: Text(current == null ? 'Crear saga' : 'Cambiar nombre'),
          content: SizedBox(
            width: 360,
            child: TextFormField(
              initialValue: current,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Nombre de la saga',
                hintText: 'Zelda, Halo, Final Fantasy…',
                helperText: help,
                helperMaxLines: 3,
              ),
              onChanged: (v) => setState(() => name = v),
              onFieldSubmitted: (_) => ok ? save() : null,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: ok ? save : null,
              child: Text(current == null ? 'Crear' : 'Guardar'),
            ),
          ],
        );
      },
    ),
  );
}

/// "5 juegos · 3 terminados".
String sagaSummary(Iterable<Game> games) {
  final n = games.length;
  final done = games.where((g) => g.status == GameStatus.done).length;
  return [
    n == 1 ? '1 juego' : '$n juegos',
    if (done > 0) done == 1 ? '1 terminado' : '$done terminados',
  ].join(' · ');
}

/// Una saga: sus juegos por fecha de salida, de cualquier plataforma.
class SagaScreen extends StatefulWidget {
  const SagaScreen({super.key, required this.uid});
  final String uid;

  @override
  State<SagaScreen> createState() => _SagaScreenState();
}

class _SagaScreenState extends State<SagaScreen> {
  /// Cambia si al renombrarla se junta con otra.
  late String _uid = widget.uid;

  Future<void> _add(Saga saga) async {
    final db = AppScope.of(context).db;
    final names = {for (final s in db.sagas()) s.uid: s.name};
    final picked = await pickGames(
      context,
      games: db.games().where((g) => g.sagaUid != _uid).toList(),
      title: 'Agregar a ${saga.name}',
      hint: 'Buscar en tus juegos',
      emptyText: 'No hay más juegos en tu colección.',
      // Lo más probable es que el título lleve el nombre de la saga.
      query: saga.name,
      subtitle: (g) => [
        ?g.platformLabel,
        if (names[g.sagaUid] case final other?) 'ahora en la saga $other',
      ].join(' · '),
    );
    if (picked == null) return;
    db.updateGames([for (final g in picked) g.uid], sagaUid: _uid);
  }

  Future<void> _rename(Saga saga) async {
    final db = AppScope.of(context).db;
    final name = await askSagaName(
      context,
      current: saga.name,
      help: 'Si pones el nombre de otra saga, se juntan en una.',
    );
    if (name == null || !mounted) return;
    setState(() => _uid = db.renameSaga(_uid, name));
  }

  Future<void> _delete(Saga saga) async {
    final db = AppScope.of(context).db;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('¿Borrar la saga ${saga.name}?'),
        content: const Text(
          'Sus juegos se quedan en tu colección, solo que sin saga.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Borrar saga'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Navigator.of(context).pop();
    db.deleteSaga(_uid);
  }

  @override
  Widget build(BuildContext context) => DbListener(
    builder: (context) {
      final db = AppScope.of(context).db;
      final saga = db.saga(_uid);
      if (saga == null) {
        return Scaffold(
          appBar: AppBar(),
          body: const EmptyHint(
            icon: Icons.help_outline,
            text: 'Esta saga ya no existe.',
          ),
        );
      }
      final games = db.games().where((g) => g.sagaUid == _uid).toList()
        ..sort(compareReleased);
      return Scaffold(
        appBar: AppBar(
          title: Text(saga.name),
          actions: [
            IconButton(
              tooltip: 'Cambiar nombre',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _rename(saga),
            ),
            IconButton(
              tooltip: 'Borrar saga',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(saga),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'add_to_saga',
          icon: const Icon(Icons.add),
          label: const Text('Agregar juegos'),
          onPressed: () => _add(saga),
        ),
        body: games.isEmpty
            ? const EmptyHint(
                icon: Icons.collections_bookmark_outlined,
                text:
                    'Esta saga aún no tiene juegos.\nAgrega los tuyos, aunque '
                    'sean de plataformas distintas.',
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 96),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: Text(
                          '${sagaSummary(games)} · por fecha de salida',
                        ),
                      ),
                      for (final g in games)
                        ListTile(
                          leading: CoverThumb(g.coverUrl, width: 72),
                          title: Text(g.title),
                          subtitle: Text(
                            [
                              if (g.year != null) '${g.year}',
                              ?g.platformLabel,
                              g.status.label,
                              if (g.perfect) '100%',
                            ].join(' · '),
                          ),
                          trailing: IconButton(
                            tooltip: 'Sacar de la saga',
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () =>
                                db.updateGames([g.uid], sagaUid: ''),
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => GameDetailScreen(uid: g.uid),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
      );
    },
  );
}
