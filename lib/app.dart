import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'app_scope.dart';
import 'db/app_database.dart';
import 'screens/home_shell.dart';
import 'screens/storage_missing_screen.dart';
import 'services/backups.dart';
import 'services/cover_cache.dart';
import 'services/storage_location.dart';
import 'theme.dart';

/// Abre los datos donde estén y muestra la app. Si se movieron a una carpeta
/// que ahora no está, lo avisa en vez de empezar con una base vacía.
Future<void> startApp() async {
  final storage = StorageLocation.instance ??= StorageLocation(
    await getApplicationSupportDirectory(),
  );
  AppDatabase? db;
  Object? error;
  if (storage.available) {
    try {
      db = storage.open();
    } catch (e) {
      if (storage.isDefault) rethrow;
      error = e;
    }
  }
  if (db == null) {
    runApp(
      GameShelfApp(
        key: UniqueKey(),
        home: StorageMissingScreen(storage: storage, error: error),
      ),
    );
    return;
  }
  showApp(db);
}

/// Muestra la app con [db]. Se puede llamar otra vez con otra base (al mover
/// los datos): todas las pantallas se vuelven a crear.
/// [notice] muestra un aviso cuando recibe un texto.
void showApp(AppDatabase db, {ValueNotifier<String?>? notice}) {
  CoverCache.start(db.directory!);
  runApp(
    AppScope(
      key: ObjectKey(db),
      db: db,
      child: GameShelfApp(home: HomeShell(notice: notice)),
    ),
  );
  // Respaldo del día, unos segundos después de abrir.
  unawaited(
    Future<void>.delayed(const Duration(seconds: 5), () {
      try {
        Backups.daily(db);
      } catch (e) {
        debugPrint('No se pudo hacer el respaldo diario: $e');
      }
    }),
  );
}

class GameShelfApp extends StatelessWidget {
  const GameShelfApp({super.key, this.home = const HomeShell()});

  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'GameShelf',
    debugShowCheckedModeBanner: false,
    theme: appTheme,
    locale: const Locale('es'),
    supportedLocales: const [Locale('es')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: home,
  );
}
