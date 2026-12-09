import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_database.dart';

/// Abre la base de la app en su carpeta de datos.
Future<AppDatabase> openAppDatabase() async {
  final dir = await getApplicationSupportDirectory();
  await Directory(dir.path).create(recursive: true);
  return AppDatabase.openAt(p.join(dir.path, 'gameshelf.db'));
}
