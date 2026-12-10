import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/app_scope.dart';
import 'package:gameshelf/db/app_database.dart';
import 'package:gameshelf/models.dart';
import 'package:gameshelf/screens/library_covers_tile.dart';
import 'package:gameshelf/services/cover_cache.dart';
import 'package:gameshelf/services/library_covers.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late AppDatabase db;
  late Directory dir;
  final covers = LibraryCovers.instance;
  String url(int i) => 'https://media.rawg.io/media/games/1/$i.jpg';

  void add(int i, {String? platform}) => db.saveGame(
    Game(
      uid: '',
      title: 'Juego $i',
      coverUrl: url(i),
      platforms: [?platform],
      added: '2026-01-01',
    ),
  );

  setUp(() {
    db = AppDatabase.inMemory();
    dir = Directory.systemTemp.createTempSync('portadas_');
    // Los del catálogo que no son tuyos no se deben bajar.
    db.saveCatalog([
      for (var i = 0; i < 50; i++)
        CatalogGame(rawgId: i, title: 'Juego $i', coverUrl: url(i)),
    ]);
  });
  tearDown(() {
    CoverCache.instance = null;
    db.close();
    dir.deleteSync(recursive: true);
  });

  test('baja solo las de mis juegos, y solo las que faltan', () async {
    var requests = 0;
    var offline = true;
    CoverCache.instance = CoverCache(
      dir,
      client: MockClient((_) async {
        requests++;
        // Sin conexión, solo alcanza a bajar la primera.
        return offline && requests > 1
            ? http.Response('', 500)
            : http.Response.bytes([1], 200);
      }),
    );
    add(1, platform: 'PC');
    add(1, platform: 'NES');
    add(2);
    add(3);
    db.saveGame(const Game(uid: '', title: 'Sin portada', added: '2026-01-01'));
    expect(LibraryCovers.status(db).total, 3);

    await covers.start(db);
    expect(requests, 3);
    expect(covers.failed, 2);
    expect(LibraryCovers.status(db).missing.length, 2);

    offline = false;
    await covers.start(db);
    expect(requests, 5);
    expect(covers.failed, 0);
    expect(LibraryCovers.status(db).missing, isEmpty);
    expect(dir.listSync().length, 3);
  });

  test('se puede detener y continuar', () async {
    CoverCache.instance = CoverCache(
      dir,
      client: MockClient((_) async {
        covers.stop();
        return http.Response.bytes([1], 200);
      }),
    );
    for (var i = 0; i < 20; i++) {
      add(i);
    }
    await covers.start(db);
    expect(covers.running, isFalse);
    expect(LibraryCovers.status(db).missing.length, 12);
    await covers.start(db);
    expect(LibraryCovers.status(db).missing.length, 4);
  });

  testWidgets('el botón descarga y muestra cuántas faltan', (tester) async {
    CoverCache.instance = CoverCache(
      dir,
      client: MockClient((_) async => http.Response.bytes([1], 200)),
    );
    add(1);
    add(2);
    var finished = false;
    await tester.pumpWidget(
      AppScope(
        db: db,
        child: MaterialApp(
          home: Scaffold(
            body: LibraryCoversTile(onDone: () => finished = true),
          ),
        ),
      ),
    );
    expect(find.text('Faltan 2 de 2'), findsOneWidget);
    await tester.tap(find.text('Descargar'));
    await tester.pump();
    expect(find.text('Detener'), findsOneWidget);
    for (var i = 0; i < 100 && !finished; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pump();
    expect(finished, isTrue);
    expect(find.textContaining('Las 2 están guardadas'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
