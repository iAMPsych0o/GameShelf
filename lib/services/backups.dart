import 'dart:io';

import 'package:path/path.dart' as p;

import '../db/app_database.dart';

/// Un respaldo guardado en la carpeta de GameShelf.
class BackupFile {
  const BackupFile(this.path, this.kind, this.date, this.bytes);

  final String path;

  /// 'diario', 'manual', 'antes de restaurar' o 'antes de sincronizar'.
  final String kind;
  final DateTime date;
  final int bytes;
}

/// Respaldos de la base: uno automático al día (se guardan los últimos 30),
/// manuales cuando quieras, y restaurar cualquiera.
class Backups {
  Backups._();

  static const keepDaily = 30;
  static const keepManual = 20;

  static Directory? folder(AppDatabase db) {
    final dir = db.directory;
    if (dir == null) return null;
    return Directory(p.join(dir, 'respaldos_automaticos'))
      ..createSync(recursive: true);
  }

  static String _stamp(DateTime d) => d
      .toIso8601String()
      .replaceAll(RegExp(r'[:.]'), '-')
      .substring(0, 19);

  static const _prefixes = {
    'diario_': 'diario',
    'manual_': 'manual',
    'antes_de_restaurar_': 'antes de restaurar',
    'antes_de_sincronizar_': 'antes de sincronizar',
  };

  static List<BackupFile> list(AppDatabase db) {
    final dir = folder(db);
    if (dir == null) return const [];
    final out = <BackupFile>[];
    for (final f in dir.listSync().whereType<File>()) {
      final name = p.basename(f.path);
      if (!name.endsWith('.db')) continue;
      for (final e in _prefixes.entries) {
        if (!name.startsWith(e.key)) continue;
        final date = _parse(name.substring(e.key.length, name.length - 3));
        if (date != null) {
          out.add(BackupFile(f.path, e.value, date, f.lengthSync()));
        }
      }
    }
    out.sort((a, b) => b.date.compareTo(a.date));
    return out;
  }

  /// "2026-12-04T10-33-19" o "2026-12-04".
  static DateTime? _parse(String s) {
    final m = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2})-(\d{2})-(\d{2}))?',
    ).firstMatch(s);
    if (m == null) return null;
    int g(int i) => int.parse(m.group(i) ?? '0');
    return DateTime(g(1), g(2), g(3), g(4), g(5), g(6));
  }

  static String? create(AppDatabase db, {String kind = 'manual_'}) {
    final dir = folder(db);
    if (dir == null) return null;
    final path = p.join(dir.path, '$kind${_stamp(DateTime.now())}.db');
    db.backupTo(path);
    _prune(db);
    return path;
  }

  /// Respaldo del día si todavía no hay. Devuelve la ruta si se hizo.
  static String? daily(AppDatabase db, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final has = list(db).any(
      (b) =>
          b.kind == 'diario' &&
          b.date.year == today.year &&
          b.date.month == today.month &&
          b.date.day == today.day,
    );
    if (has) return null;
    return create(db, kind: 'diario_');
  }

  static void _prune(AppDatabase db) {
    final all = list(db);
    void keep(String kind, int n) {
      for (final b in all.where((b) => b.kind == kind).skip(n)) {
        try {
          File(b.path).deleteSync();
        } catch (_) {}
      }
    }

    keep('diario', keepDaily);
    keep('manual', keepManual);
    keep('antes de restaurar', 5);
  }

  /// Restaura [path]; antes guarda una copia de lo actual por si acaso.
  static Future<void> restore(AppDatabase db, String path) async {
    create(db, kind: 'antes_de_restaurar_');
    await db.restoreFrom(path);
  }
}
