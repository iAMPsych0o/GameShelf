import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models.dart';
import '../services/rawg.dart';
import '../widgets/game_widgets.dart';
import 'catalog_detail_screen.dart';
import 'settings_screen.dart';

/// Busca en RAWG. Lo que se encuentra se guarda en el catálogo local.
class RawgSearchScreen extends StatefulWidget {
  const RawgSearchScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  State<RawgSearchScreen> createState() => _RawgSearchScreenState();
}

class _RawgSearchScreenState extends State<RawgSearchScreen> {
  late final _search = TextEditingController(text: widget.initialQuery);
  List<CatalogGame> _results = const [];
  int _count = 0;
  int _page = 1;
  bool _hasNext = false;
  bool _busy = false;
  String? _error;
  String _lastQuery = '';

  @override
  void initState() {
    super.initState();
    if ((widget.initialQuery ?? '').trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _run());
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _run({bool more = false}) async {
    final db = AppScope.of(context).db;
    final key = db.rawgKey;
    final query = more ? _lastQuery : _search.text.trim();
    if (key == null || query.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final client = RawgClient(key);
    try {
      final page = more ? _page + 1 : 1;
      final res = await client.search(query, page: page);
      db.saveCatalog(res.games);
      if (!mounted) return;
      setState(() {
        _lastQuery = query;
        _page = page;
        _count = res.count;
        _hasNext = res.hasNext;
        _results = more ? [..._results, ...res.games] : res.games;
      });
    } on RawgException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = AppScope.of(context).db;
    final hasKey = db.rawgKey != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Buscar en RAWG')),
      body: !hasKey
          ? EmptyHint(
              icon: Icons.key_outlined,
              text:
                  'Para buscar en RAWG necesitas una API key gratuita.\n'
                  'Sácala en rawg.io/apidocs y pégala en Ajustes.',
              action: FilledButton(
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                  if (mounted) setState(() {});
                },
                child: const Text('Ir a Ajustes'),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: _search,
                    autofocus: widget.initialQuery == null,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Nombre del juego',
                      isDense: true,
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.arrow_forward),
                        onPressed: _busy ? null : _run,
                      ),
                    ),
                    onSubmitted: (_) => _run(),
                  ),
                ),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (_results.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '$_count resultados · se guardan en tu catálogo',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: _results.length + (_hasNext ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i == _results.length) {
                        return Padding(
                          padding: const EdgeInsets.all(12),
                          child: Center(
                            child: OutlinedButton(
                              onPressed: _busy ? null : () => _run(more: true),
                              child: const Text('Ver más'),
                            ),
                          ),
                        );
                      }
                      final g = _results[i];
                      return ListTile(
                        leading: CoverThumb(g.coverUrl),
                        title: Text(g.title),
                        subtitle: Text(
                          [
                            if (g.year != null) '${g.year}',
                            if (g.platforms.isNotEmpty)
                              g.platforms.take(3).join(', '),
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                CatalogDetailScreen(rawgId: g.rawgId),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
