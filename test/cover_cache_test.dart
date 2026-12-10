import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/services/cover_cache.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('portadas_'));
  tearDown(() => dir.deleteSync(recursive: true));

  const url = 'https://media.rawg.io/media/games/1/a.jpg';

  test('bajar una portada termina y queda guardada', () async {
    var requests = 0;
    final cache = CoverCache(
      dir,
      client: MockClient((_) async {
        requests++;
        return http.Response.bytes([1, 2, 3], 200);
      }),
    );
    // Dos pedidos a la vez comparten la misma descarga.
    final files = await Future.wait([cache.get(url), cache.get(url)])
        .timeout(const Duration(seconds: 3));
    expect(files.first!.readAsBytesSync(), [1, 2, 3]);
    expect(requests, 1);
    expect(cache.cached(url), isNotNull);
  });

  test('una portada que falla no traba y se puede reintentar', () async {
    var requests = 0;
    final cache = CoverCache(
      dir,
      client: MockClient((_) async {
        requests++;
        return requests == 1
            ? http.Response('', 500)
            : http.Response.bytes([1], 200);
      }),
    );
    const limit = Duration(seconds: 3);
    expect(await cache.get(url).timeout(limit), isNull);
    expect(await cache.get(url).timeout(limit), isNotNull);
  });
}
