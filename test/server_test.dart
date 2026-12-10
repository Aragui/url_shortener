import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:url_shortener/url_shortener.dart';

void main() {
  group('HTTP API', () {
    late DateTime now;
    late Handler handler;

    setUp(() {
      now = DateTime.utc(2026, 12, 9, 12);
      final service = UrlShortenerService(
        repository: InMemoryUrlRepository(),
        codeGenerator: Base62CodeGenerator(),
        clock: () => now,
      );
      handler = buildAppHandler(
        service: service,
        baseUrl: Uri.parse('https://sho.rt'),
        enableLogging: false,
      );
    });

    test('GET /health responde 200 ok', () async {
      final response = await handler(
        Request('GET', Uri.parse('http://localhost:8080/health')),
      );

      expect(response.statusCode, 200);
      expect(jsonDecode(await response.readAsString()), {'status': 'ok'});
    });

    test('flujo completo: acortar, redirigir y consultar stats', () async {
      final createResponse = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/urls'),
          body: jsonEncode({'url': 'https://dart.dev/guides'}),
          headers: {'content-type': 'application/json'},
        ),
      );

      expect(createResponse.statusCode, 201);
      final createdBody = jsonDecode(
        await createResponse.readAsString(),
      ) as Map<String, dynamic>;
      final code = createdBody['code'] as String;

      expect(code, hasLength(7));
      expect(createdBody['short_url'], 'https://sho.rt/$code');
      expect(createdBody['original_url'], 'https://dart.dev/guides');
      expect(createdBody['clicks'], 0);

      final redirectResponse = await handler(
        Request('GET', Uri.parse('http://localhost:8080/$code')),
      );

      expect(redirectResponse.statusCode, 302);
      expect(redirectResponse.headers['location'], 'https://dart.dev/guides');
      expect(redirectResponse.headers['cache-control'], 'no-store');

      final statsResponse = await handler(
        Request('GET', Uri.parse('http://localhost:8080/urls/$code/stats')),
      );

      expect(statsResponse.statusCode, 200);
      final statsBody = jsonDecode(
        await statsResponse.readAsString(),
      ) as Map<String, dynamic>;
      expect(statsBody['clicks'], 1);
    });

    test('POST /urls con payload inválido responde 400', () async {
      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/urls'),
          body: jsonEncode({'url': 'ftp://invalido.com'}),
          headers: {'content-type': 'application/json'},
        ),
      );

      expect(response.statusCode, 400);
      final body =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['error'], isNotEmpty);
    });

    test('GET /<code> inexistente responde 404', () async {
      final response = await handler(
        Request('GET', Uri.parse('http://localhost:8080/noexiste')),
      );

      expect(response.statusCode, 404);
    });

    test('GET /<code> expirado responde 410 Gone', () async {
      final createResponse = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/urls'),
          body: jsonEncode({'url': 'https://dart.dev', 'ttl_seconds': 60}),
          headers: {'content-type': 'application/json'},
        ),
      );

      final createdBody = jsonDecode(
        await createResponse.readAsString(),
      ) as Map<String, dynamic>;
      final code = createdBody['code'] as String;

      now = now.add(const Duration(seconds: 61));

      final redirectResponse = await handler(
        Request('GET', Uri.parse('http://localhost:8080/$code')),
      );

      expect(redirectResponse.statusCode, 410);
    });
  });
}
