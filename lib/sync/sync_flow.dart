import '../db/app_database.dart';
import 'sync_merge.dart';
import 'sync_service.dart';

/// Lo que cada dispositivo hace con sus datos al sincronizar; la pantalla solo
/// muestra el avance.
///
/// 1. El que envía manda todos sus renglones.
/// 2. El que recibe combina, guarda lo que ganó del otro lado y deja lista la
///    respuesta: los renglones suyos que el otro no tiene o tiene más viejos.
/// 3. El que envía guarda esa respuesta y avisa que terminó.
///
/// En modo "Enviar" el que recibe se queda con una copia exacta de los
/// datos del que envía y no responde nada.
///
/// Combinar es idempotente: si algo se interrumpe a medias, basta con volver
/// a sincronizar. Antes de guardar, cada lado hace un respaldo automático.

/// Cuántos renglones de cada tipo se recibieron.
class SyncSummary {
  SyncSummary(Rows rows)
    : counts = {
        for (final e in rows.entries)
          if (e.value.isNotEmpty) e.key: e.value.length,
      };

  final Map<String, int> counts;

  int get total => counts.values.fold(0, (a, b) => a + b);

  static const _labels = {'games': 'juegos'};

  String describe() {
    if (total == 0) return 'Nada nuevo';
    return [
      for (final e in counts.entries) '${e.value} ${_labels[e.key] ?? e.key}',
    ].join(', ');
  }
}

/// Lo que manda el que envía. Con [replace] el otro se queda con una copia
/// exacta de estos datos; sin él, se combinan.
Map<String, Object?> sendPayload(AppDatabase db, {bool replace = false}) => {
  'mode': replace ? 'replace' : 'merge',
  'rows': db.exportRows(),
};

Rows _rows(Object? raw) => {
  for (final e in (raw as Map? ?? const {}).entries)
    '${e.key}': [
      for (final r in e.value as List) (r as Map).cast<String, Object?>(),
    ],
};

/// Resultado del lado que recibe.
class ReceiveOutcome {
  ReceiveOutcome(this.received, this.sent, {this.replaced = false});

  /// Los datos de aquí se reemplazaron por los del otro.
  final bool replaced;

  /// Lo que llegó y se guardó aquí.
  final SyncSummary received;

  /// Lo que se le devolvió al otro.
  final SyncSummary sent;
}

/// El que recibe combina, guarda y publica la respuesta.
Future<ReceiveOutcome> receiveAndMerge(
  AppDatabase db,
  SyncReceiver receiver,
  ReceivedSync got,
) async {
  final theirs = _rows(got.data['rows']);
  if (got.data['mode'] == 'replace') {
    db.autoBackup();
    db.replaceRows(theirs);
    db.setSetting('last_sync_at', DateTime.now().toUtc().toIso8601String());
    await receiver.publishResult({'rows': const {}, 'taken': const {}});
    return ReceiveOutcome(
      SyncSummary(theirs),
      SyncSummary(const {}),
      replaced: true,
    );
  }
  final result = mergeRows(db.exportRows(), theirs);
  if (result.hereCount > 0) {
    db.autoBackup();
    db.applyRows(result.toHere);
  }
  db.setSetting('last_sync_at', DateTime.now().toUtc().toIso8601String());
  await receiver.publishResult({
    'rows': result.toThere,
    'taken': SyncSummary(result.toHere).counts,
  });
  return ReceiveOutcome(
    SyncSummary(result.toHere),
    SyncSummary(result.toThere),
  );
}

/// El que envía guarda la respuesta del otro. Devuelve lo recibido y lo que
/// el otro tomó de aquí.
({SyncSummary received, String taken}) applyReply(
  AppDatabase db,
  Map<String, Object?> reply,
) {
  final rows = _rows(reply['rows']);
  final summary = SyncSummary(rows);
  if (summary.total > 0) {
    db.autoBackup();
    db.applyRows(rows);
  }
  db.setSetting('last_sync_at', DateTime.now().toUtc().toIso8601String());
  final taken = SyncSummary({
    for (final e in (reply['taken'] as Map? ?? const {}).entries)
      '${e.key}': List.filled((e.value as num).toInt(), const {}),
  });
  return (received: summary, taken: taken.describe());
}
