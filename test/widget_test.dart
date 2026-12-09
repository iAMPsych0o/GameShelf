import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/app_scope.dart';
import 'package:gameshelf/db/app_database.dart';
import 'package:gameshelf/main.dart';
import 'package:gameshelf/models.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('las cinco secciones abren sin errores', (tester) async {
    final db = AppDatabase.inMemory();
    db.saveCatalog([
      const CatalogGame(rawgId: 1, title: 'Hollow Knight', released: '2017-02-24'),
    ]);
    final id = db.saveGame(
      const Game(uid: '', title: 'Hollow Knight', rawgId: 1, added: '2026-01-01'),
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
}
