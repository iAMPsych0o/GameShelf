import 'dart:convert';

/// Día local como "aaaa-mm-dd".
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

List<String> _list(Object? raw) {
  if (raw is! String || raw.isEmpty) return const [];
  try {
    return [for (final v in jsonDecode(raw) as List) '$v'];
  } catch (_) {
    return const [];
  }
}

Map<String, Object?> _map(Object? raw) {
  if (raw is! String || raw.isEmpty) return const {};
  try {
    return (jsonDecode(raw) as Map).cast<String, Object?>();
  } catch (_) {
    return const {};
  }
}

String? encodeList(List<String> l) => l.isEmpty ? null : jsonEncode(l);

/// Un juego guardado en el catálogo local (descargado de RAWG). Es solo
/// información: no dice nada de si lo tienes o lo jugaste.
class CatalogGame {
  const CatalogGame({
    required this.rawgId,
    required this.title,
    this.slug,
    this.coverUrl,
    this.released,
    this.genres = const [],
    this.platforms = const [],
    this.developers = const [],
    this.publishers = const [],
    this.metacritic,
    this.rating,
    this.playtime,
    this.esrb,
    this.description,
    this.website,
    this.detailed = false,
  });

  final int rawgId;
  final String title;
  final String? slug;
  final String? coverUrl;

  /// "aaaa-mm-dd" (o null si no tiene fecha).
  final String? released;
  final List<String> genres;
  final List<String> platforms;
  final List<String> developers;
  final List<String> publishers;
  final int? metacritic;

  /// Calificación de los usuarios de RAWG (0 a 5).
  final double? rating;

  /// Horas promedio de juego según RAWG.
  final int? playtime;
  final String? esrb;
  final String? description;
  final String? website;

  /// Si ya se descargó la ficha completa (desarrollador, descripción…).
  final bool detailed;

  int? get year => released == null || released!.length < 4
      ? null
      : int.tryParse(released!.substring(0, 4));

  factory CatalogGame.fromRow(Map<String, Object?> r) => CatalogGame(
    rawgId: r['rawg_id'] as int,
    title: r['title'] as String,
    slug: r['slug'] as String?,
    coverUrl: r['cover_url'] as String?,
    released: r['released'] as String?,
    genres: _list(r['genres']),
    platforms: _list(r['platforms']),
    developers: _list(r['developers']),
    publishers: _list(r['publishers']),
    metacritic: r['metacritic'] as int?,
    rating: (r['rating'] as num?)?.toDouble(),
    playtime: r['playtime'] as int?,
    esrb: r['esrb'] as String?,
    description: r['description'] as String?,
    website: r['website'] as String?,
    detailed: (r['detailed'] as int? ?? 0) == 1,
  );

  /// Combina con lo que ya estaba guardado: una búsqueda o un listado no
  /// trae la ficha completa, así que no debe borrar la que ya había.
  CatalogGame mergedWith(CatalogGame? old) {
    if (old == null || detailed || !old.detailed) return this;
    return CatalogGame(
      rawgId: rawgId,
      title: title,
      slug: slug ?? old.slug,
      coverUrl: coverUrl ?? old.coverUrl,
      released: released ?? old.released,
      genres: genres.isEmpty ? old.genres : genres,
      platforms: platforms.isEmpty ? old.platforms : platforms,
      developers: old.developers,
      publishers: old.publishers,
      metacritic: metacritic ?? old.metacritic,
      rating: rating ?? old.rating,
      playtime: playtime ?? old.playtime,
      esrb: esrb ?? old.esrb,
      description: old.description,
      website: old.website,
      detailed: true,
    );
  }
}

/// En qué va un juego de tu colección.
enum GameStatus {
  backlog('Pendiente'),
  playing('Jugando'),
  done('Terminado'),
  dropped('Abandonado'),
  owned('Sin plan');

  const GameStatus(this.label);

  final String label;

  static GameStatus parse(String? s) =>
      values.where((v) => v.name == s).firstOrNull ?? GameStatus.backlog;
}

/// Cómo tienes el juego.
enum GameFormat {
  digital('Digital'),
  physical('Físico'),
  emulated('Emulado');

  const GameFormat(this.label);

  final String label;

  static GameFormat? parse(String? s) =>
      values.where((v) => v.name == s).firstOrNull;
}

/// Un juego de tu colección. Guarda su propia copia de los datos del
/// catálogo (título, portada…) para verse igual en todos los dispositivos,
/// aunque en alguno no se haya descargado el catálogo.
class Game {
  const Game({
    required this.uid,
    required this.title,
    this.rawgId,
    this.coverUrl,
    this.released,
    this.genres = const [],
    this.developer,
    this.platforms = const [],
    this.status = GameStatus.backlog,
    this.perfect = false,
    this.perfectDay,
    this.started,
    this.finished,
    this.hoursPlayed,
    this.hoursToBeat,
    this.backlogPosition = 0,
    this.topPosition,
    this.note,
    required this.added,
    this.format,
    this.platformTops = const {},
    this.sagaUid,
  });

  final String uid;
  final String title;
  final int? rawgId;
  final String? coverUrl;
  final String? released;
  final List<String> genres;
  final String? developer;

  /// En qué plataformas lo tienes.
  final List<String> platforms;
  final GameStatus status;

  /// Completado al 100%.
  final bool perfect;
  final String? perfectDay;
  final String? started;
  final String? finished;
  final int? hoursPlayed;

  /// Horas aproximadas para terminarlo (sirve para el total de pendientes).
  final int? hoursToBeat;
  final int backlogPosition;

  /// Lugar en tu super top, de todas las plataformas (0 = primero); null si
  /// no está.
  final int? topPosition;

  /// Lugar en el top de cada plataforma (0 = primero); solo las que tienen.
  final Map<String, int> platformTops;

  /// Su saga (null si no tiene).
  final String? sagaUid;
  final String? note;
  final String added;

  /// Digital, físico o emulado (null si no se ha dicho).
  final GameFormat? format;

  /// Sus plataformas para mostrar (null si no tiene).
  String? get platformLabel => platforms.isEmpty ? null : platforms.join(', ');

  int? get year => released == null || released!.length < 4
      ? null
      : int.tryParse(released!.substring(0, 4));

  bool get played =>
      status == GameStatus.done ||
      status == GameStatus.dropped ||
      status == GameStatus.playing ||
      perfect;

  factory Game.fromRow(Map<String, Object?> r) {
    // La primera plataforma va en sus columnas de siempre; las demás, con su
    // lugar en el top de cada una, en `more_platforms`.
    final first = r['platform'] as String?;
    final firstTop = r['platform_top_position'] as int?;
    final more = _map(r['more_platforms']);
    return Game(
      uid: r['uid'] as String,
      title: r['title'] as String,
      rawgId: r['rawg_id'] as int?,
      coverUrl: r['cover_url'] as String?,
      released: r['released'] as String?,
      genres: _list(r['genres']),
      developer: r['developer'] as String?,
      platforms: {?first, ...more.keys}.toList(),
      status: GameStatus.parse(r['status'] as String?),
      perfect: (r['perfect'] as int? ?? 0) == 1,
      perfectDay: r['perfect_day'] as String?,
      started: r['started'] as String?,
      finished: r['finished'] as String?,
      hoursPlayed: r['hours_played'] as int?,
      hoursToBeat: r['hours_to_beat'] as int?,
      backlogPosition: r['backlog_position'] as int? ?? 0,
      topPosition: r['top_position'] as int?,
      note: r['note'] as String?,
      added: r['added'] as String,
      format: GameFormat.parse(r['format'] as String?),
      platformTops: {
        for (final MapEntry(:key, :value) in more.entries)
          if (key != first && value is int) key: value,
        ?first: ?firstTop,
      },
      sagaUid: r['saga'] as String?,
    );
  }

  /// `more_platforms` para guardar: las plataformas después de la primera.
  static String? encodeMore(List<String> platforms, Map<String, int> tops) =>
      platforms.length < 2
      ? null
      : jsonEncode({for (final p in platforms.skip(1)) p: tops[p]});
}

/// Una plataforma de RAWG y cuánto de su catálogo se ha descargado.
class Platform {
  const Platform({
    required this.id,
    required this.name,
    this.gamesCount,
    this.downloaded = 0,
    this.nextPage,
    this.downloadedAt,
  });

  final int id;
  final String name;

  /// Juegos que tiene en RAWG.
  final int? gamesCount;

  /// Juegos guardados en el catálogo local de esta plataforma.
  final int downloaded;

  /// Siguiente página por descargar; null si nunca se empezó, 0 si terminó.
  final int? nextPage;
  final String? downloadedAt;

  bool get complete => nextPage == 0;

  factory Platform.fromRow(Map<String, Object?> r) => Platform(
    id: r['id'] as int,
    name: r['name'] as String,
    gamesCount: r['games_count'] as int?,
    downloaded: r['downloaded'] as int? ?? 0,
    nextPage: r['next_page'] as int?,
    downloadedAt: r['downloaded_at'] as String?,
  );
}

/// Una saga tuya: agrupa juegos aunque sean de plataformas distintas.
class Saga {
  const Saga({required this.uid, required this.name});
  final String uid;
  final String name;
}

/// Orden dentro de una saga: por fecha de salida (sin fecha, al final).
int compareReleased(Game a, Game b) {
  final c = (a.released ?? '9999').compareTo(b.released ?? '9999');
  return c != 0 ? c : a.title.compareTo(b.title);
}
