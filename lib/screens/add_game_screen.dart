import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../widgets/game_widgets.dart';
import 'game_form.dart';
import 'rawg_search_screen.dart';

/// Agregar un juego a tu colección: primero busca en el catálogo guardado;
/// si no está, en RAWG o a mano.
class AddGameScreen extends StatefulWidget {
  const AddGameScreen({super.key});

  @override
  State<AddGameScreen> createState() => _AddGameScreenState();
}

class _AddGameScreenState extends State<AddGameScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final db = AppScope.of(context).db;
    final q = _search.text.trim();
    final results = q.isEmpty ? const [] : db.catalog(query: q, limit: 30);
    final owned = db.ownedRawgIds();
    return Scaffold(
      appBar: AppBar(title: const Text('Agregar juego')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _search,
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar en tu catálogo',
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final g in results)
                  ListTile(
                    leading: CoverThumb(g.coverUrl),
                    title: Text(g.title),
                    subtitle: Text(
                      [
                        if (g.year != null) '${g.year}',
                        if (owned.contains(g.rawgId)) 'ya en tu colección',
                      ].join(' · '),
                    ),
                    onTap: () async {
                      final uid = await showGameForm(context, from: g);
                      if (uid != null && context.mounted) {
                        Navigator.of(context).pop(uid);
                      }
                    },
                  ),
                if (q.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.travel_explore),
                    title: Text('Buscar "$q" en RAWG'),
                    onTap: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        builder: (_) => RawgSearchScreen(initialQuery: q),
                      ),
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.edit_note),
                  title: const Text('Agregar a mano'),
                  subtitle: const Text('Sin datos del catálogo'),
                  onTap: () async {
                    final uid = await showGameForm(context);
                    if (uid != null && context.mounted) {
                      Navigator.of(context).pop(uid);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
