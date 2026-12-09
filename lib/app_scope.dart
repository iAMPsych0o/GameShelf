import 'package:flutter/widgets.dart';

import 'db/app_database.dart';

/// Da acceso a la base de datos desde cualquier pantalla.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.db, required super.child});

  final AppDatabase db;

  /// La base nunca se reemplaza, así que no hace falta registrar dependencias
  /// (y así se puede usar desde callbacks y diálogos).
  static AppScope of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) => db != oldWidget.db;
}

/// Reconstruye [builder] cada vez que la base avisa de un cambio.
class DbListener extends StatefulWidget {
  const DbListener({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  State<DbListener> createState() => _DbListenerState();
}

class _DbListenerState extends State<DbListener> {
  Stream<void>? _stream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stream ??= AppScope.of(context).db.changes;
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: _stream,
    builder: (context, _) => widget.builder(context),
  );
}
