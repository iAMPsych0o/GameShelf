import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../models.dart';
import '../services/catalog_download.dart';
import '../services/rawg.dart';
import '../widgets/game_widgets.dart';
import 'settings_screen.dart';

final _n = NumberFormat.decimalPattern('es');

/// Descarga el catálogo de RAWG por plataforma al dispositivo.
class DownloadScreen extends StatefulWidget {
  const DownloadScreen({super.key});

  @override
  State<DownloadScreen> createState() => _DownloadScreenState();
}

class _DownloadScreenState extends State<DownloadScreen> {
  bool _loading = false;
  String? _error;
  bool _all = false;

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

  Future<void> _start(Platform pl) async {
    final db = AppScope.of(context).db;
    final remaining = (pl.gamesCount ?? 0) - (pl.complete ? 0 : pl.downloaded);
    int? max = remaining > 2000 ? 2000 : null;
    var covers = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setState) => AlertDialog(
          title: Text(pl.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pl.complete
                    ? 'Ya se descargó completo. Se vuelve a descargar para '
                          'actualizar los datos.'
                    : pl.downloaded > 0
                    ? 'Llevas ${_n.format(pl.downloaded)} de '
                          '${_n.format(pl.gamesCount ?? 0)}. Continúa donde '
                          'se quedó, de los más populares a los menos.'
                    : 'Tiene ${_n.format(pl.gamesCount ?? 0)} juegos en RAWG. '
                          'Se descargan de los más populares a los menos.',
              ),
              const SizedBox(height: 12),
              const Text('¿Cuántos juegos?'),
              Wrap(
                spacing: 6,
                children: [
                  for (final v in [500, 2000, 10000, null])
                    if (v == null || v < remaining)
                      ChoiceChip(
                        label: Text(
                          v == null ? 'Todos' : _n.format(v),
                        ),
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
                  'Para verlas sin internet. Tarda más y ocupa unos 40 KB '
                  'por juego.',
                ),
              ),
              Text(
                'Cada 40 juegos es una consulta a RAWG (tu key gratuita '
                'permite 20,000 al mes).',
                style: Theme.of(d).textTheme.bodySmall,
              ),
            ],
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
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await CatalogDownloader.instance.start(
      db,
      pl,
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
        title: const Text('Descargar catálogo'),
        actions: [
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
                  final shown = _all ? rest : rest.take(12).toList();
                  return ListView(
                    padding: const EdgeInsets.only(bottom: 32),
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
                          'Elige tus plataformas. Lo descargado queda guardado '
                          'en este dispositivo (${_n.format(db.catalogCount())} '
                          'juegos ahora) y aparece en Catálogo.',
                        ),
                      ),
                      if (dl.running)
                        Card(
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          child: ListTile(
                            leading: const SizedBox.square(
                              dimension: 24,
                              child: CircularProgressIndicator(strokeWidth: 3),
                            ),
                            title: Text('Descargando ${dl.platformName}'),
                            subtitle: Text(
                              '${_n.format(dl.savedThisRun)} de '
                              '${_n.format(dl.target)}',
                            ),
                            trailing: TextButton(
                              onPressed: dl.stop,
                              child: const Text('Pausar'),
                            ),
                          ),
                        ),
                      if (started.isNotEmpty) _header(context, 'Descargadas'),
                      for (final pl in started) _tile(context, pl, dl),
                      if (rest.isNotEmpty) _header(context, 'Plataformas'),
                      for (final pl in shown) _tile(context, pl, dl),
                      if (!_all && rest.length > shown.length)
                        TextButton(
                          onPressed: () => setState(() => _all = true),
                          child: Text('Ver las ${rest.length} plataformas'),
                        ),
                    ],
                  );
                },
              ),
            ),
    );
  }

  Widget _header(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _tile(BuildContext context, Platform pl, CatalogDownloader dl) {
    final total = pl.gamesCount ?? 0;
    final running = dl.platformId == pl.id;
    return ListTile(
      title: Text(pl.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            pl.complete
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
          : IconButton(
              tooltip: pl.downloaded > 0 && !pl.complete
                  ? 'Continuar'
                  : 'Descargar',
              icon: Icon(
                pl.complete
                    ? Icons.refresh
                    : pl.downloaded > 0
                    ? Icons.play_arrow
                    : Icons.download,
              ),
              onPressed: dl.running ? null : () => _start(pl),
            ),
    );
  }
}
