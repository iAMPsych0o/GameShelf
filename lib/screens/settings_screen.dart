import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_scope.dart';
import '../services/cover_cache.dart';
import '../services/rawg.dart';
import '../services/storage_location.dart';
import '../theme.dart';
import '../widgets/game_widgets.dart';
import 'backups_screen.dart';
import 'download_screen.dart';
import 'library_covers_tile.dart';
import 'storage_tile.dart';
import 'sync_screen.dart';

/// Ajustes: API key de RAWG, catálogo descargado, respaldos y sincronizar.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  TextEditingController? _key;
  bool _testing = false;
  String? _result;
  bool _ok = false;
  ({int files, int bytes})? _covers;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _key ??= TextEditingController(text: AppScope.of(context).db.rawgKey);
    _loadUsage();
  }

  Future<void> _loadUsage() async {
    final u = await CoverCache.instance?.usage();
    if (mounted) setState(() => _covers = u);
  }

  @override
  void dispose() {
    _key?.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    final db = AppScope.of(context).db;
    final key = _key!.text.trim();
    db.rawgKey = key;
    if (key.isEmpty) {
      setState(() => _result = null);
      return;
    }
    setState(() {
      _testing = true;
      _result = null;
    });
    final client = RawgClient(key);
    try {
      await client.search('zelda');
      _ok = true;
      _result = 'API key guardada y funcionando.';
    } on RawgException catch (e) {
      _ok = false;
      _result = e.message;
    } finally {
      client.close();
      if (mounted) setState(() => _testing = false);
    }
  }

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final db = AppScope.of(context).db;
    final theme = Theme.of(context);
    final covers = _covers;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('RAWG', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text(
                'RAWG es la base de datos que se usa para buscar y descargar '
                'juegos. La API key es gratuita: crea una cuenta en rawg.io y '
                'cópiala de la página de la API.',
              ),
              TextButton.icon(
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Obtener API key en rawg.io/apidocs'),
                onPressed: () => launchUrl(
                  Uri.parse('https://rawg.io/apidocs'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _key,
                decoration: const InputDecoration(
                  labelText: 'API key de RAWG',
                  isDense: true,
                ),
                onSubmitted: (_) => _saveKey(),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton(
                    onPressed: _testing ? null : _saveKey,
                    child: const Text('Guardar y probar'),
                  ),
                  const SizedBox(width: 12),
                  if (_testing)
                    const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  if (_result != null)
                    Expanded(
                      child: Text(
                        _result!,
                        style: TextStyle(
                          color: _ok ? statusGood : theme.colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
              const Divider(height: 40),
              Text('Catálogo descargado', style: theme.textTheme.titleMedium),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.cloud_download_outlined),
                title: Text('${db.catalogCount()} juegos guardados'),
                subtitle: Text(
                  covers == null
                      ? 'Portadas…'
                      : '${covers.files} portadas · '
                            '${(covers.bytes / 1024 / 1024).toStringAsFixed(1)} MB',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(const DownloadScreen()),
              ),
              LibraryCoversTile(
                contentPadding: EdgeInsets.zero,
                onDone: _loadUsage,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.image_not_supported_outlined),
                title: const Text('Borrar portadas guardadas'),
                subtitle: const Text('Se vuelven a descargar al verlas'),
                onTap: () async {
                  await CoverCache.instance?.clear();
                  await _loadUsage();
                  if (context.mounted) showSnack(context, 'Portadas borradas');
                },
              ),
              const Divider(height: 40),
              Text('Tus datos', style: theme.textTheme.titleMedium),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.sync),
                title: const Text('Sincronizar con otro dispositivo'),
                subtitle: const Text('Por Wi-Fi, con PIN'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(const SyncScreen()),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.backup_outlined),
                title: const Text('Respaldos'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(const BackupsScreen()),
              ),
              // En Android las apps solo pueden usar su propia carpeta.
              if (StorageLocation.instance case final storage?
                  when !Platform.isAndroid)
                StorageTile(storage: storage),
              const SizedBox(height: 24),
              Text(
                'GameShelf 1.0 · Datos de juegos de RAWG.io',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
