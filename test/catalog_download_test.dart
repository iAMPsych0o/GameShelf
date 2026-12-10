import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/db/app_database.dart';
import 'package:gameshelf/services/catalog_download.dart';
import 'package:gameshelf/services/cover_cache.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late AppDatabase db;
  late Directory dir;
  final dl = CatalogDownloader.instance;

  setUp(() {
    db = AppDatabase.inMemory()..rawgKey = 'prueba';
    db.savePlatforms([
      (id: 1, name: 'NES', gamesCount: 120),
      (id: 2, name: 'SNES', gamesCount: 120),
    ]);
    dir = Directory.systemTemp.createTempSync('portadas_');
  });
  tearDown(() {
    CoverCache.instance = null;
    db.close();
    dir.deleteSync(recursive: true);
  });

  /// RAWG de mentira: 3 páginas de 40 juegos por plataforma.
  MockClient rawg({int? failPage}) => MockClient((req) async {
    if (req.url.host != 'api.rawg.io') {
      return http.Response.bytes([1], 200);
    }
    final platform = int.parse(req.url.queryParameters['platforms']!);
    final page = int.parse(req.url.queryParameters['page']!);
    if (page == failPage) return http.Response('', 502);
    return http.Response(
      jsonEncode({
        'count': 120,
        'next': page < 3 ? 'sigue' : null,
        'results': [
          for (var i = 0; i < 40; i++)
            {
              'id': platform * 1000 + page * 100 + i,
              'name': 'Juego $platform-$page-$i',
              'background_image':
                  'https://media.rawg.io/media/games/$platform/$page-$i.jpg',
            },
        ],
      }),
      200,
    );
  });

  const limit = Duration(seconds: 15);

  test('baja varias plataformas completas, con portadas', () async {
    final client = rawg();
    CoverCache.instance = CoverCache(dir, client: client);
    await http
        .runWithClient(
          () => dl.start(db, db.platforms(), covers: true),
          () => client,
        )
        .timeout(limit);
    expect(dl.error, isNull);
    expect(dl.running, isFalse);
    expect(db.platforms().every((p) => p.complete), isTrue);
    expect(db.catalogCount(), 240);
    expect(dir.listSync().length, 240);
  });

  test('cada plataforma en cola usa sus propias opciones', () async {
    final client = rawg();
    await http.runWithClient(() async {
      final [nes, snes] = db.platforms();
      final first = dl.start(db, [nes], maxGames: 40);
      await dl.start(db, [snes]);
      await first.timeout(limit);
    }, () => client);
    final [nes, snes] = db.platforms();
    expect(nes.downloaded, 40);
    expect(snes.downloaded, 120);
  });

  test('si RAWG falla avisa, y después continúa donde se quedó', () async {
    Future<void> run(MockClient c) => http
        .runWithClient(() => dl.start(db, [db.platforms().first]), () => c)
        .timeout(limit);
    await run(rawg(failPage: 2));
    expect(dl.error, contains('502'));
    expect(db.platforms().first.nextPage, 2);
    await run(rawg());
    expect(dl.error, isNull);
    expect(db.platforms().first.complete, isTrue);
    expect(db.platforms().first.downloaded, 120);
  });
}
