import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../db/app_database.dart';
import '../models.dart';
import '../widgets/game_widgets.dart';
import 'add_game_screen.dart';
import 'bulk_edit_dialog.dart';
import 'game_detail_screen.dart';
import 'saga_screen.dart';

/// Tu colección: todos tus juegos, con filtros por estado y plataforma.
class MyGamesScreen extends StatefulWidget {
  const MyGamesScreen({super.key});

  @override
  State<MyGamesScreen> createState() => _MyGamesScreenState();
}

class _MyGamesScreenState extends State<MyGamesScreen> {
  String _query = '';
  GameStatus? _status;
  GameFormat? _format;
  String? _platform;

  /// Dividir la lista por saga.
  bool _bySaga = false;

  bool get _filtered =>
      _query.trim().isNotEmpty ||
      _status != null ||
      _format != null ||
      _platform != null;

  /// Modo selección: tocar una tarjeta la marca en vez de abrirla. Lo marcado
  /// (uids) se conserva al buscar o cambiar filtros.
  bool _selecting = false;
  final _selected = <String>{};

  void _toggle(Game g) => setState(() {
    _selecting = true;
    if (!_selected.remove(g.uid)) _selected.add(g.uid);
  });

  void _endSelection() => setState(() {
    _selecting = false;
    _selected.clear();
  });

  /// Tus juegos que cumplen los filtros. Se buscan por título o por saga.
  List<Game> _filter(List<Game> all) {
    final words = normalizeTitle(_query).split(' ')
      ..removeWhere((w) => w.isEmpty);
    final sagas = {
      for (final s in AppScope.of(context).db.sagas()) s.uid: s.name,
    };
    return all.where((g) {
      if (_status != null && g.status != _status) return false;
      if (_platform != null && !g.platforms.contains(_platform)) {
        return false;
      }
      if (_format != null && g.format != _format) return false;
      final t = normalizeTitle('${g.title} ${sagas[g.sagaUid] ?? ''}');
      return words.every(t.contains);
    }).toList();
  }

  Future<void> _editSelected() async {
    final db = AppScope.of(context).db;
    final games = db.games().where((g) => _selected.contains(g.uid)).toList();
    if (games.isEmpty) return _endSelection();
    final done = await showBulkEdit(context, games);
    // Sigue en modo selección, para acomodar el siguiente grupo.
    if (done && mounted) setState(_selected.clear);
  }

  Future<void> _deleteSelected() async {
    final db = AppScope.of(context).db;
    final games = db.games().where((g) => _selected.contains(g.uid)).toList();
    if (games.isEmpty) return _endSelection();
    // Los nombres, porque puede haber marcados que el filtro no muestra.
    const maxNames = 10;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(
          games.length == 1
              ? '¿Eliminar 1 juego?'
              : '¿Eliminar ${games.length} juegos?',
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final g in games.take(maxNames))
                  Text('• ${[g.title, ?g.platformLabel].join(' · ')}'),
                if (games.length > maxNames)
                  Text('y ${games.length - maxNames} más'),
                const SizedBox(height: 12),
                const Text(
                  'Salen de Mis juegos, pendientes, 100% y tops, con sus '
                  'horas, fechas y notas. No se puede deshacer. En el catálogo '
                  'se queda la información.',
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
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(d).colorScheme.errorContainer,
              foregroundColor: Theme.of(d).colorScheme.onErrorContainer,
            ),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    db.deleteGames([for (final g in games) g.uid]);
    _endSelection();
    showSnack(
      context,
      games.length == 1
          ? '1 juego eliminado'
          : '${games.length} juegos eliminados',
    );
  }

  Future<void> _createSaga() async {
    final db = AppScope.of(context).db;
    final name = await askSagaName(context);
    if (name == null || !mounted) return;
    final uid = db.ensureSaga(name);
    setState(() => _bySaga = true);
    _openSaga(uid);
  }

  void _openSaga(String uid) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => SagaScreen(uid: uid)));

  /// Los juegos divididos por saga, y al final los que no tienen.
  List<Widget> _sagaSlivers(List<Game> shown) {
    final sagas = AppScope.of(context).db.sagas();
    final groups = {for (final s in sagas) s.uid: <Game>[]};
    final none = <Game>[];
    for (final g in shown) {
      (groups[g.sagaUid] ?? none).add(g);
    }
    return [
      for (final s in sagas)
        // Sin filtros también salen las vacías, para poder llenarlas.
        if (groups[s.uid]! case final games
            when games.isNotEmpty || !_filtered) ...[
          SliverToBoxAdapter(
            child: ListTile(
              leading: const Icon(Icons.collections_bookmark),
              title: Text(s.name),
              subtitle: Text(
                games.isEmpty
                    ? 'Sin juegos: toca para agregar'
                    : sagaSummary(games),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openSaga(s.uid),
            ),
          ),
          _grid(games..sort(compareReleased), bottom: 12),
        ],
      if (none.isNotEmpty)
        SliverToBoxAdapter(
          child: ListTile(
            leading: const Icon(Icons.bookmarks_outlined),
            title: const Text('Sin saga'),
            subtitle: Text(
              sagas.isEmpty
                  ? 'Aún no tienes sagas: usa Crear saga'
                  : sagaSummary(none),
            ),
          ),
        ),
      _grid(none, bottom: 96),
    ];
  }

  Widget _grid(List<Game> games, {required double bottom}) => SliverPadding(
    padding: EdgeInsets.fromLTRB(12, 8, 12, bottom),
    sliver: SliverGrid.builder(
      gridDelegate: coverGrid(),
      itemCount: games.length,
      itemBuilder: (context, i) {
        final g = games[i];
        final on = _selected.contains(g.uid);
        return CoverCard(
          selected: on,
          onLongPress: () => _toggle(g),
          title: g.title,
          coverUrl: g.coverUrl,
          subtitle: [
            ?g.platformLabel,
            ?g.format?.label,
            if (g.year != null) '${g.year}',
          ].join(' · '),
          topLeft: StatusPill(g.status),
          topRight: _selecting
              ? SelectMark(on)
              : g.perfect
              ? const Badge100(small: true)
              : null,
          onTap: () => _selecting
              ? _toggle(g)
              : Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => GameDetailScreen(uid: g.uid),
                  ),
                ),
        );
      },
    ),
  );

  Widget? _button(BuildContext context) {
    if (!_selecting) {
      return FloatingActionButton.extended(
        heroTag: 'add_game',
        icon: const Icon(Icons.add),
        label: const Text('Agregar'),
        onPressed: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const AddGameScreen())),
      );
    }
    if (_selected.isEmpty) return null;
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FloatingActionButton(
          heroTag: 'delete_games',
          tooltip: 'Eliminar ${_selected.length}',
          backgroundColor: colors.errorContainer,
          foregroundColor: colors.onErrorContainer,
          onPressed: _deleteSelected,
          child: const Icon(Icons.delete_outline),
        ),
        const SizedBox(width: 12),
        FloatingActionButton.extended(
          heroTag: 'add_game',
          icon: const Icon(Icons.edit_outlined),
          label: Text('Editar ${_selected.length}'),
          onPressed: _editSelected,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // En el teléfono, "atrás" sale primero de la selección.
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _endSelection();
      },
      child: Scaffold(
        floatingActionButton: _button(context),
        body: Column(
          children: [
            if (_selecting)
              SelectionBar(
                count: _selected.length,
                hint: 'Toca los juegos que quieras editar o eliminar',
                onClose: _endSelection,
                onClear: () => setState(_selected.clear),
                onAll: () => setState(
                  () => _selected.addAll([
                    for (final g in _filter(AppScope.of(context).db.games()))
                      g.uid,
                  ]),
                ),
              ),
            Expanded(
              key: const ValueKey('lista'),
              child: DbListener(
                builder: (context) {
                  final db = AppScope.of(context).db;
                  final all = db.games();
                  if (all.isEmpty) {
                    return const EmptyHint(
                      icon: Icons.bookmarks_outlined,
                      text:
                          'Aún no tienes juegos.\nAgrégalos desde el catálogo o con '
                          'el botón Agregar.',
                    );
                  }
                  final shown = _filter(all);
                  final platforms = {
                    for (final g in all) ...g.platforms,
                  }.toList()..sort();
                  int count(GameStatus s) =>
                      all.where((g) => g.status == s).length;
                  return CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                          child: TextField(
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              hintText: 'Buscar en tus ${all.length} juegos',
                              isDense: true,
                            ),
                            onChanged: (v) => setState(() => _query = v),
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
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: FilterChip(
                                  avatar: const Icon(Icons.checklist, size: 18),
                                  label: const Text('Seleccionar'),
                                  selected: _selecting,
                                  onSelected: (on) => on
                                      ? setState(() => _selecting = true)
                                      : _endSelection(),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: FilterChip(
                                  avatar: const Icon(
                                    Icons.collections_bookmark_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Por saga'),
                                  selected: _bySaga,
                                  onSelected: (on) =>
                                      setState(() => _bySaga = on),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ActionChip(
                                  avatar: const Icon(Icons.add, size: 18),
                                  label: const Text('Crear saga'),
                                  onPressed: _createSaga,
                                ),
                              ),
                              for (final s in GameStatus.values)
                                if (count(s) > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: FilterChip(
                                      label: Text('${s.label} (${count(s)})'),
                                      selected: _status == s,
                                      onSelected: (on) => setState(
                                        () => _status = on ? s : null,
                                      ),
                                    ),
                                  ),
                              if (platforms.length > 1)
                                PopupMenuButton<String>(
                                  tooltip: 'Plataforma',
                                  onSelected: (v) => setState(
                                    () => _platform = v.isEmpty ? null : v,
                                  ),
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: '',
                                      child: Text('Todas'),
                                    ),
                                    for (final p in platforms)
                                      CheckedPopupMenuItem(
                                        value: p,
                                        checked: _platform == p,
                                        child: Text(p),
                                      ),
                                  ],
                                  child: Chip(
                                    avatar: const Icon(
                                      Icons.devices_other,
                                      size: 18,
                                    ),
                                    label: Text(_platform ?? 'Plataforma'),
                                    backgroundColor: _platform == null
                                        ? null
                                        : Theme.of(context)
                                              .colorScheme
                                              .secondaryContainer,
                                  ),
                                ),
                              for (final f in GameFormat.values)
                                if (all.any((g) => g.format == f))
                                  Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: FilterChip(
                                      avatar: Icon(formatIcon(f), size: 18),
                                      label: Text(f.label),
                                      selected: _format == f,
                                      onSelected: (on) => setState(
                                        () => _format = on ? f : null,
                                      ),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      if (_bySaga && (shown.isNotEmpty || !_filtered))
                        ..._sagaSlivers(shown)
                      else if (shown.isEmpty)
                        const SliverFillRemaining(
                          hasScrollBody: false,
                          child: EmptyHint(
                            icon: Icons.search_off,
                            text: 'Ningún juego con esos filtros.',
                          ),
                        )
                      else
                        _grid(shown, bottom: 96),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
