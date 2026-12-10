import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_scope.dart';
import '../models.dart';
import '../services/rawg.dart';
import '../theme.dart';
import '../widgets/game_widgets.dart';
import 'catalog_screen.dart' show MetacriticBox;
import 'game_detail_screen.dart';
import 'game_form.dart';

/// Ficha de un juego del catálogo, con la información guardada. Si aún no
/// tiene la ficha completa y hay internet, la descarga y la guarda.
class CatalogDetailScreen extends StatefulWidget {
  const CatalogDetailScreen({super.key, required this.rawgId});

  final int rawgId;

  @override
  State<CatalogDetailScreen> createState() => _CatalogDetailScreenState();
}

class _CatalogDetailScreenState extends State<CatalogDetailScreen> {
  bool _loading = false;
  String? _error;
  bool _expanded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final db = AppScope.of(context).db;
    final g = db.catalogGame(widget.rawgId);
    if (g != null && !g.detailed && db.rawgKey != null && !_loading) {
      _fetch();
    }
  }

  Future<void> _fetch() async {
    final db = AppScope.of(context).db;
    final key = db.rawgKey;
    if (key == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final client = RawgClient(key);
    try {
      db.saveCatalog([await client.details(widget.rawgId)]);
    } on RawgException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      client.close();
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DbListener(
        builder: (context) {
          final db = AppScope.of(context).db;
          final g = db.catalogGame(widget.rawgId);
          if (g == null) {
            return Scaffold(
              appBar: AppBar(),
              body: const EmptyHint(
                icon: Icons.help_outline,
                text: 'Este juego ya no está en el catálogo.',
              ),
            );
          }
          final mine = db.gamesForRawg(g.rawgId);
          final theme = Theme.of(context);
          final facts = <(String, String)>[
            if (g.released != null) ('Lanzamiento', formatDay(g.released)),
            if (g.developers.isNotEmpty)
              ('Desarrollador', g.developers.join(', ')),
            if (g.publishers.isNotEmpty) ('Editor', g.publishers.join(', ')),
            if (g.playtime != null) ('Duración promedio', '~${g.playtime} h'),
            if (g.rating != null && g.rating! > 0)
              ('Usuarios de RAWG', '${g.rating!.toStringAsFixed(1)} / 5'),
            if (g.esrb != null) ('Clasificación', g.esrb!),
          ];
          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 240,
                actions: [
                  if (db.rawgKey != null)
                    IconButton(
                      tooltip: 'Actualizar desde RAWG',
                      icon: const Icon(Icons.refresh),
                      onPressed: _loading ? null : _fetch,
                    ),
                  PopupMenuButton<String>(
                    onSelected: (v) {
                      final url = v == 'rawg'
                          ? 'https://rawg.io/games/${g.slug ?? g.rawgId}'
                          : g.website;
                      if (url != null) {
                        launchUrl(
                          Uri.parse(url),
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'rawg',
                        child: Text('Abrir en RAWG'),
                      ),
                      if (g.website != null)
                        const PopupMenuItem(
                          value: 'web',
                          child: Text('Sitio oficial'),
                        ),
                    ],
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      CoverImage(g.coverUrl),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xEE0A0A0A)],
                            stops: [0.5, 1],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  g.title,
                                  style: theme.textTheme.headlineSmall,
                                ),
                              ),
                              if (g.metacritic != null)
                                MetacriticBox(g.metacritic!),
                            ],
                          ),
                          if (_loading)
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: LinearProgressIndicator(),
                            ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ),
                          const SizedBox(height: 12),
                          _MineCard(game: g, mine: mine),
                          const SizedBox(height: 16),
                          for (final (label, value) in facts)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 150,
                                    child: Text(
                                      label,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  Expanded(child: Text(value)),
                                ],
                              ),
                            ),
                          if (g.platforms.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Plataformas',
                              style: theme.textTheme.titleSmall,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final pl in g.platforms)
                                  Chip(
                                    label: Text(pl),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                          ],
                          if (g.genres.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text('Géneros', style: theme.textTheme.titleSmall),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final ge in g.genres)
                                  Chip(
                                    label: Text(ge),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                          ],
                          if (g.description != null) ...[
                            const SizedBox(height: 16),
                            Text(
                              'Descripción',
                              style: theme.textTheme.titleSmall,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              g.description!,
                              maxLines: _expanded ? null : 6,
                              overflow: _expanded
                                  ? TextOverflow.visible
                                  : TextOverflow.fade,
                            ),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _expanded = !_expanded),
                              child: Text(_expanded ? 'Ver menos' : 'Ver más'),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Text(
                            'Datos de RAWG.io',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Lo que tienes de este juego, o el botón para agregarlo.
class _MineCard extends StatelessWidget {
  const _MineCard({required this.game, required this.mine});

  final CatalogGame game;
  final List<Game> mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final m in mine)
              ListTile(
                leading: Icon(
                  statusIcon(m.status),
                  color: statusColor(m.status, theme.colorScheme),
                ),
                title: Text([m.status.label, ?m.platformLabel].join(' · ')),
                subtitle: switch ([
                  if (m.topPosition != null)
                    '#${m.topPosition! + 1} en tu super top',
                  for (final MapEntry(:key, :value) in m.platformTops.entries)
                    '#${value + 1} en tu top de $key',
                ]) {
                  final List<String> l when l.isNotEmpty => Text(l.join(' · ')),
                  _ => null,
                },
                trailing: m.perfect ? const Badge100() : null,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => GameDetailScreen(uid: m.uid),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: mine.isEmpty
                  ? FilledButton.icon(
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Agregar a mis juegos'),
                      onPressed: () => showGameForm(context, from: game),
                    )
                  : OutlinedButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar otra consola'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.onSurface,
                      ),
                      onPressed: () => showGameForm(context, game: mine.first),
                    ),
            ),
            if (mine.isEmpty && game.playtime != null)
              Text(
                'Unas ${game.playtime} h de juego en promedio',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: gold),
              ),
          ],
        ),
      ),
    );
  }
}
