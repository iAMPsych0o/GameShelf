import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../sync/sync_flow.dart';
import '../sync/sync_service.dart';

/// Sincronizar con otro dispositivo de la misma red Wi-Fi, igual que en
/// ComicShelf: uno recibe (muestra un PIN) y el otro escribe el PIN y elige
/// enviar (el otro queda con una copia de sus datos) o combinar (los dos
/// juntan lo de ambos).
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

enum _Mode { choose, receive, send, merge }

class _SyncScreenState extends State<SyncScreen> {
  _Mode _mode = _Mode.choose;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sincronizar'),
        leading: _mode == _Mode.choose
            ? null
            : BackButton(onPressed: () => setState(() => _mode = _Mode.choose)),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: switch (_mode) {
            _Mode.choose => _Choose(onPick: (m) => setState(() => _mode = m)),
            _Mode.receive => const _ReceivePanel(),
            _Mode.send => const _SendPanel(replace: true),
            _Mode.merge => const _SendPanel(replace: false),
          },
        ),
      ),
    );
  }
}

class _Choose extends StatelessWidget {
  const _Choose({required this.onPick});

  final ValueChanged<_Mode> onPick;

  @override
  Widget build(BuildContext context) {
    final db = AppScope.of(context).db;
    final last = db.getSetting('last_sync_at');
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Conecta los dos dispositivos a la misma red Wi-Fi. En uno elige '
          '"Recibir" y en el otro "Enviar" o "Combinar".',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Text(
          last == null
              ? 'Todavía no has sincronizado.'
              : 'Última sincronización: '
                    '${DateFormat('d MMM yyyy, HH:mm', 'es').format(DateTime.parse(last).toLocal())}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        _DeviceName(),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.download),
            title: const Text('Recibir'),
            subtitle: const Text(
              'Este dispositivo muestra un PIN y espera al otro.',
            ),
            onTap: () => onPick(_Mode.receive),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.upload),
            title: const Text('Enviar'),
            subtitle: const Text(
              'El otro dispositivo queda con una copia exacta de los datos de '
              'este. Lo que solo tenga el otro se pierde (antes guarda un '
              'respaldo).',
            ),
            onTap: () => onPick(_Mode.send),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.sync),
            title: const Text('Combinar'),
            subtitle: const Text(
              'Se juntan los datos de los dos; si algo cambió en ambos, se '
              'queda lo más reciente.',
            ),
            onTap: () => onPick(_Mode.merge),
          ),
        ),
      ],
    );
  }
}

class _DeviceName extends StatefulWidget {
  @override
  State<_DeviceName> createState() => _DeviceNameState();
}

class _DeviceNameState extends State<_DeviceName> {
  TextEditingController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c ??= TextEditingController(text: AppScope.of(context).db.deviceName);
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _c,
    decoration: const InputDecoration(
      labelText: 'Nombre de este dispositivo',
      helperText: 'Así lo verá el otro dispositivo.',
    ),
    onChanged: (v) {
      if (v.trim().isNotEmpty) AppScope.of(context).db.deviceName = v;
    },
  );
}

// ------------------------------------------------------------------ recibir

class _ReceivePanel extends StatefulWidget {
  const _ReceivePanel();

  @override
  State<_ReceivePanel> createState() => _ReceivePanelState();
}

class _ReceivePanelState extends State<_ReceivePanel> {
  SyncReceiver? _receiver;
  List<String> _addresses = const [];
  String? _status;
  String? _error;
  ReceiveOutcome? _done;
  String _from = '';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final db = AppScope.of(context).db;
    final receiver = SyncReceiver(deviceName: db.deviceName);
    try {
      await receiver.start();
    } catch (e) {
      setState(() => _error = 'No se pudo abrir la conexión: $e');
      return;
    }
    if (!mounted) {
      await receiver.stop();
      return;
    }
    final addresses = await localAddresses();
    setState(() {
      _receiver = receiver;
      _addresses = addresses;
    });
    try {
      final got = await receiver.received;
      receiver.stopAnnouncing();
      _from = got.from;
      setState(
        () => _status = got.data['mode'] == 'replace'
            ? 'Guardando los datos de ${got.from}…'
            : 'Combinando datos de ${got.from}…',
      );
      final outcome = await receiveAndMerge(db, receiver, got);
      setState(() => _status = 'Esperando a que ${got.from} termine…');
      // El otro confirma cuando guardó su parte; si no llega, igual queda
      // todo bien de este lado (se puede volver a sincronizar).
      await receiver.acknowledged
          .timeout(const Duration(minutes: 2))
          .catchError((_) => false);
      if (mounted) setState(() => _done = outcome);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      // Se da un momento para que el otro lea la respuesta.
      Future.delayed(const Duration(seconds: 2), receiver.stop);
    }
  }

  @override
  void dispose() {
    if (_done == null) _receiver?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_error != null) return _Message(icon: Icons.error, text: _error!);
    if (_done != null && _done!.replaced) {
      return _Message(
        icon: Icons.check_circle,
        text:
            'Listo: este dispositivo ahora tiene los mismos datos que '
            '$_from.\n\n'
            'Recibido: ${_done!.received.describe()}.\n'
            'Antes se guardó un respaldo (Más → Respaldos).',
      );
    }
    if (_done != null) {
      return _Message(
        icon: Icons.check_circle,
        text:
            'Sincronización terminada.\n\n'
            'Recibido: ${_done!.received.describe()}.\n'
            'Enviado: ${_done!.sent.describe()}.',
      );
    }
    final receiver = _receiver;
    if (receiver == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_status != null) {
      return _Message(icon: Icons.sync, text: _status!, busy: true);
    }
    final pin = receiver.pin;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'En el otro dispositivo elige "Enviar" o "Combinar" y escribe '
          'este PIN:',
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            '${pin.substring(0, 3)} ${pin.substring(3)}',
            style: theme.textTheme.displayMedium?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 6,
              color: theme.colorScheme.secondary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        const LinearProgressIndicator(),
        const SizedBox(height: 16),
        Text(
          'Este dispositivo aparece como "${receiver.deviceName}". Si el otro '
          'no lo encuentra, escribe allá una de estas direcciones:',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        for (final a in _addresses)
          SelectableText(
            '$a:${receiver.port}',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 16),
          ),
        if (Platform.isWindows) ...[
          const SizedBox(height: 16),
          Text(
            'Si Windows pregunta por el firewall, permite el acceso en redes '
            'privadas.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

// -------------------------------------------------------------------- enviar

class _SendPanel extends StatefulWidget {
  const _SendPanel({required this.replace});

  /// "Enviar": el otro queda con una copia de estos datos. Si no, combinar.
  final bool replace;

  @override
  State<_SendPanel> createState() => _SendPanelState();
}

class _SendPanelState extends State<_SendPanel> {
  SyncSender? _sender;
  StreamSubscription<SyncPeer>? _discovery;
  final _peers = <SyncPeer>[];
  SyncPeer? _selected;
  final _pin = TextEditingController();
  final _manual = TextEditingController();
  String? _status;
  String? _error;
  String? _done;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _startDiscovery();
  }

  void _startDiscovery() {
    final db = AppScope.of(context).db;
    _sender = SyncSender(deviceName: db.deviceName);
    _discovery = _sender!.discover().listen(
      (peer) => setState(() => _peers.add(peer)),
      onError: (_) {}, // sin descubrimiento queda la dirección manual
    );
  }

  @override
  void dispose() {
    _discovery?.cancel();
    _sender?.close();
    _pin.dispose();
    _manual.dispose();
    super.dispose();
  }

  Future<void> _findManual() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final peer = await _sender!.peerAt(_manual.text);
      setState(() {
        if (!_peers.any((p) => p.address == peer.address)) _peers.add(peer);
        _selected = peer;
      });
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final peer = _selected;
    if (peer == null) return;
    final db = AppScope.of(context).db;
    if (widget.replace) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('¿Reemplazar los datos de ${peer.name}?'),
          content: Text(
            '${peer.name} quedará con una copia exacta de los datos de este '
            'dispositivo. Lo que solo tenga ${peer.name} se pierde; antes de '
            'reemplazar guarda un respaldo automático.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reemplazar'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _status = 'Enviando a ${peer.name}…';
    });
    try {
      await _sender!.sendForMerge(
        peer,
        _pin.text,
        sendPayload(db, replace: widget.replace),
      );
      setState(() => _status = 'Esperando la respuesta de ${peer.name}…');
      final reply = await _sender!.waitResult(peer);
      final r = applyReply(db, reply);
      await _sender!.acknowledge(peer, ok: true);
      setState(
        () => _done = widget.replace
            ? 'Listo: ${peer.name} ahora tiene los mismos datos que este '
                  'dispositivo.'
            : 'Sincronización terminada con ${peer.name}.\n\n'
                  'Recibido: ${r.received.describe()}.\n'
                  'Enviado: ${r.taken}.',
      );
    } catch (e) {
      setState(() {
        _error = '$e';
        _status = null;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_done != null) return _Message(icon: Icons.check_circle, text: _done!);
    if (_status != null && _busy) {
      return _Message(icon: Icons.sync, text: _status!, busy: true);
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Dispositivos esperando en la red:'),
        const SizedBox(height: 8),
        if (_peers.isEmpty)
          const ListTile(
            leading: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            title: Text('Buscando… (en el otro elige "Recibir")'),
          ),
        for (final p in _peers)
          Card(
            color: p == _selected ? theme.colorScheme.primaryContainer : null,
            child: ListTile(
              leading: const Icon(Icons.devices),
              title: Text(p.name),
              subtitle: Text(p.address),
              trailing: p == _selected ? const Icon(Icons.check) : null,
              onTap: () => setState(() => _selected = p),
            ),
          ),
        const SizedBox(height: 8),
        ExpansionTile(
          title: const Text('¿No aparece? Escribe su dirección'),
          tilePadding: EdgeInsets.zero,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _manual,
                    decoration: const InputDecoration(
                      hintText: '192.168.1.20:5000',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _busy ? null : _findManual,
                  child: const Text('Buscar'),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
        if (_selected != null) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _pin,
            keyboardType: TextInputType.number,
            maxLength: 7,
            decoration: InputDecoration(
              labelText: 'PIN que muestra ${_selected!.name}',
            ),
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: Icon(widget.replace ? Icons.upload : Icons.sync),
            label: Text(widget.replace ? 'Enviar' : 'Combinar'),
            onPressed: _busy ? null : _send,
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.busy = false});

  final IconData icon;
  final String text;
  final bool busy;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (busy)
          const CircularProgressIndicator()
        else
          Icon(icon, size: 56, color: Theme.of(context).colorScheme.secondary),
        const SizedBox(height: 16),
        Text(text, textAlign: TextAlign.center),
        if (!busy) ...[
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Listo'),
          ),
        ],
      ],
    ),
  );
}
