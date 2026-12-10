import 'package:flutter/material.dart';

import '../db/app_database.dart';
import '../models.dart';
import 'game_widgets.dart';

/// Hoja para elegir uno o varios de tus juegos. Devuelve null si se cerró.
Future<List<Game>?> pickGames(
  BuildContext context, {
  required List<Game> games,
  required String title,
  required String hint,
  required String emptyText,
  required String Function(Game) subtitle,
  String query = '',
}) => showModalBottomSheet<List<Game>>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _GamePicker(
    games: games,
    title: title,
    hint: hint,
    emptyText: emptyText,
    subtitle: subtitle,
    query: query,
  ),
);

class _GamePicker extends StatefulWidget {
  const _GamePicker({
    required this.games,
    required this.title,
    required this.hint,
    required this.emptyText,
    required this.subtitle,
    required this.query,
  });

  final List<Game> games;
  final String title;
  final String hint;
  final String emptyText;
  final String Function(Game) subtitle;

  /// Búsqueda con la que abre.
  final String query;

  @override
  State<_GamePicker> createState() => _GamePickerState();
}

class _GamePickerState extends State<_GamePicker> {
  late final _search = TextEditingController(text: widget.query);
  final _picked = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = normalizeTitle(_search.text).split(' ')
      ..removeWhere((w) => w.isEmpty);
    final shown = widget.games
        .where((g) => words.every(normalizeTitle(g.title).contains))
        .toList();
    final all = shown.isNotEmpty && shown.every((g) => _picked.contains(g.uid));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: all ? 'Desmarcar estos' : 'Marcar todos estos',
                  icon: Icon(all ? Icons.deselect : Icons.select_all),
                  onPressed: shown.isEmpty
                      ? null
                      : () => setState(() {
                          final ids = [for (final g in shown) g.uid];
                          all ? _picked.removeAll(ids) : _picked.addAll(ids);
                        }),
                ),
                FilledButton(
                  onPressed: _picked.isEmpty
                      ? null
                      : () => Navigator.pop(context, [
                          for (final g in widget.games)
                            if (_picked.contains(g.uid)) g,
                        ]),
                  child: Text(
                    _picked.isEmpty ? 'Agregar' : 'Agregar ${_picked.length}',
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: widget.hint,
                isDense: true,
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Ver todos',
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? EmptyHint(
                    icon: Icons.bookmarks_outlined,
                    text: words.isEmpty
                        ? widget.emptyText
                        : 'Ninguno con esa búsqueda.',
                  )
                : ListView.builder(
                    controller: scroll,
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final g = shown[i];
                      final on = _picked.contains(g.uid);
                      return CheckboxListTile(
                        value: on,
                        onChanged: (_) => setState(
                          () => on ? _picked.remove(g.uid) : _picked.add(g.uid),
                        ),
                        secondary: CoverThumb(g.coverUrl, width: 64),
                        title: Text(g.title),
                        subtitle: Text(widget.subtitle(g)),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
