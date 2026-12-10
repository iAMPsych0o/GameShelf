import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/cover_cache.dart';
import '../theme.dart';

/// Portada guardada en el dispositivo; si falta, se descarga una vez.
class CoverImage extends StatefulWidget {
  const CoverImage(this.url, {super.key, this.fit = BoxFit.cover});

  final String? url;
  final BoxFit fit;

  @override
  State<CoverImage> createState() => _CoverImageState();
}

class _CoverImageState extends State<CoverImage> {
  File? _file;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CoverImage old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _load();
  }

  void _load() {
    final url = widget.url;
    final cache = CoverCache.instance;
    _file = url == null ? null : cache?.cached(url);
    if (url == null || cache == null || _file != null) return;
    _loading = true;
    cache.get(url).then((f) {
      if (!mounted || widget.url != url) return;
      setState(() {
        _file = f;
        _loading = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    if (f != null) {
      return Image.file(
        f,
        fit: widget.fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => const _NoCover(),
      );
    }
    return _NoCover(loading: _loading);
  }
}

class _NoCover extends StatelessWidget {
  const _NoCover({this.loading = false});
  final bool loading;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Center(
      child: loading
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              Icons.sports_esports_outlined,
              size: 32,
              color: Theme.of(context).colorScheme.outline,
            ),
    ),
  );
}

/// Insignia pequeña sobre una portada.
class Badge100 extends StatelessWidget {
  const Badge100({super.key, this.small = false});
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: small ? 5 : 7,
      vertical: small ? 1 : 3,
    ),
    decoration: BoxDecoration(
      color: gold,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      '100%',
      style: TextStyle(
        color: Colors.black,
        fontWeight: FontWeight.w800,
        fontSize: small ? 10 : 12,
      ),
    ),
  );
}

/// Tarjeta con portada para las cuadrículas.
class CoverCard extends StatelessWidget {
  const CoverCard({
    super.key,
    required this.title,
    required this.coverUrl,
    this.subtitle,
    this.onTap,
    this.onLongPress,
    this.selected = false,
    this.topLeft,
    this.topRight,
  });

  final String title;
  final String? coverUrl;
  final String? subtitle;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Resalta la tarjeta (al elegir varias).
  final bool selected;
  final Widget? topLeft;
  final Widget? topRight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      color: selected ? theme.colorScheme.primaryContainer : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: selected
            ? BorderSide(color: theme.colorScheme.primary, width: 3)
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CoverImage(coverUrl),
                  if (topLeft != null)
                    Positioned(left: 6, top: 6, child: topLeft!),
                  if (topRight != null)
                    Positioned(right: 6, top: 6, child: topRight!),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cuadrícula de portadas que se adapta al ancho.
SliverGridDelegate coverGrid() =>
    const SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 230,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.92,
    );

/// Portada pequeña para las listas.
class CoverThumb extends StatelessWidget {
  const CoverThumb(this.url, {super.key, this.width = 72});
  final String? url;
  final double width;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: SizedBox(
      width: width,
      height: width * 10 / 16,
      child: CoverImage(url),
    ),
  );
}

IconData formatIcon(GameFormat f) => switch (f) {
  GameFormat.digital => Icons.cloud_outlined,
  GameFormat.physical => Icons.album_outlined,
  GameFormat.emulated => Icons.memory,
};

Color statusColor(GameStatus s, ColorScheme c) => switch (s) {
  GameStatus.playing => c.primary,
  GameStatus.backlog => c.outline,
  GameStatus.done => statusGood,
  GameStatus.dropped => c.error,
  GameStatus.owned => c.onSurfaceVariant,
};

IconData statusIcon(GameStatus s) => switch (s) {
  GameStatus.playing => Icons.sports_esports,
  GameStatus.backlog => Icons.hourglass_empty,
  GameStatus.done => Icons.check_circle_outline,
  GameStatus.dropped => Icons.block,
  GameStatus.owned => Icons.inventory_2_outlined,
};

/// Etiqueta de estado sobre la portada.
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});
  final GameStatus status;

  @override
  Widget build(BuildContext context) {
    final c = statusColor(status, Theme.of(context).colorScheme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcon(status), size: 12, color: c),
          const SizedBox(width: 3),
          Text(
            status.label,
            style: const TextStyle(fontSize: 11, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// "12 mar 2025" a partir de "2025-03-12".
String formatDay(String? day) {
  if (day == null) return '';
  final d = DateTime.tryParse(day);
  return d == null ? day : DateFormat('d MMM yyyy', 'es').format(d);
}

/// Mensaje para listas vacías.
class EmptyHint extends StatelessWidget {
  const EmptyHint({
    super.key,
    required this.icon,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

void showSnack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Barra del modo selección (Catálogo y Mis juegos).
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    super.key,
    required this.count,
    required this.hint,
    required this.onClose,
    required this.onClear,
    required this.onAll,
  });

  final int count;

  /// Texto mientras no hay nada marcado.
  final String hint;
  final VoidCallback onClose;
  final VoidCallback onClear;
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.secondaryContainer,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Salir de la selección',
            icon: const Icon(Icons.close),
            onPressed: onClose,
          ),
          Expanded(
            child: Text(switch (count) {
              0 => hint,
              1 => '1 seleccionado',
              _ => '$count seleccionados',
            }),
          ),
          if (count > 0)
            IconButton(
              tooltip: 'Desmarcar todos',
              icon: const Icon(Icons.deselect),
              onPressed: onClear,
            ),
          IconButton(
            tooltip: 'Marcar todos los de este filtro',
            icon: const Icon(Icons.select_all),
            onPressed: onAll,
          ),
        ],
      ),
    ),
  );
}

/// Marca de una tarjeta en el modo selección.
class SelectMark extends StatelessWidget {
  const SelectMark(this.on, {super.key});
  final bool on;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 13,
    backgroundColor: on
        ? Theme.of(context).colorScheme.primary
        : Colors.black.withValues(alpha: 0.6),
    child: Icon(
      on ? Icons.check : Icons.circle_outlined,
      size: 18,
      color: Colors.white,
    ),
  );
}
