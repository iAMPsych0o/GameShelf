import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../models.dart';
import '../services/catalog_download.dart';
import '../services/rawg.dart';
import '../widgets/game_widgets.dart';
import 'library_covers_tile.dart';
import 'settings_screen.dart';

final _n = NumberFormat.decimalPattern('es');

/// Juegos que faltan por descargar de una plataforma.
int _remaining(Platform p) =>
    (p.gamesCount ?? 0) - (p.complete ? 0 : p.downloaded);

/// Descarga el catálogo de RAWG por plataforma al dispositivo. Se pueden
/// marcar varias y descargarlas de golpe (una tras otra).
class DownloadScreen extends StatefulWidget {
  const DownloadScreen({super.key});

  @override
  State<DownloadScreen> createState() => _DownloadScreenState();
}

class _DownloadScreenState extends State<DownloadScreen> {
  bool _loading = false;
  String? _error;
  bool _all = false;
  final _selected = <int>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final db = AppScope.of(context).db;
    if (db.platforms().isEmpty && db.rawgKey != null && !_loading) {
      _loadPlatforms();
    }
  }

  Future<void> _loadPlatforms() async {
    final db = AppScope.of(context).db;
    final key = db.rawgKey;
    if (key == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final client = RawgClient(key);
    try {
      db.savePlatforms(await client.platforms());
    } on RawgException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      client.close();
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Pregunta cuántos juegos y si con portadas, y descarga [platforms].
  Future<void> _start(List<Platform> platforms) async {
    if (platforms.isEmpty) return;
    final db = AppScope.of(context).db;
    final one = platforms.length == 1 ? platforms.first : null;
    final biggest = platforms.map(_remaining).fold(0, (a, b) => a > b ? a : b);
    int? max = biggest > 2000 ? 2000 : null;
    var covers = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setState) {
          final games = platforms.fold(
            0,
            (a, p) =>
                a +
                (max == null || max! > _remaining(p) ? _remaining(p) : max!),
          );
          return AlertDialog(
            title: Text(one?.name ?? '${platforms.length} plataformas'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      one == null
                          ? '${platforms.map((p) => p.name).join(', ')}.\n'
                                'Se descargan una tras otra, de los juegos '
                                'más populares a los menos.'
                          : one.complete
                          ? 'Ya se descargó completo. Se vuelve a descargar '
                                'para actualizar los datos.'
                          : one.downloaded > 0
                          ? 'Llevas ${_n.format(one.downloaded)} de '
                                '${_n.format(one.gamesCount ?? 0)}. Continúa '
                                'donde se quedó.'
                          : 'Tiene ${_n.format(one.gamesCount ?? 0)} juegos '
                                'en RAWG. Se descargan de los más populares a '
                                'los menos.',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      one == null
                          ? '¿Cuántos juegos de cada una?'
                          : '¿Cuántos juegos?',
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final v in [500, 2000, 10000, null])
                          if (v == null || v < biggest)
                            ChoiceChip(
                              label: Text(v == null ? 'Todos' : _n.format(v)),
                              selected: max == v,
                              onSelected: (_) => setState(() => max = v),
                            ),
                      ],
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: covers,
                      onChanged: (v) => setState(() => covers = v ?? false),
                      title: const Text('Guardar también las portadas'),
                      subtitle: const Text(
                        'Para verlas sin internet. Tarda más y ocupa unos '
                        '40 KB por juego.',
                      ),
                    ),
                    Text(
                      'Unos ${_n.format(games)} juegos '
                      '(${_n.format((games / RawgClient.pageSize).ceil())} '
                      'consultas a RAWG; tu key gratuita permite 20,000 al '
                      'mes).',
                      style: Theme.of(d).textTheme.bodySmall,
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
                child: const Text('Descargar'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) return;
    setState(_selected.clear);
    await CatalogDownloader.instance.start(
      db,
      platforms,
      maxGames: max,
      covers: covers,
    );
    final err = CatalogDownloader.instance.error;
    if (mounted && err != null) showSnack(context, err);
  }

  Future<void> _clear() async {
    final db = AppScope.of(context).db;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Borrar el catálogo descargado?'),
        content: const Text(
          'Se borra la información descargada de RAWG en este dispositivo. '
          'Tus juegos, pendientes, 100% y top no se tocan. Lo puedes volver '
          'a descargar cuando quieras.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok == true) db.clearCatalog();
  }

  @override
  Widget build(BuildContext context) {
    final db = AppScope.of(context).db;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selected.isEmpty
              ? 'Descargar catálogo'
              : '${_selected.length} seleccionadas',
        ),
        actions: [
          if (_selected.isNotEmpty)
            IconButton(
              tooltip: 'Quitar selección',
              icon: const Icon(Icons.deselect),
              onPressed: () => setState(_selected.clear),
            ),
          IconButton(
            tooltip: 'Actualizar lista de plataformas',
            icon: const Icon(Icons.refresh),
            onPressed: _loading || db.rawgKey == null ? null : _loadPlatforms,
          ),
          PopupMenuButton<void>(
            itemBuilder: (_) => [
              PopupMenuItem(
                onTap: _clear,
                child: const Text('Borrar catálogo descargado'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: _selected.isEmpty
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.download),
              label: Text('Descargar ${_selected.length}'),
              onPressed: () => _start([
                for (final p in db.platforms())
                  if (_selected.contains(p.id)) p,
              ]),
            ),
      body: db.rawgKey == null
          ? EmptyHint(
              icon: Icons.key_outlined,
              text: 'Primero pega tu API key de RAWG en Ajustes.',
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
          : ListenableBuilder(
              listenable: CatalogDownloader.instance,
              builder: (context, _) => DbListener(
                builder: (context) {
                  final dl = CatalogDownloader.instance;
                  final all = db.platforms();
                  final started = all.where((p) => p.downloaded > 0).toList();
                  final rest = all.where((p) => p.downloaded == 0).toList();
                  final shown = _all ? rest : rest.take(15).toList();
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 96),
                        children: [
                          if (_loading) const LinearProgressIndicator(),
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
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'Marca tus plataformas y pulsa Descargar, o usa '
                              'el botón de cada una. Lo descargado queda '
                              'guardado en este dispositivo '
                              '(${_n.format(db.catalogCount())} juegos ahora) '
                              'y aparece en Catálogo.',
                            ),
                          ),
                          const LibraryCoversTile(),
                          if (dl.running) _progress(context, dl, all),
                          if (!dl.running && dl.error != null)
                            ListTile(
                              leading: Icon(
                                Icons.error_outline,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              title: const Text('La descarga se detuvo'),
                              subtitle: Text(
                                '${dl.error}\nLo descargado está guardado: '
                                'pulsa ▶ en la plataforma para continuar.',
                              ),
                            ),
                          if (started.isNotEmpty)
                            _header(context, 'Descargadas'),
                          for (final pl in started) _tile(context, pl, dl),
                          if (rest.isNotEmpty) _header(context, 'Plataformas'),
                          for (final pl in shown) _tile(context, pl, dl),
                          if (!_all && rest.length > shown.length)
                            TextButton(
                              onPressed: () => setState(() => _all = true),
                              child: Text('Ver las ${rest.length} plataformas'),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }

  Widget _progress(
    BuildContext context,
    CatalogDownloader dl,
    List<Platform> all,
  ) {
    final queued = [
      for (final id in dl.queue) ?all.where((p) => p.id == id).firstOrNull,
    ];
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Descargando ${dl.platformName}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.pause),
                  label: Text(dl.stopping ? 'Pausando…' : 'Pausar'),
                  onPressed: dl.stopping ? null : dl.stop,
                ),
              ],
            ),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: dl.target == 0
                  ? null
                  : (dl.savedThisRun / dl.target).clamp(0, 1),
            ),
            const SizedBox(height: 4),
            Text(
              '${_n.format(dl.savedThisRun)} de ${_n.format(dl.target)}'
              '${queued.isEmpty ? '' : ' · después: '
                        '${queued.map((p) => p.name).join(', ')}'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _tile(BuildContext context, Platform pl, CatalogDownloader dl) {
    final theme = Theme.of(context);
    final total = pl.gamesCount ?? 0;
    final running = dl.platformId == pl.id;
    final queued = dl.isQueued(pl.id);
    final selected = _selected.contains(pl.id);
    void toggle() => setState(
      () => selected ? _selected.remove(pl.id) : _selected.add(pl.id),
    );
    return ListTile(
      selected: selected,
      selectedTileColor: theme.colorScheme.primaryContainer.withValues(
        alpha: 0.35,
      ),
      selectedColor: theme.colorScheme.onSurface,
      onTap: running || queued ? null : toggle,
      leading: Checkbox(
        value: selected,
        onChanged: running || queued ? null : (_) => toggle(),
      ),
      title: Text(pl.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            running
                ? 'Descargando…'
                : queued
                ? 'En cola'
                : pl.complete
                ? 'Completo · ${_n.format(pl.downloaded)} juegos'
                : pl.downloaded > 0
                ? '${_n.format(pl.downloaded)} de ${_n.format(total)}'
                : '${_n.format(total)} juegos en RAWG',
          ),
          if (pl.downloaded > 0 && total > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: LinearProgressIndicator(
                value: (pl.downloaded / total).clamp(0, 1),
              ),
            ),
        ],
      ),
      trailing: running
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : queued
          ? IconButton(
              tooltip: 'Sacar de la cola',
              icon: const Icon(Icons.close),
              onPressed: () => dl.unqueue(pl.id),
            )
          : IconButton(
              tooltip: pl.complete
                  ? 'Actualizar ${pl.name}'
                  : pl.downloaded > 0
                  ? 'Continuar ${pl.name}'
                  : 'Descargar ${pl.name}',
              icon: Icon(
                pl.complete
                    ? Icons.refresh
                    : pl.downloaded > 0
                    ? Icons.play_arrow
                    : Icons.download,
              ),
              onPressed: () => _start([pl]),
            ),
    );
  }
}
