import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'rawg.dart';

/// Portadas descargadas en la carpeta de la app: una vez guardada, una
/// portada se ve sin internet.
class CoverCache {
  CoverCache._(this._dir);

  static CoverCache? _instance;
  static CoverCache? get instance => _instance;

  final Directory _dir;
  final _client = http.Client();
  final _pending = <String, Future<File?>>{};

  static Future<void> start() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'portadas'));
    await dir.create(recursive: true);
    _instance = CoverCache._(dir);
  }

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
    return _pending[url] ??= _download(url).whenComplete(
      () => _pending.remove(url),
    );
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
