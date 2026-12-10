import 'dart:async';

import 'package:flutter/foundation.dart';

import '../db/app_database.dart';
import '../models.dart';
import 'cover_cache.dart';
import 'rawg.dart';

/// Descarga el catálogo de RAWG por plataforma, página por página, al
/// catálogo local. Varias plataformas se descargan una tras otra (en cola).
/// Se puede pausar y continuar después: el avance queda guardado por
/// plataforma.
class CatalogDownloader extends ChangeNotifier {
  CatalogDownloader._();
  static final instance = CatalogDownloader._();

  /// Cada plataforma en cola con las opciones que se eligieron para ella.
  final _queue = <({int id, int? maxGames, bool covers})>[];
  int? _platformId;
  String? _platformName;
  int _savedThisRun = 0;
  int _target = 0;
  bool _stop = false;

  /// Por qué se detuvo la última descarga (null si no hubo error).
  String? error;

  /// Portadas que se bajan a la vez.
  static const _parallelCovers = 8;

  bool get running => _platformId != null;
  int? get platformId => _platformId;
  String? get platformName => _platformName;
  int get savedThisRun => _savedThisRun;
  int get target => _target;

  /// Plataformas que esperan su turno.
  List<int> get queue => [for (final q in _queue) q.id];
  bool isQueued(int id) => _queue.any((q) => q.id == id);

  /// Se pidió pausar y falta que termine la consulta en curso.
  bool get stopping => running && _stop;

  /// Descarga [platforms] una tras otra: hasta [maxGames] juegos más de cada
  /// una (null = todos). Con [covers] también guarda las portadas para
  /// verlas sin internet. Si ya hay una descarga, las agrega a la cola.
  Future<void> start(
    AppDatabase db,
    List<Platform> platforms, {
    int? maxGames,
    bool covers = false,
  }) async {
    for (final p in platforms) {
      if ((p.id != _platformId || _stop) && !isQueued(p.id)) {
        _queue.add((id: p.id, maxGames: maxGames, covers: covers));
      }
    }
    error = null;
    notifyListeners();
    if (running) return;
    // Pausar vacía la cola; lo que se agregue después sí se descarga.
    while (_queue.isNotEmpty) {
      _stop = false;
      final next = _queue.removeAt(0);
      final pl = db.platforms().where((p) => p.id == next.id).firstOrNull;
      if (pl == null) continue;
      await _download(db, pl, maxGames: next.maxGames, covers: next.covers);
      if (error != null) break;
    }
    _queue.clear();
    notifyListeners();
  }

  Future<void> _download(
    AppDatabase db,
    Platform platform, {
    int? maxGames,
    bool covers = false,
  }) async {
    final key = db.rawgKey;
    if (key == null) return;
    final client = RawgClient(key);
    _platformId = platform.id;
    _platformName = platform.name;
    _savedThisRun = 0;
    final remaining =
        (platform.gamesCount ?? 0) -
        (platform.complete ? 0 : platform.downloaded);
    _target = maxGames == null || maxGames > remaining ? remaining : maxGames;
    notifyListeners();
    if (platform.complete) db.resetPlatform(platform.id);
    var page = platform.complete || platform.nextPage == null
        ? 1
        : platform.nextPage!;
    try {
      while (!_stop && (maxGames == null || _savedThisRun < maxGames)) {
        final res = await client.platformGames(platform.id, page);
        db.saveCatalog(
          res.games,
          popularityFrom: (page - 1) * RawgClient.pageSize,
        );
        _savedThisRun += res.games.length;
        db.platformProgress(
          platform.id,
          nextPage: res.hasNext ? page + 1 : 0,
          added: res.games.length,
        );
        notifyListeners();
        if (covers) {
          final urls = [for (final g in res.games) ?g.coverUrl];
          for (var i = 0; i < urls.length && !_stop; i += _parallelCovers) {
            await Future.wait([
              for (final url in urls.skip(i).take(_parallelCovers))
                ?CoverCache.instance?.get(url),
            ]);
          }
        }
        if (!res.hasNext) break;
        page++;
        // Sin prisa: no saturar la API.
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    } on RawgException catch (e) {
      error = e.message;
    } catch (e) {
      error = 'No se pudo descargar: $e';
    } finally {
      client.close();
      _platformId = null;
      _platformName = null;
      notifyListeners();
    }
  }

  /// Pausa la descarga actual y vacía la cola.
  void stop() {
    _stop = true;
    _queue.clear();
    notifyListeners();
  }

  /// Saca una plataforma de la cola (sin tocar la que se descarga ahora).
  void unqueue(int id) {
    _queue.removeWhere((q) => q.id == id);
    notifyListeners();
  }
}
