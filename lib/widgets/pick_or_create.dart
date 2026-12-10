import 'package:flutter/material.dart';

import '../db/app_database.dart';

/// Lista con buscador para elegir un nombre; si lo escrito no existe, ofrece
/// usarlo con [createLabel]. Devuelve null si se canceló.
Future<String?> pickOrCreate(
  BuildContext context, {
  required String title,
  required String hint,
  required List<String> options,
  required String Function(String text) createLabel,
}) => showDialog<String>(
  context: context,
  builder: (_) => _PickOrCreate(
    title: title,
    hint: hint,
    options: options,
    createLabel: createLabel,
  ),
);

class _PickOrCreate extends StatefulWidget {
  const _PickOrCreate({
    required this.title,
    required this.hint,
    required this.options,
    required this.createLabel,
  });

  final String title;
  final String hint;
  final List<String> options;
  final String Function(String text) createLabel;

  @override
  State<_PickOrCreate> createState() => _PickOrCreateState();
}

class _PickOrCreateState extends State<_PickOrCreate> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final text = _query.trim();
    final key = text.isEmpty ? '' : nameKey(text);
    final shown = [
      for (final o in widget.options)
        if (nameKey(o).contains(key)) o,
    ];
    // Solo se ofrece crear uno si no existe ya con ese nombre.
    final isNew =
        text.isNotEmpty && !widget.options.any((o) => nameKey(o) == key);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: widget.hint,
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  for (final o in shown)
                    ListTile(
                      title: Text(o),
                      onTap: () => Navigator.pop(context, o),
                    ),
                  if (isNew)
                    ListTile(
                      leading: const Icon(Icons.add),
                      title: Text(widget.createLabel(text)),
                      onTap: () => Navigator.pop(context, text),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}
