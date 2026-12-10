import 'package:flutter/material.dart';

import '../app_scope.dart';
import 'pick_or_create.dart';

/// Elegir una o varias consolas tocándolas: las sugeridas a la vista y
/// "Otra…" con la lista completa. Tocar una elegida la quita.
class PlatformPicker extends StatelessWidget {
  const PlatformPicker({
    super.key,
    required this.values,
    required this.suggested,
    required this.onChanged,
  });

  final List<String> values;
  final List<String> suggested;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final p in {...suggested, ...values})
        FilterChip(
          label: Text(p),
          visualDensity: VisualDensity.compact,
          selected: values.contains(p),
          onSelected: (on) => onChanged([
            for (final v in values)
              if (v != p) v,
            if (on) p,
          ]),
        ),
      ActionChip(
        avatar: const Icon(Icons.search, size: 16),
        label: Text(suggested.isEmpty && values.isEmpty ? 'Elegir…' : 'Otra…'),
        visualDensity: VisualDensity.compact,
        onPressed: () async {
          final db = AppScope.of(context).db;
          final picked = await pickOrCreate(
            context,
            title: 'Elegir consola',
            hint: 'Buscar consola',
            // Primero las que ya usas o descargaste, luego todas las de RAWG.
            options: {
              ...db.platformNames(),
              for (final p in db.platforms()) p.name,
            }.toList(),
            createLabel: (t) => 'Usar "$t"',
          );
          if (picked != null) onChanged({...values, picked}.toList());
        },
      ),
    ],
  );
}

/// Elegir la saga de un juego, o crearla ahí mismo. Trabaja con el nombre:
/// la saga nueva se crea hasta que se guarda.
class SagaPicker extends StatelessWidget {
  const SagaPicker({super.key, required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final db = AppScope.of(context).db;
    final picked = await pickOrCreate(
      context,
      title: 'Elegir saga',
      hint: 'Buscar o escribir una nueva',
      options: [for (final s in db.sagas()) s.name],
      createLabel: (t) => 'Crear saga "$t"',
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) => value == null
      ? ActionChip(
          avatar: const Icon(Icons.collections_bookmark_outlined, size: 16),
          label: const Text('Elegir o crear saga…'),
          visualDensity: VisualDensity.compact,
          onPressed: () => _pick(context),
        )
      : InputChip(
          avatar: const Icon(Icons.collections_bookmark, size: 16),
          label: Text(value!),
          visualDensity: VisualDensity.compact,
          onPressed: () => _pick(context),
          deleteButtonTooltipMessage: 'Quitar saga',
          onDeleted: () => onChanged(null),
        );
}
