import 'dart:convert';

/// Combinación genérica de los datos de dos dispositivos.
///
/// Todas las tablas que se sincronizan tienen las mismas tres columnas:
/// - `uid`: identificador único, igual en los dos dispositivos.
/// - `updated_at`: fecha UTC de la última modificación (ISO-8601 con
///   milisegundos, así que se puede comparar como texto).
/// - `deleted`: 1 si el renglón se borró. Los borrados se conservan como
///   "lápidas" para que el otro dispositivo también lo borre.
///
/// Gana el renglón modificado más recientemente; un empate se decide por el
/// contenido, así los dos dispositivos llegan siempre al mismo resultado. A
/// diferencia de ComicShelf no hace falta guardar una copia base: con las
/// lápidas y las fechas basta, y combinar dos veces da lo mismo que una.
typedef Rows = Map<String, List<Map<String, Object?>>>;

class MergeResult {
  MergeResult(this.toHere, this.toThere);

  /// Renglones del otro dispositivo que ganan y hay que guardar aquí.
  final Rows toHere;

  /// Renglones de aquí que el otro dispositivo no tiene o tiene más viejos.
  final Rows toThere;

  int get hereCount => _count(toHere);
  int get thereCount => _count(toThere);

  static int _count(Rows r) => r.values.fold(0, (n, l) => n + l.length);
}

/// Compara dos renglones con el mismo uid. Positivo si gana [a].
int compareRows(Map<String, Object?> a, Map<String, Object?> b) {
  final byDate = (a['updated_at'] as String).compareTo(
    b['updated_at'] as String,
  );
  if (byDate != 0) return byDate;
  return _canonical(a).compareTo(_canonical(b));
}

String _canonical(Map<String, Object?> row) {
  final keys = row.keys.toList()..sort();
  return jsonEncode([
    for (final k in keys) [k, row[k]],
  ]);
}

MergeResult mergeRows(Rows mine, Rows theirs) {
  final toHere = <String, List<Map<String, Object?>>>{};
  final toThere = <String, List<Map<String, Object?>>>{};
  for (final table in {...mine.keys, ...theirs.keys}) {
    final here = {for (final r in mine[table] ?? const []) r['uid']: r};
    final there = {for (final r in theirs[table] ?? const []) r['uid']: r};
    final h = toHere[table] = [];
    final t = toThere[table] = [];
    for (final uid in {...here.keys, ...there.keys}) {
      final a = here[uid];
      final b = there[uid];
      if (a == null) {
        h.add(b!);
      } else if (b == null) {
        t.add(a);
      } else {
        final c = compareRows(a, b);
        if (c > 0) t.add(a);
        if (c < 0) h.add(b);
      }
    }
  }
  return MergeResult(toHere, toThere);
}
