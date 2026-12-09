import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app_scope.dart';
import 'db/open_database.dart';
import 'screens/home_shell.dart';
import 'services/backups.dart';
import 'services/cover_cache.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');
  final db = await openAppDatabase();
  await CoverCache.start();
  runApp(AppScope(db: db, child: const GameShelfApp()));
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
  const GameShelfApp({super.key});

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
    home: const HomeShell(),
  );
}
