import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'rawg.dart';

/// Portadas descargadas en la carpeta de la app: una vez guardada, una
/// portada se ve sin internet.
class CoverCache {
  CoverCache(this._dir, {http.Client? client})
    : _client = client ?? http.Client();

  static CoverCache? instance;

  final Directory _dir;
  final http.Client _client;
  final _pending = <String, Future<File?>>{};

  /// Usa las portadas de la carpeta de datos [directory].
  static void start(String directory) => instance = CoverCache(
    Directory(p.join(directory, 'portadas'))..createSync(recursive: true),
  );

  File _file(String url) => File(
    p.join(_dir.path, '${sha1.convert(utf8.encode(thumbUrl(url)))}.jpg'),
  );

  /// La portada ya guardada (sin descargar nada).
  File? cached(String url) {
    final f = _file(url);
    return f.existsSync() ? f : null;
  }

  /// La portada guardada o, si falta, la descarga.
  Future<File?> get(String url) {
    final f = cached(url);
    if (f != null) return Future.value(f);
    // Con llaves a propósito: `remove` devuelve esta misma descarga, y si
    // whenComplete la recibiera se quedaría esperándose a sí misma.
    return _pending[url] ??= _download(url).whenComplete(() {
      _pending.remove(url);
    });
  }

  Future<File?> _download(String url) async {
    try {
      final res = await _client
          .get(Uri.parse(thumbUrl(url)))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) return null;
      final f = _file(url);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsBytes(res.bodyBytes, flush: true);
      await tmp.rename(f.path);
      return f;
    } catch (_) {
      return null;
    }
  }

  /// Espacio que ocupan las portadas guardadas.
  Future<({int files, int bytes})> usage() async {
    var files = 0, bytes = 0;
    await for (final e in _dir.list()) {
      if (e is File && e.path.endsWith('.jpg')) {
        files++;
        bytes += await e.length();
      }
    }
    return (files: files, bytes: bytes);
  }

  Future<void> clear() async {
    await for (final e in _dir.list()) {
      try {
        await e.delete();
      } catch (_) {}
    }
  }
}
