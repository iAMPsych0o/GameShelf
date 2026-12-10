import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../services/storage_location.dart';
import '../widgets/game_widgets.dart';

/// Los datos se movieron a una carpeta que ahora no se encuentra.
class StorageMissingScreen extends StatelessWidget {
  const StorageMissingScreen({super.key, required this.storage, this.error});

  final StorageLocation storage;

  /// Si la carpeta está pero la base no se pudo abrir.
  final Object? error;

  Future<void> _find(BuildContext context) async {
    final picked = await FilePicker.pickDirectory(
      dialogTitle: 'Carpeta con los datos de GameShelf',
    );
    if (picked == null) return;
    final dir = storage.targetFor(Directory(picked.toFilePath()));
    if (!StorageLocation.hasData(dir)) {
      if (context.mounted) {
        showSnack(context, 'En esa carpeta no hay datos de GameShelf.');
      }
      return;
    }
    storage.use(dir);
    await startApp();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              const Icon(Icons.folder_off_outlined, size: 56),
              const SizedBox(height: 16),
              Text(
                error == null
                    ? 'No encuentro tus datos'
                    : 'No pude abrir tus datos',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text(
                'Están guardados en:\n${storage.current.path}\n\n'
                '${error ?? 'Si es un disco externo o una memoria, conéctalo '
                        'y pulsa Reintentar.'}',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
                onPressed: startApp,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.folder_open),
                label: const Text('Buscar la carpeta'),
                onPressed: () => _find(context),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  storage.use(storage.home);
                  startApp();
                },
                child: const Text('Empezar de nuevo en la carpeta original'),
              ),
              Text(
                'Empezar de nuevo no borra nada: cuando tengas la otra '
                'carpeta, elígela en Ajustes → Carpeta de datos.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
