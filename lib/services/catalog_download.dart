import 'dart:async';

import 'package:flutter/foundation.dart';

import '../db/app_database.dart';
import '../models.dart';
import 'cover_cache.dart';
import 'rawg.dart';

/// Descarga el catálogo de una plataforma desde RAWG, página por página, al
/// catálogo local. Se puede pausar y continuar después: el avance queda
/// guardado por plataforma.
class CatalogDownloader extends ChangeNotifier {
  CatalogDownloader._();
  static final instance = CatalogDownloader._();

  int? _platformId;
  String? _platformName;
  int _savedThisRun = 0;
  int _target = 0;
  bool _stop = false;
  String? error;

  bool get running => _platformId != null;
  int? get platformId => _platformId;
  String? get platformName => _platformName;
  int get savedThisRun => _savedThisRun;
  int get target => _target;

  /// Descarga hasta [maxGames] juegos más de [platform] (null = todos).
  /// Con [covers] también guarda las portadas para verlas sin internet.
  Future<void> start(
    AppDatabase db,
    Platform platform, {
    int? maxGames,
    bool covers = false,
  }) async {
    final key = db.rawgKey;
    if (running || key == null) return;
    final client = RawgClient(key);
    _platformId = platform.id;
    _platformName = platform.name;
    _savedThisRun = 0;
    _target = maxGames ?? (platform.gamesCount ?? 0) - platform.downloaded;
    _stop = false;
    error = null;
    notifyListeners();
    var page = platform.nextPage == null || platform.nextPage == 0
        ? 1
        : platform.nextPage!;
    if (platform.complete) db.resetPlatform(platform.id);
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
          final cache = CoverCache.instance;
          for (final g in res.games) {
            if (_stop) break;
            if (g.coverUrl != null) await cache?.get(g.coverUrl!);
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

  void stop() {
    _stop = true;
    notifyListeners();
  }
}
