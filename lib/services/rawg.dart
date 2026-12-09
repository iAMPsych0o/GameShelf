import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';

class RawgException implements Exception {
  RawgException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Una página de resultados de RAWG.
class RawgPage {
  const RawgPage(this.games, {required this.count, required this.hasNext});

  final List<CatalogGame> games;

  /// Total de resultados (todas las páginas).
  final int count;
  final bool hasNext;
}

/// Cliente de la API de RAWG (https://rawg.io/apidocs). Solo se usa para
/// buscar y descargar: todo lo que llega se guarda en el catálogo local.
class RawgClient {
  RawgClient(this.apiKey, {http.Client? client})
    : _client = client ?? http.Client();

  final String apiKey;
  final http.Client _client;

  static const _base = 'api.rawg.io';
  static const pageSize = 40;

  Future<Map<String, Object?>> _get(
    String path, [
    Map<String, String> query = const {},
  ]) async {
    final uri = Uri.https(_base, '/api$path', {'key': apiKey, ...query});
    final http.Response res;
    try {
      res = await _client
          .get(uri, headers: {'User-Agent': 'GameShelf'})
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw RawgException('RAWG tardó demasiado en responder.');
    } catch (_) {
      throw RawgException('Sin conexión con RAWG. Revisa tu internet.');
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw RawgException('La API key de RAWG no es válida.');
    }
    if (res.statusCode == 404) throw RawgException('No se encontró en RAWG.');
    if (res.statusCode == 429) {
      throw RawgException(
        'Se agotaron las consultas a RAWG por ahora. Intenta más tarde.',
      );
    }
    if (res.statusCode != 200) {
      throw RawgException('Error de RAWG (${res.statusCode}).');
    }
    return (jsonDecode(utf8.decode(res.bodyBytes)) as Map)
        .cast<String, Object?>();
  }

  RawgPage _page(Map<String, Object?> j) => RawgPage(
    [
      for (final r in j['results'] as List? ?? const [])
        parseGame((r as Map).cast<String, Object?>()),
    ],
    count: (j['count'] as num?)?.toInt() ?? 0,
    hasNext: j['next'] != null,
  );

  /// Busca juegos por nombre.
  Future<RawgPage> search(String query, {int page = 1}) async => _page(
    await _get('/games', {
      'search': query,
      'page': '$page',
      'page_size': '20',
    }),
  );

  /// Ficha completa de un juego.
  Future<CatalogGame> details(int id) async =>
      parseGame(await _get('/games/$id'), detailed: true);

  /// Juegos de una plataforma, de los más agregados por los usuarios a los
  /// menos.
  Future<RawgPage> platformGames(int platformId, int page) async => _page(
    await _get('/games', {
      'platforms': '$platformId',
      'ordering': '-added',
      'page': '$page',
      'page_size': '$pageSize',
    }),
  );

  /// Todas las plataformas, de la que tiene más juegos a la que menos.
  Future<List<({int id, String name, int? gamesCount})>> platforms() async {
    final out = <({int id, String name, int? gamesCount})>[];
    var page = 1;
    while (true) {
      final j = await _get('/platforms', {
        'page': '$page',
        'page_size': '50',
        'ordering': '-games_count',
      });
      for (final r in j['results'] as List? ?? const []) {
        final m = (r as Map).cast<String, Object?>();
        out.add((
          id: (m['id'] as num).toInt(),
          name: '${m['name']}',
          gamesCount: (m['games_count'] as num?)?.toInt(),
        ));
      }
      if (j['next'] == null || page >= 5) break;
      page++;
    }
    return out;
  }

  void close() => _client.close();
}

List<String> _names(Object? list, [String? inner]) => [
  for (final e in list as List? ?? const [])
    if (e is Map)
      if (inner == null ? e['name'] : (e[inner] as Map?)?['name']
          case final Object n)
        '$n',
];

String? _text(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

/// Convierte un juego de la API (listado o ficha) al modelo local.
CatalogGame parseGame(Map<String, Object?> j, {bool detailed = false}) =>
    CatalogGame(
      rawgId: (j['id'] as num).toInt(),
      title: '${j['name']}'.trim(),
      slug: _text(j['slug']),
      coverUrl: _text(j['background_image']),
      released: _text(j['released']),
      genres: _names(j['genres']),
      platforms: _names(j['platforms'], 'platform'),
      developers: _names(j['developers']),
      publishers: _names(j['publishers']),
      metacritic: (j['metacritic'] as num?)?.toInt(),
      rating: (j['rating'] as num?)?.toDouble(),
      playtime: switch ((j['playtime'] as num?)?.toInt()) {
        final int h when h > 0 => h,
        _ => null,
      },
      esrb: _text((j['esrb_rating'] as Map?)?['name']),
      description: _text(j['description_raw']),
      website: _text(j['website']),
      detailed: detailed,
    );

/// Versión reducida de una imagen de RAWG (más ligera para guardar).
String thumbUrl(String url, {int width = 640}) =>
    url.contains('/media/resize/') || url.contains('/media/crop/')
    ? url
    : url.replaceFirst('/media/', '/media/resize/$width/-/');
