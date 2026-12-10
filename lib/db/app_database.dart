import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../models.dart';
import '../sync/sync_merge.dart';

/// Identificador aleatorio para los renglones que se sincronizan.
String newUid() {
  final rnd = Random.secure();
  return List.generate(
    16,
    (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

/// Fecha UTC con milisegundos, comparable como texto.
String _iso(DateTime d) => d.toUtc().toIso8601String();

/// Texto para buscar: minúsculas, sin acentos ni signos.
String normalizeTitle(String s) {
  const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const to = 'aaaaaeeeeiiiiooooouuuunc';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

/// Para saber si dos nombres son el mismo: sin mayúsculas, acentos ni signos.
/// Si solo tiene otros caracteres (japonés, por ejemplo), tal cual.
String nameKey(String s) {
  final n = normalizeTitle(s);
  return n.isEmpty ? s.trim().toLowerCase() : n;
}

/// Tabla que se sincroniza: además de sus [columns] tiene `uid`,
/// `updated_at` y `deleted` (ver sync_merge.dart).
class SyncTable {
  const SyncTable(this.name, this.columns, {this.blobs = const {}});

  final String name;
  final List<String> columns;

  /// Columnas binarias: viajan en base64.
  final Set<String> blobs;

  List<String> get all => ['uid', ...columns, 'updated_at', 'deleted'];
}

/// Orden del catálogo.
enum CatalogSort {
  popular('Más populares'),
  title('Título'),
  newest('Más recientes'),
  oldest('Más antiguos'),
  metacritic('Metacritic');

  const CatalogSort(this.label);
  final String label;
}

/// Acceso a la base de datos SQLite local.
///
/// - `games` y `sagas`: tu colección. Se sincronizan entre dispositivos.
/// - `catalog` y `platforms`: información descargada de RAWG. Es local de
///   cada dispositivo (se puede volver a descargar) y no se sincroniza.
class AppDatabase {
  AppDatabase._(this._db, this.directory);

  final Database _db;

  /// Carpeta del archivo de la base (null si está en memoria).
  final String? directory;

  static const _schemaVersion = 3;

  /// Orden en que se aplican al sincronizar.
  static const syncTables = [
    SyncTable('sagas', ['name']),
    SyncTable('games', [
      'rawg_id',
      'title',
      'cover_url',
      'released',
      'genres',
      'developer',
      'platform',
      'status',
      'perfect',
      'perfect_day',
      'started',
      'finished',
      'hours_played',
      'hours_to_beat',
      'backlog_position',
      'top_position',
      'note',
      'added',
      'format',
      'platform_top_position',
      'more_platforms',
      'saga',
    ]),
  ];

  factory AppDatabase.openAt(String path) {
    final db = sqlite3.open(path);
    // Igual que ComicShelf y Loop: cada transacción queda en el archivo
    // principal, así un cierre brusco no pierde datos ya guardados.
    db.execute('PRAGMA journal_mode = DELETE;');
    db.execute('PRAGMA synchronous = FULL;');
    return AppDatabase._init(db, p.dirname(path));
  }

  /// Base de datos en memoria, para pruebas.
  factory AppDatabase.inMemory() =>
      AppDatabase._init(sqlite3.openInMemory(), null);

  factory AppDatabase._init(Database db, String? directory) {
    final appDb = AppDatabase._(db, directory);
    appDb._migrate();
    return appDb;
  }

  void _migrate() {
    final version = _db.select('PRAGMA user_version').first.columnAt(0) as int;
    if (version > 0 && version < _schemaVersion) _backupBefore(version);
    if (version < 1) {
      _db.execute('''
        CREATE TABLE IF NOT EXISTS settings (
          key TEXT PRIMARY KEY,
          value TEXT
        );
        CREATE TABLE IF NOT EXISTS games (
          uid TEXT PRIMARY KEY,
          rawg_id INTEGER,
          title TEXT NOT NULL,
          cover_url TEXT,
          released TEXT,
          genres TEXT,
          developer TEXT,
          platform TEXT,
          status TEXT NOT NULL DEFAULT 'backlog',
          perfect INTEGER NOT NULL DEFAULT 0,
          perfect_day TEXT,
          started TEXT,
          finished TEXT,
          hours_played INTEGER,
          hours_to_beat INTEGER,
          backlog_position INTEGER NOT NULL DEFAULT 0,
          top_position INTEGER,
          note TEXT,
          added TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS catalog (
          rawg_id INTEGER PRIMARY KEY,
          title TEXT NOT NULL,
          title_norm TEXT NOT NULL,
          slug TEXT,
          cover_url TEXT,
          released TEXT,
          genres TEXT,
          platforms TEXT,
          developers TEXT,
          publishers TEXT,
          metacritic INTEGER,
          rating REAL,
          playtime INTEGER,
          esrb TEXT,
          description TEXT,
          website TEXT,
          detailed INTEGER NOT NULL DEFAULT 0,
          popularity INTEGER,
          saved_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS catalog_title ON catalog (title_norm);
        CREATE INDEX IF NOT EXISTS catalog_released ON catalog (released);
        CREATE TABLE IF NOT EXISTS platforms (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          games_count INTEGER,
          position INTEGER NOT NULL DEFAULT 0,
          downloaded INTEGER NOT NULL DEFAULT 0,
          next_page INTEGER,
          downloaded_at TEXT
        );
      ''');
    }
    if (version < 2) {
      // Digital, físico o emulado.
      _addColumn('games', 'format', 'TEXT');
      // Lugar en el top de su plataforma (además del super top).
      _addColumn('games', 'platform_top_position', 'INTEGER');
    }
    if (version < 3) {
      // Las demás plataformas del juego, con su lugar en el top de cada una.
      _addColumn('games', 'more_platforms', 'TEXT');
      _addColumn('games', 'saga', 'TEXT');
      _db.execute('''
        CREATE TABLE IF NOT EXISTS sagas (
          uid TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');
    }
    if (version < _schemaVersion) {
      _db.execute('PRAGMA user_version = $_schemaVersion');
    }
  }

  /// Copia de la base tal como estaba antes de actualizarla, por si acaso.
  void _backupBefore(int version) {
    final dir = directory;
    if (dir == null) return;
    final path = p.join(
      dir,
      'respaldos_automaticos',
      'antes_de_actualizar_v$version.db',
    );
    if (io.File(path).existsSync()) return;
    io.Directory(p.dirname(path)).createSync(recursive: true);
    _db.execute('VACUUM INTO ?', [path]);
  }

  /// Solo si falta: las primeras versiones de la app bajaban el número de
  /// versión al abrir una base más nueva, y entonces la columna ya existe.
  void _addColumn(String table, String name, String type) {
    final exists = _db
        .select('PRAGMA table_info($table)')
        .any((r) => r['name'] == name);
    if (!exists) _db.execute('ALTER TABLE $table ADD COLUMN $name $type');
  }

  void close() => _db.close();

  // ---------------------------------------------------------------- cambios

  final _changes = StreamController<void>.broadcast();

  /// Avisa a las pantallas que algo cambió (edición o sincronización).
  Stream<void> get changes => _changes.stream;

  void _changed() => _changes.add(null);

  /// Nueva fecha de modificación: nunca anterior a la que ya tenía el renglón,
  /// por si el reloj de otro dispositivo iba adelantado.
  String _stamp(String table, String uid) {
    final now = DateTime.now().toUtc();
    final prev = _db.select('SELECT updated_at FROM $table WHERE uid = ?', [
      uid,
    ]);
    if (prev.isEmpty) return _iso(now);
    final old = DateTime.parse(prev.first.columnAt(0) as String);
    return _iso(
      now.isAfter(old) ? now : old.add(const Duration(milliseconds: 1)),
    );
  }

  // --------------------------------------------------------------- settings

  String? getSetting(String key) {
    final r = _db.select('SELECT value FROM settings WHERE key = ?', [key]);
    return r.isEmpty ? null : r.first.columnAt(0) as String?;
  }

  void setSetting(String key, String? value) {
    if (value == null) {
      _db.execute('DELETE FROM settings WHERE key = ?', [key]);
    } else {
      _db.execute(
        'INSERT INTO settings (key, value) VALUES (?, ?) '
        'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
        [key, value],
      );
    }
    _changed();
  }

  String get deviceName =>
      getSetting('device_name') ??
      (io.Platform.isAndroid ? 'Teléfono' : io.Platform.localHostname);

  set deviceName(String name) => setSetting('device_name', name.trim());

  /// API key de RAWG (cada dispositivo guarda la suya).
  String? get rawgKey {
    final k = getSetting('rawg_key')?.trim();
    return k == null || k.isEmpty ? null : k;
  }

  set rawgKey(String? key) => setSetting(
    'rawg_key',
    key == null || key.trim().isEmpty ? null : key.trim(),
  );

  // ---------------------------------------------------------------- catálogo

  /// Guarda o actualiza juegos en el catálogo local. [popularityFrom] da el
  /// orden de RAWG al descargar una plataforma (menor = más popular).
  void saveCatalog(List<CatalogGame> games, {int? popularityFrom}) {
    if (games.isEmpty) return;
    final now = _iso(DateTime.now());
    _transaction(() {
      final stmt = _db.prepare('''
        INSERT INTO catalog (rawg_id, title, title_norm, slug, cover_url,
          released, genres, platforms, developers, publishers, metacritic,
          rating, playtime, esrb, description, website, detailed, popularity,
          saved_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(rawg_id) DO UPDATE SET title = excluded.title,
          title_norm = excluded.title_norm, slug = excluded.slug,
          cover_url = excluded.cover_url, released = excluded.released,
          genres = excluded.genres, platforms = excluded.platforms,
          developers = excluded.developers, publishers = excluded.publishers,
          metacritic = excluded.metacritic, rating = excluded.rating,
          playtime = excluded.playtime, esrb = excluded.esrb,
          description = excluded.description, website = excluded.website,
          detailed = excluded.detailed,
          popularity = COALESCE(MIN(excluded.popularity, catalog.popularity),
            excluded.popularity, catalog.popularity),
          saved_at = excluded.saved_at
      ''');
      try {
        for (var i = 0; i < games.length; i++) {
          final g = games[i].mergedWith(catalogGame(games[i].rawgId));
          stmt.execute([
            g.rawgId,
            g.title,
            normalizeTitle(g.title),
            g.slug,
            g.coverUrl,
            g.released,
            encodeList(g.genres),
            encodeList(g.platforms),
            encodeList(g.developers),
            encodeList(g.publishers),
            g.metacritic,
            g.rating,
            g.playtime,
            g.esrb,
            g.description,
            g.website,
            g.detailed ? 1 : 0,
            popularityFrom == null ? null : popularityFrom + i,
            now,
          ]);
        }
      } finally {
        stmt.close();
      }
    });
    _changed();
  }

  CatalogGame? catalogGame(int rawgId) {
    final r = _db.select('SELECT * FROM catalog WHERE rawg_id = ?', [rawgId]);
    return r.isEmpty ? null : CatalogGame.fromRow(r.first);
  }

  int catalogCount() =>
      _db.select('SELECT count(*) FROM catalog').first.columnAt(0) as int;

  /// Busca en el catálogo local.
  List<CatalogGame> catalog({
    String query = '',
    String? platform,
    String? genre,
    int? year,
    bool? owned,
    CatalogSort sort = CatalogSort.popular,
    int limit = 60,
    int offset = 0,
  }) {
    final where = <String>[];
    final args = <Object?>[];
    for (final word in normalizeTitle(query).split(' ')) {
      if (word.isEmpty) continue;
      where.add("(' ' || title_norm || ' ') LIKE ?");
      args.add('% $word%');
    }
    if (platform != null) {
      where.add('platforms LIKE ?');
      args.add('%${jsonEncode(platform)}%');
    }
    if (genre != null) {
      where.add('genres LIKE ?');
      args.add('%${jsonEncode(genre)}%');
    }
    if (year != null) {
      where.add('released LIKE ?');
      args.add('$year-%');
    }
    if (owned != null) {
      where.add(
        'rawg_id ${owned ? '' : 'NOT '}IN (SELECT rawg_id FROM games '
        'WHERE deleted = 0 AND rawg_id IS NOT NULL)',
      );
    }
    final order = switch (sort) {
      CatalogSort.popular =>
        'popularity IS NULL, popularity, rating DESC, title_norm',
      CatalogSort.title => 'title_norm',
      CatalogSort.newest => 'released IS NULL, released DESC, title_norm',
      CatalogSort.oldest => 'released IS NULL, released, title_norm',
      CatalogSort.metacritic =>
        'metacritic IS NULL, metacritic DESC, title_norm',
    };
    return [
      for (final r in _db.select(
        'SELECT * FROM catalog '
        '${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} '
        'ORDER BY $order LIMIT ? OFFSET ?',
        [...args, limit, offset],
      ))
        CatalogGame.fromRow(r),
    ];
  }

  /// Géneros presentes en el catálogo local, del más común al menos.
  List<String> catalogGenres() {
    final counts = <String, int>{};
    for (final r in _db.select(
      'SELECT genres FROM catalog WHERE genres IS NOT NULL',
    )) {
      for (final g in jsonDecode(r['genres'] as String) as List) {
        counts['$g'] = (counts['$g'] ?? 0) + 1;
      }
    }
    return counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  }

  /// Borra todo el catálogo descargado (tu colección no se toca).
  void clearCatalog() {
    _transaction(() {
      _db.execute('DELETE FROM catalog');
      _db.execute(
        'UPDATE platforms SET downloaded = 0, next_page = NULL, '
        'downloaded_at = NULL',
      );
    });
    _db.execute('VACUUM');
    _changed();
  }

  // ------------------------------------------------------------ plataformas

  /// Guarda la lista de plataformas de RAWG (conserva el avance de descarga).
  void savePlatforms(List<({int id, String name, int? gamesCount})> list) {
    _transaction(() {
      for (var i = 0; i < list.length; i++) {
        final pl = list[i];
        _db.execute(
          'INSERT INTO platforms (id, name, games_count, position) '
          'VALUES (?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET '
          'name = excluded.name, games_count = excluded.games_count, '
          'position = excluded.position',
          [pl.id, pl.name, pl.gamesCount, i],
        );
      }
    });
    _changed();
  }

  List<Platform> platforms() => [
    for (final r in _db.select('SELECT * FROM platforms ORDER BY position'))
      Platform.fromRow(r),
  ];

  /// Avance de la descarga de una plataforma. [nextPage] 0 = terminó.
  void platformProgress(int id, {required int nextPage, int added = 0}) {
    _db.execute(
      'UPDATE platforms SET next_page = ?, downloaded = downloaded + ?, '
      'downloaded_at = ? WHERE id = ?',
      [nextPage, added, _iso(DateTime.now()), id],
    );
    _changed();
  }

  /// Vuelve a empezar la descarga de una plataforma desde la primera página.
  void resetPlatform(int id) {
    _db.execute(
      'UPDATE platforms SET next_page = NULL, downloaded = 0 WHERE id = ?',
      [id],
    );
    _changed();
  }

  /// Nombres de plataforma para los filtros: las descargadas primero, luego
  /// las de tu colección.
  List<String> platformNames() {
    final names = <String>[
      for (final r in _db.select(
        'SELECT name FROM platforms WHERE downloaded > 0 ORDER BY position',
      ))
        r['name'] as String,
    ];
    final mine = {for (final g in games()) ...g.platforms}.toList()..sort();
    for (final n in mine) {
      if (!names.contains(n)) names.add(n);
    }
    return names;
  }

  // ------------------------------------------------------------ mis juegos

  List<Game> games() => [
    for (final r in _db.select(
      'SELECT * FROM games WHERE deleted = 0 ORDER BY title COLLATE NOCASE',
    ))
      Game.fromRow(r),
  ];

  Game? game(String uid) {
    final r = _db.select('SELECT * FROM games WHERE uid = ? AND deleted = 0', [
      uid,
    ]);
    return r.isEmpty ? null : Game.fromRow(r.first);
  }

  /// Tus juegos que vienen de este juego del catálogo.
  List<Game> gamesForRawg(int rawgId) => [
    for (final r in _db.select(
      'SELECT * FROM games WHERE rawg_id = ? AND deleted = 0',
      [rawgId],
    ))
      Game.fromRow(r),
  ];

  /// Ids de RAWG que ya están en tu colección (para marcarlos en el catálogo).
  Set<int> ownedRawgIds() => {
    for (final r in _db.select(
      'SELECT DISTINCT rawg_id FROM games '
      'WHERE deleted = 0 AND rawg_id IS NOT NULL',
    ))
      r['rawg_id'] as int,
  };

  int _next(String column) =>
      _db
              .select(
                'SELECT COALESCE(MAX($column), -1) + 1 FROM games '
                'WHERE deleted = 0',
              )
              .first
              .columnAt(0)
          as int;

  /// Alta o edición. Con `uid` vacío crea uno nuevo (al final de los
  /// pendientes). Devuelve el uid.
  String saveGame(Game g) {
    final old = g.uid.isEmpty ? null : game(g.uid);
    final isNew = old == null;
    final id = g.uid.isEmpty ? newUid() : g.uid;
    String? blank(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
    final platforms = {for (final p in g.platforms) ?blank(p)}.toList();
    // En los tops solo van juegos terminados; si deja una plataforma, sale
    // del top de esa.
    final done = g.status == GameStatus.done;
    final topPos = done ? g.topPosition : null;
    final tops = {
      if (done && old != null)
        for (final p in platforms)
          if (old.platforms.contains(p)) p: ?g.platformTops[p],
    };
    _db.execute(
      '''
      INSERT INTO games (uid, rawg_id, title, cover_url, released, genres,
        developer, platform, status, perfect, perfect_day, started, finished,
        hours_played, hours_to_beat, backlog_position, top_position, note,
        added, format, platform_top_position, more_platforms, saga,
        updated_at, deleted)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
        ?, ?, ?, 0)
      ON CONFLICT(uid) DO UPDATE SET rawg_id = excluded.rawg_id,
        title = excluded.title, cover_url = excluded.cover_url,
        released = excluded.released, genres = excluded.genres,
        developer = excluded.developer, platform = excluded.platform,
        status = excluded.status, perfect = excluded.perfect,
        perfect_day = excluded.perfect_day, started = excluded.started,
        finished = excluded.finished, hours_played = excluded.hours_played,
        hours_to_beat = excluded.hours_to_beat,
        backlog_position = excluded.backlog_position,
        top_position = excluded.top_position, note = excluded.note,
        format = excluded.format,
        platform_top_position = excluded.platform_top_position,
        more_platforms = excluded.more_platforms, saga = excluded.saga,
        updated_at = excluded.updated_at, deleted = 0
      ''',
      [
        id,
        g.rawgId,
        g.title.trim(),
        g.coverUrl,
        g.released,
        encodeList(g.genres),
        blank(g.developer),
        platforms.firstOrNull,
        g.status.name,
        g.perfect ? 1 : 0,
        g.perfect ? g.perfectDay : null,
        g.started,
        g.finished,
        g.hoursPlayed,
        g.hoursToBeat,
        isNew ? _next('backlog_position') : g.backlogPosition,
        topPos,
        blank(g.note),
        isNew ? dayKey(DateTime.now()) : g.added,
        g.format?.name,
        tops[platforms.firstOrNull],
        Game.encodeMore(platforms, tops),
        g.sagaUid,
        _stamp('games', id),
      ],
    );
    // Si salió de un top, recorre los demás lugares.
    if (old?.topPosition != null && topPos == null) _renumberTop(null);
    for (final p in old?.platformTops.keys ?? const <String>[]) {
      if (!tops.containsKey(p)) _renumberTop(p);
    }
    _changed();
    return id;
  }

  /// Agrega varios juegos del catálogo a tu colección de una vez, todos con
  /// el mismo estado y formato. Se salta los que ya tienes. La plataforma de
  /// cada uno sale de [bulkPlatforms]. A los terminados no les pone fecha: al
  /// agregar en grupo no se sabe cuándo fue. Devuelve los uids creados.
  List<String> addFromCatalog(
    Iterable<CatalogGame> games, {
    List<String> platforms = const [],
    GameStatus status = GameStatus.backlog,
    GameFormat? format,
  }) {
    final owned = ownedRawgIds();
    final added = <String>[];
    _transaction(() {
      for (final g in games) {
        if (!owned.add(g.rawgId)) continue;
        added.add(
          saveGame(
            Game(
              uid: '',
              title: g.title,
              rawgId: g.rawgId,
              coverUrl: g.coverUrl,
              released: g.released,
              genres: g.genres,
              developer: g.developers.firstOrNull,
              platforms: bulkPlatforms(g, platforms),
              status: status,
              format: format,
              hoursToBeat: g.playtime,
              added: dayKey(DateTime.now()),
            ),
          ),
        );
      }
    });
    return added;
  }

  /// Plataformas con las que entra [g] al agregar en grupo: las elegidas en
  /// las que salió; si en ninguna, la única que tenga; si no, ninguna.
  static List<String> bulkPlatforms(CatalogGame g, List<String> chosen) {
    final both = [
      for (final p in chosen)
        if (g.platforms.contains(p)) p,
    ];
    return both.isEmpty && g.platforms.length == 1 ? g.platforms : both;
  }

  /// Quita varios juegos de tu colección de una vez.
  void deleteGames(List<String> uids) =>
      _transaction(() => uids.forEach(deleteGame));

  /// Cambia varios juegos a la vez; lo que venga null (o [platforms] vacía)
  /// se queda como está en cada uno. Las [platforms] se agregan a las que
  /// tenga, o las reemplazan con [replacePlatforms]. [sagaUid] vacío lo saca
  /// de su saga. Marcar el 100% también los termina. No inventa fechas de
  /// inicio, fin ni 100%: en grupo no se sabe cuándo fue.
  void updateGames(
    List<String> uids, {
    GameStatus? status,
    bool? perfect,
    List<String> platforms = const [],
    bool replacePlatforms = false,
    GameFormat? format,
    String? sagaUid,
  }) {
    _transaction(() {
      for (final uid in uids) {
        // Se lee aquí porque los cambios anteriores recorren los tops.
        final g = game(uid);
        if (g == null) continue;
        final next = perfect == true ? GameStatus.done : status ?? g.status;
        final done = next == GameStatus.done;
        saveGame(
          _copy(
            g,
            status: next,
            perfect: done && (perfect ?? g.perfect),
            finished: done ? g.finished : null,
            keepFinished: true,
            platforms: platforms.isEmpty
                ? null
                : [if (!replacePlatforms) ...g.platforms, ...platforms],
            format: format,
            sagaUid: sagaUid,
          ),
        );
      }
    });
  }

  /// Cambia el estado y anota las fechas de inicio o fin si faltan.
  void setStatus(Game g, GameStatus status) {
    final today = dayKey(DateTime.now());
    saveGame(
      _copy(
        g,
        status: status,
        // El 100% solo tiene sentido en un juego terminado.
        perfect: status == GameStatus.done && g.perfect,
        started: g.started ?? (status == GameStatus.playing ? today : null),
        finished: status == GameStatus.done ? (g.finished ?? today) : null,
        keepFinished: true,
      ),
    );
  }

  /// Marca o desmarca el 100%. Al marcarlo también queda como terminado.
  void setPerfect(Game g, bool perfect, {String? day}) {
    final today = dayKey(DateTime.now());
    saveGame(
      _copy(
        g,
        perfect: perfect,
        perfectDay: perfect ? (day ?? g.perfectDay ?? today) : null,
        status: perfect ? GameStatus.done : g.status,
        finished: perfect ? (g.finished ?? day ?? today) : g.finished,
        keepFinished: true,
      ),
    );
  }

  Game _copy(
    Game g, {
    GameStatus? status,
    bool? perfect,
    String? perfectDay,
    String? started,
    String? finished,
    bool keepFinished = false,
    List<String>? platforms,
    GameFormat? format,
    String? sagaUid,
  }) => Game(
    uid: g.uid,
    title: g.title,
    rawgId: g.rawgId,
    coverUrl: g.coverUrl,
    released: g.released,
    genres: g.genres,
    developer: g.developer,
    platforms: platforms ?? g.platforms,
    status: status ?? g.status,
    perfect: perfect ?? g.perfect,
    perfectDay: perfect == false ? null : (perfectDay ?? g.perfectDay),
    started: started ?? g.started,
    finished: keepFinished ? finished : (finished ?? g.finished),
    hoursPlayed: g.hoursPlayed,
    hoursToBeat: g.hoursToBeat,
    backlogPosition: g.backlogPosition,
    topPosition: g.topPosition,
    platformTops: g.platformTops,
    note: g.note,
    added: g.added,
    format: format ?? g.format,
    sagaUid: sagaUid == null
        ? g.sagaUid
        : sagaUid.isEmpty
        ? null
        : sagaUid,
  );

  void _setPositions(String column, List<String> uids) {
    _transaction(() {
      for (var i = 0; i < uids.length; i++) {
        _db.execute(
          'UPDATE games SET $column = ?, updated_at = ? WHERE uid = ?',
          [i, _stamp('games', uids[i]), uids[i]],
        );
      }
    });
    _changed();
  }

  /// Reordena los pendientes con los uids en el orden nuevo.
  void reorderBacklog(List<String> uids) =>
      _setPositions('backlog_position', uids);

  // -------------------------------------------------------------------- top

  // Hay dos clases de top, cada uno acomodado a mano:
  // - el super top (`platform` null): juegos de todas las plataformas, en
  //   `top_position`;
  // - el top de cada plataforma, en `platform_top_position` (la primera del
  //   juego) o `more_platforms` (las demás).
  // En los dos solo entran juegos terminados.

  /// El super top ([platform] null) o el top de [platform], del primer lugar
  /// al último.
  List<Game> top({String? platform}) {
    int? place(Game g) =>
        platform == null ? g.topPosition : g.platformTops[platform];
    return games().where((g) => place(g) != null).toList()..sort((a, b) {
      final c = place(a)!.compareTo(place(b)!);
      return c != 0 ? c : a.title.compareTo(b.title);
    });
  }

  /// Plataformas con juegos terminados (las que pueden tener su top): primero
  /// las que ya lo tienen, luego las de más juegos.
  List<String> topPlatforms() {
    final counts = <String, int>{};
    final started = <String>{};
    for (final g in games().where((g) => g.status == GameStatus.done)) {
      for (final p in g.platforms) {
        counts[p] = (counts[p] ?? 0) + 1;
      }
      started.addAll(g.platformTops.keys);
    }
    return counts.keys.toList()..sort((a, b) {
      if (started.contains(a) != started.contains(b)) {
        return started.contains(a) ? -1 : 1;
      }
      final c = counts[b]!.compareTo(counts[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
  }

  void _renumberTop(String? platform) => reorderTop([
    for (final g in top(platform: platform)) g.uid,
  ], platform: platform);

  void _saveTops(Game g, Map<String, int> tops) => _db.execute(
    'UPDATE games SET platform_top_position = ?, more_platforms = ?, '
    'updated_at = ? WHERE uid = ?',
    [
      tops[g.platforms.firstOrNull],
      Game.encodeMore(g.platforms, tops),
      _stamp('games', g.uid),
      g.uid,
    ],
  );

  /// Agrega [uid] al super top ([platform] null) o al top de [platform], en el
  /// lugar [place] (0 = primero; null = al final). Solo entran juegos
  /// terminados (y que tengas en esa plataforma): devuelve false si no se pudo.
  bool addToTop(String uid, {int? place, String? platform}) {
    final g = game(uid);
    if (g == null || g.status != GameStatus.done) return false;
    if (platform != null && !g.platforms.contains(platform)) return false;
    final ids = [
      for (final t in top(platform: platform))
        if (t.uid != uid) t.uid,
    ];
    ids.insert((place ?? ids.length).clamp(0, ids.length), uid);
    reorderTop(ids, platform: platform);
    return true;
  }

  void removeFromTop(String uid, {String? platform}) {
    final g = game(uid);
    if (g == null) return;
    if (platform == null) {
      _db.execute(
        'UPDATE games SET top_position = NULL, updated_at = ? WHERE uid = ?',
        [_stamp('games', uid), uid],
      );
    } else {
      _saveTops(g, {...g.platformTops}..remove(platform));
    }
    _renumberTop(platform);
  }

  /// Reordena el super top ([platform] null) o el de [platform] con los uids
  /// en el orden nuevo.
  void reorderTop(List<String> uids, {String? platform}) {
    if (platform == null) return _setPositions('top_position', uids);
    _transaction(() {
      for (var i = 0; i < uids.length; i++) {
        final g = game(uids[i]);
        if (g == null || g.platformTops[platform] == i) continue;
        _saveTops(g, {...g.platformTops, platform: i});
      }
    });
    _changed();
  }

  // ------------------------------------------------------------------ sagas

  /// Tus sagas por nombre (también las que aún no tienen juegos).
  List<Saga> sagas() => [
    for (final r in _db.select('SELECT uid, name FROM sagas WHERE deleted = 0'))
      Saga(uid: r['uid'] as String, name: r['name'] as String),
  ]..sort((a, b) => nameKey(a.name).compareTo(nameKey(b.name)));

  Saga? saga(String? uid) =>
      uid == null ? null : sagas().where((s) => s.uid == uid).firstOrNull;

  /// El uid de la saga [name]; si no existe, la crea.
  String ensureSaga(String name) {
    final key = nameKey(name);
    final found = sagas().where((s) => nameKey(s.name) == key).firstOrNull;
    if (found != null) return found.uid;
    final uid = newUid();
    _db.execute(
      'INSERT INTO sagas (uid, name, updated_at, deleted) VALUES (?, ?, ?, 0)',
      [uid, name.trim(), _stamp('sagas', uid)],
    );
    _changed();
    return uid;
  }

  /// Cambia el nombre. Si ya hay otra saga con ese nombre, junta las dos.
  /// Devuelve el uid con el que se queda.
  String renameSaga(String uid, String name) {
    final other = sagas()
        .where((s) => s.uid != uid && nameKey(s.name) == nameKey(name))
        .firstOrNull;
    if (other != null) {
      _transaction(() {
        updateGames([
          for (final g in games())
            if (g.sagaUid == uid) g.uid,
        ], sagaUid: other.uid);
        deleteSaga(uid);
      });
      return other.uid;
    }
    _db.execute('UPDATE sagas SET name = ?, updated_at = ? WHERE uid = ?', [
      name.trim(),
      _stamp('sagas', uid),
      uid,
    ]);
    _changed();
    return uid;
  }

  /// Borra la saga; sus juegos se quedan en la colección, sin saga.
  void deleteSaga(String uid) {
    _transaction(() {
      updateGames([
        for (final g in games())
          if (g.sagaUid == uid) g.uid,
      ], sagaUid: '');
      _db.execute(
        'UPDATE sagas SET deleted = 1, updated_at = ? WHERE uid = ?',
        [_stamp('sagas', uid), uid],
      );
    });
    _changed();
  }

  // ----------------------------------------------------------------- borrar

  void deleteGame(String uid) {
    final g = game(uid);
    if (g == null) return;
    _saveTops(g, const {});
    _db.execute(
      'UPDATE games SET deleted = 1, top_position = NULL, updated_at = ? '
      'WHERE uid = ?',
      [_stamp('games', uid), uid],
    );
    if (g.topPosition != null) _renumberTop(null);
    g.platformTops.keys.forEach(_renumberTop);
    _changed();
  }

  // ------------------------------------------------------------------- sync

  /// Todos los renglones sincronizables, en formato JSON.
  Rows exportRows() => {
    for (final t in syncTables)
      t.name: [
        for (final r in _db.select('SELECT ${t.all.join(', ')} FROM ${t.name}'))
          {
            for (final c in t.all)
              c: t.blobs.contains(c) && r[c] != null
                  ? base64Encode(r[c] as Uint8List)
                  : r[c],
          },
      ],
  };

  /// Guarda los renglones que ganaron al combinar.
  void applyRows(Rows rows) {
    _transaction(() => _insertRows(rows));
    _changed();
  }

  void _insertRows(Rows rows) {
    for (final t in syncTables) {
      final cols = t.all;
      final stmt = _db.prepare(
        'INSERT INTO ${t.name} (${cols.join(', ')}) '
        'VALUES (${List.filled(cols.length, '?').join(', ')}) '
        'ON CONFLICT(uid) DO UPDATE SET '
        '${cols.skip(1).map((c) => '$c = excluded.$c').join(', ')}',
      );
      try {
        for (final r in rows[t.name] ?? const <Map<String, Object?>>[]) {
          stmt.execute([
            for (final c in cols)
              t.blobs.contains(c) && r[c] is String
                  ? base64Decode(r[c] as String)
                  : r[c],
          ]);
        }
      } finally {
        stmt.close();
      }
    }
  }

  /// Deja estas tablas exactamente como las mandó el otro dispositivo.
  void replaceRows(Rows rows) {
    _transaction(() {
      for (final t in syncTables) {
        if (rows.containsKey(t.name)) _db.execute('DELETE FROM ${t.name}');
      }
      _insertRows(rows);
    });
    _changed();
  }

  /// Copia completa y consistente de la base en [path] (aunque esté en uso).
  void backupTo(String path) {
    final f = io.File(path);
    if (f.existsSync()) f.deleteSync();
    _db.execute('VACUUM INTO ?', [path]);
  }

  /// Si esta base está sana y tiene lo mismo que [other]: sirve para
  /// comprobar una copia antes de borrar el original.
  bool matches(AppDatabase other) {
    if (_db.select('PRAGMA integrity_check').first.columnAt(0) != 'ok') {
      return false;
    }
    return ['settings', 'sagas', 'games', 'catalog', 'platforms'].every((
      table,
    ) {
      int count(Database db) =>
          db.select('SELECT count(*) FROM $table').first.columnAt(0) as int;
      return count(_db) == count(other._db);
    });
  }

  /// Reemplaza todo el contenido por el de la copia en [path], sin cerrar la
  /// base. Si la copia es de una versión anterior, se actualiza.
  Future<void> restoreFrom(String path) async {
    final src = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      final ok = src.select(
        "SELECT count(*) FROM sqlite_master WHERE name = 'games'",
      );
      if ((ok.first.columnAt(0) as int) == 0) {
        throw const FormatException('No es un respaldo de GameShelf');
      }
      await src.backup(_db, nPage: -1).drain<void>();
    } finally {
      src.close();
    }
    _migrate();
    _changed();
  }

  /// Copia completa de la base antes de sincronizar; se guardan las últimas 3.
  String? autoBackup() {
    final dir = directory;
    if (dir == null) return null;
    final folder = io.Directory(p.join(dir, 'respaldos_automaticos'))
      ..createSync(recursive: true);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .substring(0, 19);
    final path = p.join(folder.path, 'antes_de_sincronizar_$stamp.db');
    _db.execute('VACUUM INTO ?', [path]);
    final old =
        folder
            .listSync()
            .whereType<io.File>()
            .where(
              (f) => p.basename(f.path).startsWith('antes_de_sincronizar_'),
            )
            .toList()
          ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
    for (final f in old.skip(3)) {
      try {
        f.deleteSync();
      } catch (_) {}
    }
    return path;
  }

  void _transaction(void Function() body) {
    if (!_db.autocommit) {
      body();
      return;
    }
    _db.execute('BEGIN');
    try {
      body();
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }
}
