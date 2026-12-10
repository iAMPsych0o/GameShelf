import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../app.dart';
import '../app_scope.dart';
import '../db/app_database.dart';
import '../services/catalog_download.dart';
import '../services/library_covers.dart';
import '../services/storage_location.dart';
import '../widgets/game_widgets.dart';

/// Ajustes: dónde se guardan los datos, y moverlos a otra carpeta.
class StorageTile extends StatelessWidget {
  const StorageTile({super.key, required this.storage});

  final StorageLocation storage;

  Future<void> _pick(BuildContext context) async {
    final picked = await FilePicker.pickDirectory(
      dialogTitle: 'Carpeta para los datos de GameShelf',
    );
    if (picked != null && context.mounted) {
      await moveStorage(
        context,
        storage,
        storage.targetFor(Directory(picked.toFilePath())),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.folder_outlined),
        title: const Text('Carpeta de datos'),
        subtitle: Text(storage.current.path),
        trailing: const Text('Cambiar'),
        onTap: () => _pick(context),
      ),
      if (!storage.isDefault)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.settings_backup_restore),
          title: const Text('Volver a la carpeta original'),
          subtitle: Text(storage.home.path),
          onTap: () => moveStorage(context, storage, storage.home),
        ),
    ],
  );
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: SizedBox(width: 440, child: Text(text)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Mueve los datos a [target], o usa los que ya haya ahí; siempre pregunta.
Future<void> moveStorage(
  BuildContext context,
  StorageLocation storage,
  Directory target,
) async {
  final db = AppScope.of(context).db;
  final old = storage.current;
  if (p.equals(old.path, target.path)) {
    showSnack(context, 'Los datos ya están en esa carpeta.');
    return;
  }
  if (CatalogDownloader.instance.running) {
    showSnack(context, 'Pausa la descarga del catálogo antes de mover.');
    return;
  }

  if (LibraryCovers.instance.running) {
    showSnack(context, 'Detén la descarga de portadas antes de mover.');
    return;
  }

  if (StorageLocation.hasData(target)) {
    final ok = await _confirm(
      context,
      title: 'Esa carpeta ya tiene datos',
      text:
          '${target.path}\n\n¿Usar los datos que están ahí? Los de ahora no '
          'se mezclan ni se borran: se quedan en\n${old.path}',
      action: 'Usar esos datos',
    );
    if (!ok || !context.mounted) return;
    final AppDatabase other;
    try {
      other = AppDatabase.openAt(StorageLocation.dbFile(target).path);
      storage.use(target);
    } catch (e) {
      showSnack(context, 'No se pudieron abrir: $e');
      return;
    }
    await _switch(db, other, 'Usando los datos de ${target.path}');
    return;
  }

  final ok = await _confirm(
    context,
    title: '¿Mover los datos?',
    text:
        'Se mueven tus juegos, el catálogo, las portadas y los respaldos a\n'
        '${target.path}\n\nPrimero se copia y se comprueba; después se borra '
        'de la carpeta actual.\n\nEvita carpetas de la nube (OneDrive, Google '
        'Drive): pueden dañar la base. Para usarla en dos equipos está '
        'Sincronizar.',
    action: 'Mover',
  );
  if (!ok || !context.mounted) return;

  final progress = ValueNotifier((0, 0));
  final navigator = Navigator.of(context, rootNavigator: true);
  // Sin botones: nada debe cambiar mientras se copia.
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('Moviendo los datos…'),
        content: ValueListenableBuilder(
          valueListenable: progress,
          builder: (_, value, _) {
            final (done, total) = value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: total == 0 ? null : done / total,
                ),
                const SizedBox(height: 8),
                Text('$done de $total archivos. No cierres la app.'),
              ],
            );
          },
        ),
      ),
    ),
  );
  final AppDatabase moved;
  try {
    moved = await storage.copyTo(
      db,
      target,
      onProgress: (done, total) => progress.value = (done, total),
    );
  } on StorageException catch (e) {
    navigator.pop();
    if (context.mounted) {
      showSnack(context, '${e.message} Tus datos siguen donde estaban.');
    }
    return;
  }
  await _switch(
    db,
    moved,
    'Datos movidos a ${target.path}',
    cleanUp: () => storage.removeOld(old)
        ? null
        : 'Tus datos ya están en ${target.path}, pero quedaron archivos en '
              '${old.path}. ¿Hay otra ventana de GameShelf abierta?',
  );
}

/// Cambia la app a la base [next] y cierra [old] cuando ya nadie la usa.
/// [cleanUp] devuelve un aviso si algo quedó pendiente.
Future<void> _switch(
  AppDatabase old,
  AppDatabase next,
  String notice, {
  String? Function()? cleanUp,
}) async {
  final message = ValueNotifier<String?>(null);
  showApp(next, notice: message);
  await WidgetsBinding.instance.endOfFrame;
  old.close();
  message.value = cleanUp?.call() ?? notice;
}
