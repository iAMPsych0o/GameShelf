import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../services/backups.dart';
import '../theme.dart' show statusGood, statusWarning;

String _size(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).round()} KB'
    : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

/// Respaldos: uno automático al día, manuales, exportar e importar.
class BackupsScreen extends StatefulWidget {
  const BackupsScreen({super.key});

  @override
  State<BackupsScreen> createState() => _BackupsScreenState();
}

class _BackupsScreenState extends State<BackupsScreen> {
  bool _busy = false;

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) _snack('No se pudo: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(String path, String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Restaurar este respaldo?'),
        content: Text(
          'Todo lo de GameShelf en este dispositivo vuelve a como estaba el '
          '$label. Antes guardo una copia de lo actual por si te arrepientes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final db = AppScope.of(context).db;
    await _run(() async {
      await Backups.restore(db, path);
      if (mounted) _snack('Listo: se restauró el respaldo del $label.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final db = AppScope.of(context).db;
    final theme = Theme.of(context);
    final fmt = DateFormat("d MMM yyyy, HH:mm", 'es');
    final list = Backups.list(db);
    final lastDaily = list.where((b) => b.kind == 'diario').firstOrNull;
    final today = DateTime.now();
    final fresh =
        lastDaily != null && today.difference(lastDaily.date).inHours < 48;

    return Scaffold(
      appBar: AppBar(title: const Text('Respaldos')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_busy) const LinearProgressIndicator(),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              fresh ? Icons.verified_user : Icons.warning_amber,
                              color: fresh ? statusGood : statusWarning,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                lastDaily == null
                                    ? 'Aún no hay respaldo diario'
                                    : 'Último respaldo diario: '
                                          '${fmt.format(lastDaily.date)}',
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'GameShelf guarda una copia completa cada día que lo '
                          'abres y conserva las últimas ${Backups.keepDaily}. '
                          'Las copias viven en este dispositivo: para '
                          'protegerte si se pierde o se daña, guarda una '
                          'copia en otro lado de vez en cuando.',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              icon: const Icon(Icons.backup_outlined),
                              label: const Text('Respaldar ahora'),
                              onPressed: () => _run(() async {
                                Backups.create(db);
                                _snack('Respaldo guardado.');
                              }),
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.save_alt),
                              label: const Text('Guardar copia en…'),
                              onPressed: () => _run(() async {
                                final path = Backups.create(db);
                                if (path == null) return;
                                final name =
                                    'loop_${DateFormat('yyyy-MM-dd').format(DateTime.now())}.db';
                                final uri = await FilePicker.saveFile(
                                  fileName: name,
                                  bytes: await File(path).readAsBytes(),
                                  dialogTitle: 'Guardar copia de GameShelf',
                                );
                                if (uri != null) _snack('Copia guardada.');
                              }),
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.file_open_outlined),
                              label: const Text('Restaurar desde archivo…'),
                              onPressed: () async {
                                final picked = await FilePicker.pickFiles(
                                  dialogTitle:
                                      'Elige una copia de GameShelf (.db)',
                                );
                                final path = picked.isEmpty
                                    ? null
                                    : picked.first.path;
                                if (path == null) return;
                                await _restore(path, 'archivo elegido');
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Copias guardadas', style: theme.textTheme.titleMedium),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('Todavía no hay copias.'),
                  ),
                for (final b in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(switch (b.kind) {
                      'diario' => Icons.today,
                      'manual' => Icons.touch_app_outlined,
                      'antes de sincronizar' => Icons.sync,
                      _ => Icons.restore,
                    }),
                    title: Text(fmt.format(b.date)),
                    subtitle: Text(
                      '${b.kind[0].toUpperCase()}${b.kind.substring(1)} · '
                      '${_size(b.bytes)}',
                    ),
                    trailing: TextButton(
                      onPressed: () => _restore(b.path, fmt.format(b.date)),
                      child: const Text('Restaurar'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
