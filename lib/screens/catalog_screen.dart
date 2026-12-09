import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../db/app_database.dart';
import '../widgets/game_widgets.dart';
import 'catalog_detail_screen.dart';
import 'download_screen.dart';
import 'rawg_search_screen.dart';

/// Catálogo: todo lo descargado de RAWG y guardado en este dispositivo.
/// Se explora sin internet.
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';
  String? _platform;
  String? _genre;
  CatalogSort _sort = CatalogSort.popular;
  int _limit = 60;
  int _lastCount = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600 && _lastCount >= _limit) {
        setState(() => _limit += 60);
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _reset(void Function() change) => setState(() {
    change();
    _limit = 60;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  });

  void _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Future<void> _pick({
    required String title,
    required List<String> options,
    required String? current,
    required void Function(String?) onPicked,
  }) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (d) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (d, scroll) => ListView(
          controller: scroll,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(title, style: Theme.of(d).textTheme.titleMedium),
            ),
            ListTile(
              title: const Text('Todos'),
              trailing: current == null ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(d, ''),
            ),
            for (final o in options)
              ListTile(
                title: Text(o),
                trailing: current == o ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(d, o),
              ),
          ],
        ),
      ),
    );
    if (picked != null) _reset(() => onPicked(picked.isEmpty ? null : picked));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'catalog_search',
        icon: const Icon(Icons.travel_explore),
        label: const Text('Buscar en RAWG'),
        onPressed: () => _open(context, const RawgSearchScreen()),
      ),
      body: DbListener(
        builder: (context) {
          final db = AppScope.of(context).db;
          final total = db.catalogCount();
          if (total == 0) {
            return EmptyHint(
              icon: Icons.cloud_download_outlined,
              text:
                  'El catálogo está vacío.\nBusca juegos en RAWG o descarga '
                  'el catálogo completo de tus plataformas: todo se guarda en '
                  'este dispositivo y se ve sin internet.',
              action: FilledButton.icon(
                icon: const Icon(Icons.download),
                label: const Text('Descargar catálogo'),
                onPressed: () => _open(context, const DownloadScreen()),
              ),
            );
          }
          final games = db.catalog(
            query: _query,
            platform: _platform,
            genre: _genre,
            sort: _sort,
            limit: _limit,
          );
          _lastCount = games.length;
          final owned = db.ownedRawgIds();
          return CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Buscar en $total juegos guardados',
                      isDense: true,
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _search.clear();
                                _reset(() => _query = '');
                              },
                            ),
                    ),
                    onChanged: (v) => _reset(() => _query = v),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      FilterChip(
                        avatar: const Icon(Icons.devices_other, size: 18),
                        label: Text(_platform ?? 'Plataforma'),
                        selected: _platform != null,
                        onSelected: (_) => _pick(
                          title: 'Plataforma',
                          options: db.platformNames(),
                          current: _platform,
                          onPicked: (v) => _platform = v,
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilterChip(
                        avatar: const Icon(Icons.category_outlined, size: 18),
                        label: Text(_genre ?? 'Género'),
                        selected: _genre != null,
                        onSelected: (_) => _pick(
                          title: 'Género',
                          options: db.catalogGenres(),
                          current: _genre,
                          onPicked: (v) => _genre = v,
                        ),
                      ),
                      const SizedBox(width: 6),
                      PopupMenuButton<CatalogSort>(
                        tooltip: 'Ordenar',
                        onSelected: (s) => _reset(() => _sort = s),
                        itemBuilder: (_) => [
                          for (final s in CatalogSort.values)
                            CheckedPopupMenuItem(
                              value: s,
                              checked: s == _sort,
                              child: Text(s.label),
                            ),
                        ],
                        child: Chip(
                          avatar: const Icon(Icons.sort, size: 18),
                          label: Text(_sort.label),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ActionChip(
                        avatar: const Icon(Icons.download, size: 18),
                        label: const Text('Descargar'),
                        onPressed: () => _open(context, const DownloadScreen()),
                      ),
                    ],
                  ),
                ),
              ),
              if (games.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyHint(
                    icon: Icons.search_off,
                    text:
                        'Nada con esos filtros en el catálogo guardado.\n'
                        'Prueba "Buscar en RAWG".',
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  sliver: SliverGrid.builder(
                    gridDelegate: coverGrid(),
                    itemCount: games.length,
                    itemBuilder: (context, i) {
                      final g = games[i];
                      return CoverCard(
                        title: g.title,
                        coverUrl: g.coverUrl,
                        subtitle: [
                          if (g.year != null) '${g.year}',
                          if (g.genres.isNotEmpty) g.genres.first,
                        ].join(' · '),
                        topRight: owned.contains(g.rawgId)
                            ? const _InCollection()
                            : null,
                        topLeft: g.metacritic == null
                            ? null
                            : MetacriticBox(g.metacritic!),
                        onTap: () =>
                            _open(context, CatalogDetailScreen(rawgId: g.rawgId)),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _InCollection extends StatelessWidget {
  const _InCollection();

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'En tu colección',
    child: CircleAvatar(
      radius: 13,
      backgroundColor: Theme.of(context).colorScheme.primary,
      child: const Icon(Icons.bookmark, size: 15, color: Colors.white),
    ),
  );
}

/// Calificación de Metacritic con su color.
class MetacriticBox extends StatelessWidget {
  const MetacriticBox(this.score, {super.key});
  final int score;

  @override
  Widget build(BuildContext context) {
    final c = score >= 75
        ? const Color(0xFF66CC33)
        : score >= 50
        ? const Color(0xFFFFCC33)
        : const Color(0xFFFF0000);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.75),
        border: Border.all(color: c),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$score',
        style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}
