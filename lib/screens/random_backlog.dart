import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import '../widgets/game_widgets.dart';
import 'game_detail_screen.dart';

/// Botones al azar de Pendientes: revolver toda la lista o sortear un juego.
class RandomBacklogButtons extends StatelessWidget {
  const RandomBacklogButtons({super.key, required this.backlog});

  /// Los pendientes, en su orden actual.
  final List<Game> backlog;

  void _shuffle(BuildContext context) {
    final db = AppScope.of(context).db;
    final before = [for (final g in backlog) g.uid];
    final after = [...before];
    // Con pocos juegos puede salir el mismo orden: que siempre cambie.
    do {
      after.shuffle();
    } while (listEquals(before, after));
    db.reorderBacklog(after);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Pendientes revueltos'),
          duration: const Duration(seconds: 8),
          persist: false,
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () => db.reorderBacklog(before),
          ),
        ),
      );
  }

  Future<void> _pick(BuildContext context) async {
    final db = AppScope.of(context).db;
    final result = await showDialog<(Game, bool)>(
      context: context,
      builder: (_) => _RandomGameDialog(backlog),
    );
    if (result == null || !context.mounted) return;
    final (game, play) = result;
    if (play) {
      db.setStatus(game, GameStatus.playing);
      showSnack(context, '${game.title} pasó a Jugando ahora');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => GameDetailScreen(uid: game.uid)),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          icon: const Icon(Icons.shuffle),
          label: const Text('Revolver'),
          onPressed: () => _shuffle(context),
        ),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.casino_outlined),
          label: const Text('Elegir uno'),
          onPressed: () => _pick(context),
        ),
      ],
    ),
  );
}

/// Un pendiente al azar. Devuelve el juego y si se va a jugar ya (true) o
/// solo ver su ficha (false).
class _RandomGameDialog extends StatefulWidget {
  const _RandomGameDialog(this.games);
  final List<Game> games;

  @override
  State<_RandomGameDialog> createState() => _RandomGameDialogState();
}

class _RandomGameDialogState extends State<_RandomGameDialog> {
  final _random = Random();
  late int _index = _random.nextInt(widget.games.length);

  /// Otro distinto del que se ve.
  void _another() => setState(() {
    final n = widget.games.length;
    _index = (_index + 1 + _random.nextInt(n - 1)) % n;
  });

  @override
  Widget build(BuildContext context) {
    final g = widget.games[_index];
    final details = [
      ?g.platformLabel,
      if (g.hoursToBeat != null) '~${g.hoursToBeat} h',
    ];
    return AlertDialog(
      title: const Text('Te toca jugar'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: CoverImage(g.coverUrl),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                g.title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (details.isNotEmpty) Text(details.join(' · ')),
              TextButton(
                onPressed: () => Navigator.pop(context, (g, false)),
                child: const Text('Ver ficha'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
        TextButton(onPressed: _another, child: const Text('Otro')),
        FilledButton(
          onPressed: () => Navigator.pop(context, (g, true)),
          child: const Text('Jugar ahora'),
        ),
      ],
    );
  }
}
