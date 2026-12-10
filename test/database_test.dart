import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/db/app_database.dart';
import 'package:gameshelf/models.dart';
import 'package:gameshelf/services/rawg.dart';
import 'package:gameshelf/sync/sync_merge.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

Game _new(String title, {GameStatus status = GameStatus.backlog}) =>
    Game(uid: '', title: title, status: status, added: '2026-01-01');

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.inMemory());
  tearDown(() => db.close());

  test('normalizeTitle quita acentos y signos', () {
    expect(
      normalizeTitle('Pokémon: Edición Púrpura!'),
      'pokemon edicion purpura',
    );
  });

  group('catálogo', () {
    test('guarda, busca y filtra', () {
      db.saveCatalog([
        const CatalogGame(
          rawgId: 1,
          title: 'The Legend of Zelda: Breath of the Wild',
          released: '2017-03-03',
          platforms: ['Nintendo Switch', 'Wii U'],
          genres: ['Action', 'Adventure'],
        ),
        const CatalogGame(
          rawgId: 2,
          title: 'Hollow Knight',
          released: '2017-02-24',
          platforms: ['PC', 'Nintendo Switch'],
          genres: ['Action', 'Indie'],
        ),
        const CatalogGame(
          rawgId: 3,
          title: 'Pokémon Escarlata',
          released: '2022-11-18',
          platforms: ['Nintendo Switch'],
        ),
      ], popularityFrom: 0);
      expect(db.catalogCount(), 3);
      expect(db.catalog(query: 'zelda wild').single.rawgId, 1);
      expect(db.catalog(query: 'pokemon').single.rawgId, 3);
      // "ight" no es inicio de palabra.
      expect(db.catalog(query: 'ight'), isEmpty);
      expect(db.catalog(platform: 'PC').single.rawgId, 2);
      expect(db.catalog(genre: 'Action').length, 2);
      expect(db.catalog(year: 2022).single.rawgId, 3);
      expect(db.catalog(sort: CatalogSort.newest).map((g) => g.rawgId), [
        3,
        1,
        2,
      ]);
      expect(db.catalogGenres().first, 'Action');
    });

    test('un listado no borra la ficha completa ya guardada', () {
      db.saveCatalog([
        const CatalogGame(
          rawgId: 7,
          title: 'Celeste',
          developers: ['Maddy Makes Games'],
          description: 'Sube la montaña.',
          detailed: true,
        ),
      ]);
      db.saveCatalog([
        const CatalogGame(rawgId: 7, title: 'Celeste', metacritic: 92),
      ]);
      final g = db.catalogGame(7)!;
      expect(g.detailed, isTrue);
      expect(g.developers, ['Maddy Makes Games']);
      expect(g.description, 'Sube la montaña.');
      expect(g.metacritic, 92);
    });

    test('filtra por si está o no en mis juegos', () {
      db.saveCatalog([
        const CatalogGame(rawgId: 1, title: 'Hades'),
        const CatalogGame(rawgId: 2, title: 'Celeste'),
      ]);
      db.saveGame(
        const Game(uid: '', title: 'Hades', rawgId: 1, added: '2026-01-01'),
      );
      expect(db.catalog(owned: true).single.rawgId, 1);
      expect(db.catalog(owned: false).single.rawgId, 2);
      expect(db.catalog().length, 2);
    });

    test('borrar el catálogo no toca tu colección', () {
      db.saveCatalog([const CatalogGame(rawgId: 1, title: 'Hades')]);
      db.saveGame(_new('Hades'));
      db.clearCatalog();
      expect(db.catalogCount(), 0);
      expect(db.games().length, 1);
    });
  });

  group('mis juegos', () {
    test('los nuevos van al final de los pendientes', () {
      final a = db.saveGame(_new('A'));
      final b = db.saveGame(_new('B'));
      expect(db.game(a)!.backlogPosition, 0);
      expect(db.game(b)!.backlogPosition, 1);
      db.reorderBacklog([b, a]);
      expect(db.game(b)!.backlogPosition, 0);
    });

    test('guarda el formato y viaja al sincronizar', () {
      final id = db.saveGame(
        const Game(
          uid: '',
          title: 'Metroid',
          format: GameFormat.physical,
          added: '2026-01-01',
        ),
      );
      expect(db.game(id)!.format, GameFormat.physical);
      final other = AppDatabase.inMemory();
      other.applyRows(db.exportRows());
      expect(other.game(id)!.format, GameFormat.physical);
      other.close();
    });

    test('agrega varios del catálogo de golpe', () {
      db.saveGame(
        const Game(uid: '', title: 'Hades', rawgId: 1, added: '2026-01-01'),
      );
      final added = db.addFromCatalog(
        const [
          CatalogGame(rawgId: 1, title: 'Hades', platforms: ['PC']),
          CatalogGame(
            rawgId: 2,
            title: 'Celeste',
            platforms: ['PC', 'Nintendo Switch'],
            playtime: 8,
          ),
          CatalogGame(rawgId: 3, title: 'Contra', platforms: ['NES']),
          CatalogGame(rawgId: 4, title: 'Halo', platforms: ['Xbox', 'PC']),
        ],
        platforms: ['Nintendo Switch'],
        status: GameStatus.done,
        format: GameFormat.digital,
      );
      // Hades ya estaba: no se duplica.
      expect(added.length, 3);
      final [celeste, contra, halo] = [for (final id in added) db.game(id)!];
      expect(celeste.platforms, ['Nintendo Switch']);
      expect(celeste.hoursToBeat, 8);
      expect(celeste.status, GameStatus.done);
      expect(celeste.finished, isNull);
      expect(celeste.format, GameFormat.digital);
      expect(contra.platforms, ['NES']);
      expect(halo.platforms, isEmpty);
      expect(contra.backlogPosition, celeste.backlogPosition + 1);
      db.deleteGames(added);
      expect(db.games().single.title, 'Hades');
    });

    test('edita varios de golpe y respeta lo que no se cambia', () {
      String add(String title, String platform, {String? finished}) =>
          db.saveGame(
            Game(
              uid: '',
              title: title,
              platforms: [platform],
              status: finished == null ? GameStatus.backlog : GameStatus.done,
              finished: finished,
              format: GameFormat.physical,
              note: 'nota de $title',
              added: '2026-01-01',
            ),
          );
      final a = add('A', 'PC', finished: '2025-05-05');
      final b = add('B', 'PC', finished: '2025-06-06');
      final c = add('C', 'NES');
      for (final id in [a, b]) {
        db.addToTop(id);
        db.addToTop(id, platform: 'PC');
      }

      // Solo el formato: nada más cambia.
      db.updateGames([a, c], format: GameFormat.emulated);
      expect(db.game(a)!.format, GameFormat.emulated);
      expect(db.game(b)!.format, GameFormat.physical);
      expect(db.game(a)!.platforms, ['PC']);
      expect(db.game(a)!.finished, '2025-05-05');
      expect(db.game(a)!.platformTops, {'PC': 0});
      expect(db.game(c)!.status, GameStatus.backlog);
      expect(db.game(c)!.note, 'nota de C');

      // 100%: los termina, sin inventar fechas.
      db.updateGames([a, c], perfect: true);
      expect(db.game(c)!.status, GameStatus.done);
      expect(db.game(c)!.perfect, isTrue);
      expect(db.game(c)!.perfectDay, isNull);
      expect(db.game(c)!.finished, isNull);
      expect(db.game(a)!.finished, '2025-05-05');

      // Otra plataforma: sale del top de la anterior, no del super top.
      db.updateGames([a], platforms: ['Nintendo Switch']);
      expect(db.game(a)!.platforms, ['PC', 'Nintendo Switch']);
      expect(db.game(a)!.platformTops, {'PC': 0});
      db.updateGames(
        [a],
        platforms: ['Nintendo Switch'],
        replacePlatforms: true,
      );
      expect(db.game(a)!.platforms, ['Nintendo Switch']);
      expect(db.game(a)!.platformTops, isEmpty);
      expect(db.game(a)!.topPosition, 0);
      expect(db.game(b)!.platformTops, {'PC': 0});

      // Ya no terminados: salen de todo lo que es de terminados.
      db.updateGames([a, b], status: GameStatus.dropped);
      expect(db.top(), isEmpty);
      expect(db.game(a)!.perfect, isFalse);
      expect(db.game(a)!.finished, isNull);
    });

    test('estado y 100% anotan fechas', () {
      final id = db.saveGame(_new('Celeste'));
      db.setStatus(db.game(id)!, GameStatus.playing);
      expect(db.game(id)!.started, isNotNull);
      db.setPerfect(db.game(id)!, true, day: '2026-05-01');
      final g = db.game(id)!;
      expect(g.perfect, isTrue);
      expect(g.perfectDay, '2026-05-01');
      expect(g.status, GameStatus.done);
      expect(g.finished, '2026-05-01');
      db.setPerfect(g, false);
      expect(db.game(id)!.perfect, isFalse);
      expect(db.game(id)!.perfectDay, isNull);
      expect(db.game(id)!.status, GameStatus.done);
      db.setStatus(db.game(id)!, GameStatus.dropped);
      expect(db.game(id)!.finished, isNull);
    });
  });

  group('top', () {
    test('solo entran juegos terminados y salen si dejan de estarlo', () {
      final a = db.saveGame(_new('A'));
      expect(db.addToTop(a), isFalse);
      db.setStatus(db.game(a)!, GameStatus.done);
      expect(db.addToTop(a), isTrue);
      final b = db.saveGame(_new('B', status: GameStatus.done));
      db.addToTop(b);
      db.setStatus(db.game(a)!, GameStatus.dropped);
      expect(db.top().single.uid, b);
      expect(db.top().single.topPosition, 0);
    });

    test('top por plataforma, aparte del super top', () {
      Game on(String t, String p) => Game(
        uid: '',
        title: t,
        platforms: [p],
        status: GameStatus.done,
        added: '2026-01-01',
      );
      final zelda = db.saveGame(on('Zelda', 'Nintendo Switch'));
      final mario = db.saveGame(on('Mario', 'Nintendo Switch'));
      final gow = db.saveGame(on('God of War', 'PlayStation 5'));
      db.addToTop(mario, platform: 'Nintendo Switch');
      db.addToTop(zelda, platform: 'Nintendo Switch', place: 0);
      db.addToTop(gow, platform: 'PlayStation 5');
      db.addToTop(gow);
      expect(db.top(platform: 'Nintendo Switch').map((g) => g.title), [
        'Zelda',
        'Mario',
      ]);
      expect(db.top(platform: 'PlayStation 5').single.title, 'God of War');
      expect(db.top().single.title, 'God of War');
      expect(db.topPlatforms().toSet(), {'Nintendo Switch', 'PlayStation 5'});
      // Sin plataforma no tiene top de plataforma.
      final none = db.saveGame(_new('Tetris', status: GameStatus.done));
      expect(db.addToTop(none, platform: 'PC'), isFalse);
      // Cambiar de plataforma lo saca del top de la anterior.
      final z = db.game(zelda)!;
      db.saveGame(
        Game(
          uid: z.uid,
          title: z.title,
          platforms: const ['PC'],
          status: z.status,
          platformTops: z.platformTops,
          added: z.added,
        ),
      );
      expect(db.game(zelda)!.platformTops, isEmpty);
      expect(db.top(platform: 'Nintendo Switch').single.platformTops, {
        'Nintendo Switch': 0,
      });
      db.removeFromTop(gow, platform: 'PlayStation 5');
      expect(db.top(platform: 'PlayStation 5'), isEmpty);
      expect(db.top().single.uid, gow);
    });

    test('agregar, reordenar, quitar y borrar', () {
      final a = db.saveGame(_new('A', status: GameStatus.done));
      final b = db.saveGame(_new('B', status: GameStatus.done));
      final c = db.saveGame(_new('C', status: GameStatus.done));
      db.addToTop(a);
      db.addToTop(b);
      db.addToTop(c, place: 0);
      expect(db.top().map((g) => g.title), ['C', 'A', 'B']);
      db.reorderTop([a, b, c]);
      expect(db.top().map((g) => g.title), ['A', 'B', 'C']);
      db.removeFromTop(a);
      expect(db.top().map((g) => g.topPosition), [0, 1]);
      db.deleteGame(b);
      expect(db.top().single.uid, c);
      expect(db.top().single.topPosition, 0);
    });
  });

  test('un juego en varias plataformas entra en el top de cada una', () {
    String add(String title, List<String> platforms) => db.saveGame(
      Game(
        uid: '',
        title: title,
        platforms: platforms,
        status: GameStatus.done,
        added: '2026-01-01',
      ),
    );
    final a = add('A', ['PC', 'Xbox 360', ' PC ', '']);
    final b = add('B', ['Xbox 360']);
    expect(db.game(a)!.platforms, ['PC', 'Xbox 360']);
    expect(db.platformNames(), ['PC', 'Xbox 360']);
    expect(db.topPlatforms(), ['Xbox 360', 'PC']);
    db.addToTop(a, platform: 'PC');
    db.addToTop(b, platform: 'Xbox 360');
    db.addToTop(a, platform: 'Xbox 360', place: 0);
    expect(db.top(platform: 'Xbox 360').map((g) => g.title), ['A', 'B']);
    expect(db.top(platform: 'PC').single.uid, a);

    // Quitar la primera plataforma conserva su lugar en la otra.
    db.updateGames([a], platforms: ['Xbox 360'], replacePlatforms: true);
    expect(db.game(a)!.platformTops, {'Xbox 360': 0});
    expect(db.top(platform: 'PC'), isEmpty);

    // Viaja al sincronizar, y al borrarlo se recorren los demás.
    db.updateGames([a], platforms: ['PC']);
    final other = AppDatabase.inMemory()..applyRows(db.exportRows());
    expect(other.game(a)!.platforms, ['Xbox 360', 'PC']);
    expect(other.game(a)!.platformTops, {'Xbox 360': 0});
    other.close();
    db.deleteGame(a);
    expect(db.top(platform: 'Xbox 360').single.platformTops, {'Xbox 360': 0});
  });

  test('sagas: crear, asignar, renombrar, juntar y borrar', () {
    final a = db.saveGame(_new('Zelda 1'));
    final b = db.saveGame(_new('Zelda 2'));
    final zelda = db.ensureSaga(' Zelda ');
    // El mismo nombre no crea otra.
    expect(db.ensureSaga('ZELDA'), zelda);
    expect(db.ensureSaga('ゼルダ'), isNot(db.ensureSaga('マリオ')));
    db.updateGames([a], sagaUid: zelda);
    db.updateGames([b], sagaUid: db.ensureSaga('Leyenda'));
    // Otros cambios no la quitan.
    db.setStatus(db.game(a)!, GameStatus.playing);
    expect(db.saga(db.game(a)!.sagaUid)!.name, 'Zelda');

    final other = AppDatabase.inMemory()..applyRows(db.exportRows());
    expect(other.saga(other.game(a)!.sagaUid)!.name, 'Zelda');
    other.close();

    // Renombrar a una que existe las junta.
    final kept = db.renameSaga(zelda, 'leyenda');
    expect(db.game(a)!.sagaUid, kept);
    expect(db.game(b)!.sagaUid, kept);
    expect(db.saga(zelda), isNull);
    db.renameSaga(kept, 'The Legend of Zelda');
    expect(db.saga(kept)!.name, 'The Legend of Zelda');

    db.deleteSaga(kept);
    expect(db.games().length, 2);
    expect(db.games().every((g) => g.sagaUid == null), isTrue);
  });

  test('actualiza una base de la versión anterior sin perder nada', () {
    final dir = Directory.systemTemp.createTempSync('gameshelf_');
    final path = p.join(dir.path, 'gameshelf.db');
    AppDatabase.openAt(path).close();
    void raw(String sql) {
      final d = sqlite3.open(path);
      d.execute(sql);
      d.close();
    }

    raw('''
      DROP TABLE sagas;
      ALTER TABLE games DROP COLUMN more_platforms;
      ALTER TABLE games DROP COLUMN saga;
      PRAGMA user_version = 2;
      INSERT INTO games (uid, title, platform, status, added, updated_at,
        platform_top_position) VALUES ('u', 'Halo', 'Xbox 360', 'done',
        '2026-01-01', '2026-01-01T00:00:00.000Z', 0);
    ''');
    var d = AppDatabase.openAt(path);
    expect(d.game('u')!.platforms, ['Xbox 360']);
    expect(
      File(
        p.join(dir.path, 'respaldos_automaticos', 'antes_de_actualizar_v2.db'),
      ).existsSync(),
      isTrue,
    );
    expect(d.top(platform: 'Xbox 360').single.uid, 'u');
    d.updateGames(['u'], platforms: ['PC'], sagaUid: d.ensureSaga('Halo'));
    d.close();

    // La versión anterior de la app abre la base y le baja el número.
    raw('PRAGMA user_version = 2');
    d = AppDatabase.openAt(path);
    expect(d.game('u')!.platforms, ['Xbox 360', 'PC']);
    expect(d.saga(d.game('u')!.sagaUid)!.name, 'Halo');
    d.close();
    dir.deleteSync(recursive: true);
  });

  test('sincronizar combina las colecciones y respeta lo más reciente', () {
    final other = AppDatabase.inMemory();
    final shared = db.saveGame(_new('Compartido'));
    other.applyRows(db.exportRows());
    db.saveGame(_new('Solo aquí'));
    other.saveGame(_new('Solo allá'));
    other.setPerfect(other.game(shared)!, true);

    final result = mergeRows(db.exportRows(), other.exportRows());
    db.applyRows(result.toHere);
    other.applyRows(result.toThere);

    for (final d in [db, other]) {
      expect(d.games().map((g) => g.title).toSet(), {
        'Compartido',
        'Solo aquí',
        'Solo allá',
      });
      expect(d.game(shared)!.perfect, isTrue);
    }
    // El catálogo no viaja.
    expect(db.exportRows().keys, ['sagas', 'games']);
    other.close();
  });

  test('parseGame lee un juego de la API de RAWG', () {
    final g = parseGame({
      'id': 3498,
      'slug': 'grand-theft-auto-v',
      'name': 'Grand Theft Auto V',
      'released': '2013-09-17',
      'background_image': 'https://media.rawg.io/media/games/456/456dea5e1c7e3cd07060c14e96612001.jpg',
      'rating': 4.47,
      'metacritic': 92,
      'playtime': 74,
      'platforms': [
        {
          'platform': {'id': 4, 'name': 'PC'},
        },
        {
          'platform': {'id': 187, 'name': 'PlayStation 5'},
        },
      ],
      'genres': [
        {'id': 4, 'name': 'Action'},
      ],
      'developers': [
        {'name': 'Rockstar North'},
      ],
      'esrb_rating': {'name': 'Mature'},
      'description_raw': 'Los Santos.',
    }, detailed: true);
    expect(g.rawgId, 3498);
    expect(g.platforms, ['PC', 'PlayStation 5']);
    expect(g.genres, ['Action']);
    expect(g.developers, ['Rockstar North']);
    expect(g.year, 2013);
    expect(g.esrb, 'Mature');
    expect(g.playtime, 74);
    expect(
      thumbUrl(g.coverUrl!),
      'https://media.rawg.io/media/resize/640/-/games/456/456dea5e1c7e3cd07060c14e96612001.jpg',
    );
  });
}
