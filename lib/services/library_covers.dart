import 'package:flutter/foundation.dart';

import '../db/app_database.dart';
import 'cover_cache.dart';

/// Descarga las portadas de Mis juegos (no las del resto del catálogo) para
/// verlas sin internet. No usa la API key de RAWG.
class LibraryCovers extends ChangeNotifier {
  LibraryCovers._();
  static final instance = LibraryCovers._();

  /// Portadas que se bajan a la vez.
  static const _parallel = 8;

  bool _running = false;
  bool _stop = false;
  int _done = 0;
  int _total = 0;
  int _failed = 0;

  bool get running => _running;

  /// Se pidió detener y faltan las portadas en curso.
  bool get stopping => _running && _stop;
  int get done => _done;
  int get total => _total;

  /// Las que no se pudieron bajar en la última descarga.
  int get failed => _failed;

  /// Portadas distintas de tus juegos: cuántas son y cuáles faltan. El mismo
  /// juego en dos plataformas comparte portada.
  static ({int total, List<String> missing}) status(AppDatabase db) {
    final urls = {for (final g in db.games()) ?g.coverUrl};
    final cache = CoverCache.instance;
    return (
      total: urls.length,
      missing: [
        for (final url in urls)
          if (cache?.cached(url) == null) url,
      ],
    );
  }

  /// Baja las que faltan. Si se detiene, la próxima vez sigue con el resto.
  Future<void> start(AppDatabase db) async {
    final cache = CoverCache.instance;
    if (_running || cache == null) return;
    final missing = status(db).missing;
    _running = true;
    _stop = false;
    _done = 0;
    _failed = 0;
    _total = missing.length;
    notifyListeners();
    try {
      for (var i = 0; i < missing.length && !_stop; i += _parallel) {
        await Future.wait([
          for (final url in missing.skip(i).take(_parallel))
            cache.get(url).then((file) {
              _done++;
              if (file == null) _failed++;
              notifyListeners();
            }),
        ]);
      }
    } finally {
      _running = false;
      notifyListeners();
    }
  }

  void stop() {
    _stop = true;
    notifyListeners();
  }
}
