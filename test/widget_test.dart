import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/app.dart';
import 'package:gameshelf/app_scope.dart';
import 'package:gameshelf/db/app_database.dart';
import 'package:gameshelf/models.dart';
import 'package:gameshelf/screens/game_form.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('las cinco secciones abren sin errores', (tester) async {
    final db = AppDatabase.inMemory();
    db.saveCatalog([
      const CatalogGame(
        rawgId: 1,
        title: 'Hollow Knight',
        released: '2017-02-24',
      ),
    ]);
    final id = db.saveGame(
      const Game(
        uid: '',
        title: 'Hollow Knight',
        rawgId: 1,
        platforms: ['PC'],
        status: GameStatus.done,
        added: '2026-01-01',
      ),
    );
    db.addToTop(id);
    await tester.pumpWidget(AppScope(db: db, child: const GameShelfApp()));
    await tester.pump();
    expect(find.text('Hollow Knight'), findsWidgets);
    for (final tab in ['Mis juegos', 'Pendientes', '100%', 'Top']) {
      await tester.tap(find.text(tab).last);
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Hollow Knight'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    db.close();
  });

  testWidgets('seleccionar varios en el catálogo y agregarlos', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase.inMemory();
    db.saveCatalog(const [
      CatalogGame(rawgId: 1, title: 'Celeste', platforms: ['PC']),
      CatalogGame(rawgId: 2, title: 'Hades', platforms: ['PC']),
      CatalogGame(rawgId: 3, title: 'Contra', platforms: ['NES']),
    ]);
    await tester.pumpWidget(AppScope(db: db, child: const GameShelfApp()));
    await tester.pump();

    await tester.tap(find.text('Seleccionar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Celeste'));
    await tester.tap(find.text('Hades'));
    await tester.pumpAndSettle();
    expect(find.text('2 seleccionados'), findsOneWidget);
    await tester.tap(find.text('Agregar 2 a Mis juegos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Físico'));
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();

    expect(db.games().map((g) => g.title), ['Celeste', 'Hades']);
    expect(db.games().every((g) => g.format == GameFormat.physical), isTrue);
    expect(find.text('2 seleccionados'), findsNothing);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(db.games(), isEmpty);

    await tester.longPress(find.text('Contra'));
    await tester.pumpAndSettle();
    expect(find.text('1 seleccionado'), findsOneWidget);
    await tester.tap(find.byTooltip('Marcar todos los de este filtro'));
    await tester.pumpAndSettle();
    expect(find.text('3 seleccionados'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    db.close();
  });

  testWidgets('seleccionar varios en Mis juegos y eliminarlos', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase.inMemory();
    for (final t in ['Celeste', 'Contra', 'Hades']) {
      final id = db.saveGame(
        Game(uid: '', title: t, status: GameStatus.done, added: '2026-01-01'),
      );
      db.addToTop(id);
    }
    await tester.pumpWidget(AppScope(db: db, child: const GameShelfApp()));
    await tester.tap(find.text('Mis juegos').last);
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Celeste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contra'));
    await tester.pumpAndSettle();

    // Cancelar no borra nada y conserva la selección.
    await tester.tap(find.byTooltip('Eliminar 2'));
    await tester.pumpAndSettle();
    expect(find.text('• Celeste'), findsOneWidget);
    expect(find.text('• Contra'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(db.games().length, 3);
    expect(find.text('2 seleccionados'), findsOneWidget);

    await tester.tap(find.byTooltip('Eliminar 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(db.games().single.title, 'Hades');
    expect(db.top().single.topPosition, 0);
    expect(find.text('2 seleccionados'), findsNothing);

    // "Marcar todos" respeta la búsqueda.
    db.saveGame(const Game(uid: '', title: 'Halo', added: '2026-01-01'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'halo');
    await tester.tap(find.text('Seleccionar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Marcar todos los de este filtro'));
    await tester.pumpAndSettle();
    expect(find.text('1 seleccionado'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    db.close();
  });

  testWidgets('seleccionar varios en Mis juegos y editarlos', (tester) async {
    // Tamaño de teléfono: los dos botones deben caber.
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase.inMemory();
    for (final t in ['Celeste', 'Contra']) {
      db.saveGame(
        Game(uid: '', title: t, platforms: const ['PC'], added: '2026-01-01'),
      );
    }
    await tester.pumpWidget(AppScope(db: db, child: const GameShelfApp()));
    await tester.tap(find.text('Mis juegos').last);
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Celeste'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Marcar todos los de este filtro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar 2'));
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    Finder inDialog(String text) =>
        find.descendant(of: dialog, matching: find.text(text));
    // Sin elegir nada no hay qué guardar.
    await tester.tap(inDialog('Guardar'));
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);

    await tester.tap(inDialog('Terminado'));
    await tester.ensureVisible(inDialog('Emulado'));
    await tester.tap(inDialog('Emulado'));
    await tester.pumpAndSettle();
    await tester.tap(inDialog('Guardar'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final g in db.games()) {
      expect(g.status, GameStatus.done);
      expect(g.format, GameFormat.emulated);
      expect(g.platforms, ['PC']);
    }
    expect(find.text('2 juegos actualizados'), findsOneWidget);
    expect(find.text('Editar 2'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    db.close();
  });

  testWidgets('al editar, la consola se elige de una lista', (tester) async {
    final db = AppDatabase.inMemory();
    db.savePlatforms([
      (id: 1, name: 'PC', gamesCount: 1),
      (id: 2, name: 'Nintendo Switch', gamesCount: 1),
      (id: 3, name: 'Xbox 360', gamesCount: 1),
    ]);
    db.saveCatalog(const [
      CatalogGame(
        rawgId: 1,
        title: 'Celeste',
        platforms: ['PC', 'Nintendo Switch'],
      ),
    ]);
    final id = db.saveGame(
      const Game(
        uid: '',
        title: 'Celeste',
        rawgId: 1,
        platforms: ['PC'],
        added: '2026-01-01',
      ),
    );
    await tester.pumpWidget(
      AppScope(
        db: db,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showGameForm(context, game: db.game(id)),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    // Las del juego están a la vista.
    await tap('Abrir');
    expect(find.text('Xbox 360'), findsNothing);
    await tap('Nintendo Switch');
    await tap('Guardar');
    expect(db.game(id)!.platforms, ['PC', 'Nintendo Switch']);

    // Cualquier otra, buscándola en la lista completa.
    await tap('Abrir');
    await tap('Otra…');
    await tester.enterText(
      find.widgetWithText(TextField, 'Buscar consola'),
      'xbox',
    );
    await tester.pumpAndSettle();
    await tap('Xbox 360');
    await tap('Guardar');
    const three = ['PC', 'Nintendo Switch', 'Xbox 360'];
    expect(db.game(id)!.platforms, three);

    // Cancelar la lista no cambia nada; tocar una elegida la quita.
    await tap('Abrir');
    await tap('Otra…');
    await tester.tap(find.text('Cancelar').last);
    await tester.pumpAndSettle();
    await tap('Guardar');
    expect(db.game(id)!.platforms, three);
    await tap('Abrir');
    await tap('PC');
    await tap('Guardar');
    expect(db.game(id)!.platforms, ['Nintendo Switch', 'Xbox 360']);

    // Crear la saga desde el juego. Terminado sin fecha sigue sin fecha.
    db.updateGames([id], perfect: true);
    await tap('Abrir');
    await tap('Elegir o crear saga…');
    await tester.enterText(
      find.widgetWithText(TextField, 'Buscar o escribir una nueva'),
      'Montañas',
    );
    await tester.pumpAndSettle();
    await tap('Crear saga "Montañas"');
    expect(db.sagas(), isEmpty);
    await tap('Guardar');
    expect(db.saga(db.game(id)!.sagaUid)!.name, 'Montañas');
    expect(db.game(id)!.finished, isNull);
    expect(db.game(id)!.perfectDay, isNull);

    await tester.pumpWidget(const SizedBox());
    db.close();
  });

  testWidgets('revolver los pendientes y elegir uno al azar', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase.inMemory();
    for (final t in ['A', 'B', 'C']) {
      db.saveGame(Game(uid: '', title: 'Juego $t', added: '2026-01-01'));
    }
    List<String> order() => [
      for (final g
          in db.games().where((g) => g.status == GameStatus.backlog).toList()
            ..sort((a, b) => a.backlogPosition.compareTo(b.backlogPosition)))
        g.title,
    ];
    final original = order();
    await tester.pumpWidget(AppScope(db: db, child: const GameShelfApp()));
    await tester.tap(find.text('Pendientes').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Revolver'));
    await tester.pumpAndSettle();
    expect(order(), isNot(original));
    expect(order(), unorderedEquals(original));
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(order(), original);

    String shown() => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('Juego '),
          ),
        )
        .data!;
    await tester.tap(find.text('Elegir uno'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 10; i++) {
      final before = shown();
      await tester.tap(find.text('Otro'));
      await tester.pumpAndSettle();
      expect(shown(), isNot(before));
    }
    final chosen = shown();
    await tester.tap(find.text('Jugar ahora'));
    await tester.pumpAndSettle();
    expect(
      db.games().singleWhere((g) => g.status == GameStatus.playing).title,
      chosen,
    );
    expect(order().length, 2);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    db.close();
  });

  testWidgets('crear una saga y dividir Mis juegos por saga', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase.inMemory();
    void add(String title, String platform, String released) => db.saveGame(
      Game(
        uid: '',
        title: title,
        platforms: [platform],
        released: released,
        added: '2026-01-01',
      ),
    );
    add('Halo 3', 'Xbox 360', '2007-09-25');
    add('Halo Infinite', 'PC', '2021-12-08');
    add('Hades', 'PC', '2020-09-17');
    await tester.pumpWidget(AppScope(db: db, child: const GameShelfApp()));
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Mis juegos').last);
    await tap(find.text('Crear saga'));
    await tester.enterText(find.byType(TextFormField), 'Halo');
    await tester.pumpAndSettle();
    await tap(find.text('Crear'));

    // La búsqueda ya viene con el nombre de la saga.
    await tap(find.text('Agregar juegos'));
    expect(find.widgetWithText(CheckboxListTile, 'Hades'), findsNothing);
    await tap(find.byTooltip('Marcar todos estos'));
    await tap(find.text('Agregar 2'));
    expect(find.text('2 juegos · por fecha de salida'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Halo 3')).dy,
      lessThan(tester.getTopLeft(find.text('Halo Infinite')).dy),
    );

    await tap(find.byType(BackButton));
    expect(find.text('2 juegos'), findsOneWidget);
    expect(find.text('Sin saga'), findsOneWidget);
    // Los filtros y la búsqueda también valen dentro de cada saga.
    await tester.enterText(find.byType(TextField), 'infinite');
    await tester.pumpAndSettle();
    expect(find.text('1 juego'), findsOneWidget);
    expect(find.text('Sin saga'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    db.close();
  });
}
