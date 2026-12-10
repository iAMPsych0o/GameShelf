import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/library_covers.dart';

/// Descargar solo las portadas de Mis juegos (en Ajustes y en Descargar).
class LibraryCoversTile extends StatelessWidget {
  const LibraryCoversTile({super.key, this.contentPadding, this.onDone});

  final EdgeInsetsGeometry? contentPadding;

  /// Al terminar o detener la descarga.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: LibraryCovers.instance,
    builder: (context, _) {
      final covers = LibraryCovers.instance;
      if (covers.running) {
        return ListTile(
          contentPadding: contentPadding,
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('Descargando portadas de Mis juegos'),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${covers.done} de ${covers.total}'),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: covers.total == 0 ? null : covers.done / covers.total,
              ),
            ],
          ),
          trailing: TextButton(
            onPressed: covers.stopping ? null : covers.stop,
            child: Text(covers.stopping ? 'Deteniendo…' : 'Detener'),
          ),
        );
      }
      return DbListener(
        builder: (context) {
          final db = AppScope.of(context).db;
          final (:total, :missing) = LibraryCovers.status(db);
          final failed = covers.failed > 0 && missing.isNotEmpty
              ? '\n${covers.failed} no se pudieron bajar. Revisa tu conexión '
                    'y vuelve a intentar.'
              : '';
          return ListTile(
            contentPadding: contentPadding,
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Portadas de Mis juegos'),
            subtitle: Text(
              total == 0
                  ? 'Aún no tienes juegos con portada'
                  : missing.isEmpty
                  ? 'Las $total están guardadas: se ven sin internet'
                  : 'Faltan ${missing.length} de $total$failed',
            ),
            trailing: total > 0 && missing.isEmpty
                ? const Icon(Icons.check)
                : FilledButton.tonal(
                    onPressed: missing.isEmpty
                        ? null
                        : () async {
                            await covers.start(db);
                            onDone?.call();
                          },
                    child: const Text('Descargar'),
                  ),
          );
        },
      );
    },
  );
}
