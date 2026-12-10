import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/app.dart';
import 'package:gameshelf/app_scope.dart';
import 'package:gameshelf/db/app_database.dart';
import 'package:gameshelf/models.dart';
import 'package:gameshelf/screens/home_shell.dart';
import 'package:gameshelf/screens/storage_tile.dart';
import 'package:gameshelf/services/storage_location.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late StorageLocation storage;
  late AppDatabase db;

  Directory dir(String name) => Directory(p.join(root.path, name));
  File file(Directory d, String a, String b) => File(p.join(d.path, a, b));

  setUp(() {
    root = Directory.systemTemp.createTempSync('gameshelf_');
    storage = StorageLocation(dir('original'));
    db = storage.open()..rawgKey = 'prueba';
    db.saveGame(const Game(uid: '', title: 'Hades', added: '2026-01-01'));
    db.saveCatalog(const [CatalogGame(rawgId: 1, title: 'Hades')]);
    file(storage.home, 'portadas', 'a.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    file(storage.home, 'respaldos_automaticos', 'diario_2026-12-01.db')
      ..createSync(recursive: true)
      ..writeAsBytesSync([4, 5]);
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('mueve todo, recuerda la carpeta y borra lo anterior', () async {
    final target = dir('nueva');
    final moved = await storage.copyTo(db, target);
    db.close();
    expect(storage.removeOld(storage.home), isTrue);

    expect(moved.games().single.title, 'Hades');
    expect(moved.catalogCount(), 1);
    expect(moved.rawgKey, 'prueba');
    expect(file(target, 'portadas', 'a.jpg').readAsBytesSync(), [1, 2, 3]);
    expect(
      file(
        target,
        'respaldos_automaticos',
        'diario_2026-12-01.db',
      ).existsSync(),
      isTrue,
    );
    expect(storage.home.listSync().map((e) => p.basename(e.path)), [
      'ubicacion.txt',
    ]);
    moved.close();

    // Al volver a abrir la app se usa la carpeta nueva.
    final again = StorageLocation(storage.home);
    expect(p.equals(again.current.path, target.path), isTrue);
    expect(again.available, isTrue);
    final reopened = again.open();
    expect(reopened.games().single.title, 'Hades');

    // Y se puede regresar a la original.
    final back = await again.copyTo(reopened, again.home);
    reopened.close();
    expect(again.removeOld(target), isTrue);
    expect(again.isDefault, isTrue);
    expect(target.existsSync(), isFalse);
    expect(back.games().single.title, 'Hades');
    back.close();
  });

  test('si la carpeta no está, no se da por buena una base vacía', () async {
    final target = dir('externo');
    (await storage.copyTo(db, target)).close();
    db.close();
    target.renameSync(dir('desconectado').path);
    expect(StorageLocation(storage.home).available, isFalse);
  });

  test('si falla a medias, todo sigue como estaba', () async {
    final target = dir('nueva')..createSync();
    // Un archivo ocupa el lugar de la carpeta de respaldos.
    final obstacle = File(p.join(target.path, 'respaldos_automaticos'))
      ..writeAsStringSync('ajeno');
    await expectLater(
      storage.copyTo(db, target),
      throwsA(isA<StorageException>()),
    );
    expect(storage.isDefault, isTrue);
    expect(StorageLocation.hasData(target), isFalse);
    expect(Directory(p.join(target.path, 'portadas')).existsSync(), isFalse);
    expect(obstacle.readAsStringSync(), 'ajeno');
    expect(db.games().length, 1);
    expect(file(storage.home, 'portadas', 'a.jpg').existsSync(), isTrue);
    db.close();
  });

  test('no pisa otros datos ni acepta carpetas dentro de la actual', () async {
    final other = dir('otra')..createSync();
    AppDatabase.openAt(StorageLocation.dbFile(other).path).close();
    final inside = Directory(p.join(storage.home.path, 'portadas', 'x'));
    for (final target in [other, inside, storage.home]) {
      await expectLater(
        storage.copyTo(db, target),
        throwsA(isA<StorageException>()),
      );
    }
    expect(StorageLocation.hasData(other), isTrue);
    db.close();
  });

  test('en una carpeta con otras cosas usa una subcarpeta', () {
    final empty = dir('vacia')..createSync();
    final busy = dir('ocupada')..createSync();
    File(p.join(busy.path, 'foto.png')).createSync();
    expect(storage.targetFor(empty).path, empty.path);
    expect(storage.targetFor(busy).path, p.join(busy.path, 'GameShelf'));
    expect(storage.targetFor(storage.home).path, storage.home.path);
    db.close();
  });

  testWidgets('mover desde la app cambia de base sin reiniciar', (
    tester,
  ) async {
    final target = dir('nueva');
    final old = storage.home;
    await tester.pumpWidget(
      AppScope(
        key: ObjectKey(db),
        db: db,
        child: GameShelfApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => moveStorage(context, storage, target),
                child: const Text('Probar'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Probar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mover'));
    // La copia usa archivos de verdad: hay que dejar correr el reloj real.
    for (var i = 0; i < 100 && find.byType(HomeShell).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(HomeShell), findsOneWidget);
    expect(find.textContaining('Datos movidos a'), findsOneWidget);
    expect(StorageLocation.hasData(old), isFalse);
    final now = AppScope.of(tester.element(find.byType(HomeShell))).db;
    expect(now.directory, target.path);
    expect(now.games().single.title, 'Hades');

    await tester.pump(const Duration(seconds: 15));
    await tester.pumpWidget(const SizedBox());
    now.close();
  });
}
