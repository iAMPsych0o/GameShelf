import 'dart:io';

import 'package:path/path.dart' as p;

import '../db/app_database.dart';

class StorageException implements Exception {
  StorageException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Dónde se guardan la base, las portadas y los respaldos.
///
/// Por omisión es la carpeta de datos de la app ([home]). Si se movieron, en
/// [home] queda un archivo de texto con la carpeta nueva.
class StorageLocation {
  StorageLocation(this.home);

  /// La que usa la app abierta (null en pruebas).
  static StorageLocation? instance;

  final Directory home;

  static const dbName = 'gameshelf.db';
  static const coversName = 'portadas';
  static const backupsName = 'respaldos_automaticos';

  File get _pointer => File(p.join(home.path, 'ubicacion.txt'));

  Directory get current {
    if (!_pointer.existsSync()) return home;
    final path = _pointer.readAsStringSync().trim();
    return path.isEmpty ? home : Directory(path);
  }

  bool get isDefault => p.equals(current.path, home.path);

  /// Falso si los datos se movieron y su carpeta no está (por ejemplo, un
  /// disco externo desconectado). En ese caso no hay que crear una base vacía.
  bool get available => isDefault || hasData(current);

  static File dbFile(Directory dir) => File(p.join(dir.path, dbName));

  static bool hasData(Directory dir) => dbFile(dir).existsSync();

  static Directory covers(Directory dir) =>
      Directory(p.join(dir.path, coversName));

  AppDatabase open() {
    current.createSync(recursive: true);
    return AppDatabase.openAt(dbFile(current).path);
  }

  /// Carpeta que se usará al elegir [picked]: ella misma si está vacía o ya
  /// tiene datos de GameShelf; si tiene otras cosas, una subcarpeta, para no
  /// revolver los archivos.
  Directory targetFor(Directory picked) {
    if (p.equals(picked.path, home.path) ||
        p.equals(picked.path, current.path) ||
        hasData(picked) ||
        (picked.existsSync() && picked.listSync().isEmpty)) {
      return picked;
    }
    return Directory(p.join(picked.path, 'GameShelf'));
  }

  /// Desde ahora los datos están en [dir] (no copia nada).
  void use(Directory dir) {
    if (p.equals(dir.path, home.path)) {
      if (_pointer.existsSync()) _pointer.deleteSync();
      return;
    }
    home.createSync(recursive: true);
    File('${_pointer.path}.tmp')
      ..writeAsStringSync(p.absolute(dir.path), flush: true)
      ..renameSync(_pointer.path);
  }

  /// Copia todo a [target], comprueba la copia y la deja como ubicación
  /// actual. Devuelve la base nueva, ya abierta. No borra nada de la carpeta
  /// anterior (ver [removeOld]); si algo falla, quita lo que copió y todo
  /// sigue como estaba.
  Future<AppDatabase> copyTo(
    AppDatabase db,
    Directory target, {
    void Function(int done, int total)? onProgress,
  }) async {
    final from = current;
    if (p.equals(from.path, target.path)) {
      throw StorageException('Los datos ya están en esa carpeta.');
    }
    if (p.isWithin(from.path, target.path)) {
      throw StorageException(
        'Elige una carpeta que no esté dentro de la actual.',
      );
    }
    if (hasData(target)) {
      throw StorageException('Esa carpeta ya tiene datos de GameShelf.');
    }
    final created = <File>[];
    AppDatabase? copy;
    try {
      await target.create(recursive: true);
      final files = [
        for (final name in [coversName, backupsName])
          if (Directory(p.join(from.path, name)) case final d
              when d.existsSync())
            for (final f in d.listSync().whereType<File>())
              if (!f.path.endsWith('.tmp')) (name, f),
      ];
      var done = 0;
      onProgress?.call(done, files.length);
      for (final (name, f) in files) {
        final to = File(p.join(target.path, name, p.basename(f.path)));
        if (!_sameSize(f, to)) {
          await to.parent.create(recursive: true);
          if (!to.existsSync()) created.add(to);
          await f.copy(to.path);
        }
        onProgress?.call(++done, files.length);
      }
      // La base va al final, para que lleve hasta el último cambio.
      final file = dbFile(target);
      created.add(file);
      db.backupTo(file.path);
      copy = AppDatabase.openAt(file.path);
      if (!copy.matches(db)) {
        throw StorageException('La copia de la base no quedó bien.');
      }
      use(target);
      return copy;
    } catch (e) {
      copy?.close();
      for (final f in created) {
        _tryDelete(f);
      }
      for (final name in [coversName, backupsName]) {
        _tryDelete(Directory(p.join(target.path, name)));
      }
      _tryDelete(target);
      if (e is StorageException) rethrow;
      throw StorageException(
        e is FileSystemException
            ? 'No se pudo copiar (${e.osError?.message ?? e.message}).'
            : 'No se pudo copiar: $e',
      );
    }
  }

  /// Borra de [old] lo que ya está en la ubicación actual. Solo toca archivos
  /// de GameShelf. Devuelve false si algo no se pudo borrar.
  bool removeOld(Directory old) {
    if (p.equals(old.path, current.path) || !hasData(current)) return false;
    // Si la base no se deja borrar (otra ventana la tiene abierta), no se
    // toca lo demás.
    if (!_tryDelete(dbFile(old))) return false;
    var ok = true;
    final backups = Directory(p.join(old.path, backupsName));
    if (backups.existsSync()) {
      for (final f in backups.listSync().whereType<File>()) {
        final moved = File(
          p.join(current.path, backupsName, p.basename(f.path)),
        );
        ok = _sameSize(f, moved) && _tryDelete(f) && ok;
      }
      ok = _tryDelete(backups) && ok;
    }
    final oldCovers = covers(old);
    if (oldCovers.existsSync()) {
      for (final f in oldCovers.listSync().whereType<File>()) {
        ok = _tryDelete(f) && ok;
      }
      ok = _tryDelete(oldCovers) && ok;
    }
    // La carpeta solo se borra si quedó vacía.
    if (!p.equals(old.path, home.path)) _tryDelete(old);
    return ok;
  }

  static bool _sameSize(File a, File b) =>
      b.existsSync() && a.lengthSync() == b.lengthSync();

  /// Sin `recursive`: una carpeta con algo dentro no se borra.
  static bool _tryDelete(FileSystemEntity e) {
    try {
      if (e.existsSync()) e.deleteSync();
      return true;
    } catch (_) {
      return false;
    }
  }
}
