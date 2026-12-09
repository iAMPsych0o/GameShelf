import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/db/app_database.dart';
import 'package:gameshelf/models.dart';
import 'package:gameshelf/services/rawg.dart';
import 'package:gameshelf/sync/sync_merge.dart';

Game _new(String title, {GameStatus status = GameStatus.backlog}) => Game(
  uid: '',
  title: title,
  status: status,
  added: '2026-01-01',
);

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.inMemory());
  tearDown(() => db.close());

  test('normalizeTitle quita acentos y signos', () {
    expect(normalizeTitle('Pokémon: Edición Púrpura!'), 'pokemon edicion purpura');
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
      expect(
        db.catalog(sort: CatalogSort.newest).map((g) => g.rawgId),
        [3, 1, 2],
      );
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
    test('agregar, reordenar, quitar y borrar', () {
      final a = db.saveGame(_new('A'));
      final b = db.saveGame(_new('B'));
      final c = db.saveGame(_new('C'));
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
    expect(db.exportRows().keys, ['games']);
    other.close();
  });

  test('parseGame lee un juego de la API de RAWG', () {
    final g = parseGame({
      'id': 3498,
      'slug': 'grand-theft-auto-v',
      'name': 'Grand Theft Auto V',
      'released': '2013-09-17',
      'background_image':
          'https://media.rawg.io/media/games/456/456dea5e1c7e3cd07060c14e96612001.jpg',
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
