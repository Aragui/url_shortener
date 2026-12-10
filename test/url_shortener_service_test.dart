import 'package:test/test.dart';
import 'package:url_shortener/url_shortener.dart';

final class _FakeCodeGenerator implements CodeGenerator {
  _FakeCodeGenerator(this._codes);

  final List<String> _codes;
  var _index = 0;

  @override
  String generate() => _codes[_index++ % _codes.length];
}

void main() {
  group('UrlShortenerService', () {
    late InMemoryUrlRepository repository;
    late DateTime now;

    setUp(() {
      repository = InMemoryUrlRepository();
      now = DateTime.utc(2026, 12, 9, 12);
    });

    test('acorta una URL válida y la persiste', () async {
      final service = UrlShortenerService(
        repository: repository,
        codeGenerator: _FakeCodeGenerator(['abc1234']),
        clock: () => now,
      );

      final result = await service.shorten(
        originalUrl: Uri.parse('https://dart.dev'),
      );

      expect(result.code, 'abc1234');
      expect(result.originalUrl, Uri.parse('https://dart.dev'));
      expect(result.clicks, 0);
      expect(result.expiresAt, isNull);
    });

    test('reintenta cuando hay colisión de código', () async {
      final service = UrlShortenerService(
        repository: repository,
        codeGenerator: _FakeCodeGenerator(['dup0001', 'dup0001', 'uniq002']),
        clock: () => now,
      );

      await service.shorten(originalUrl: Uri.parse('https://example.com/1'));
      final second = await service.shorten(
        originalUrl: Uri.parse('https://example.com/2'),
      );

      expect(second.code, 'uniq002');
    });

    test('lanza CodeGenerationException si agota los intentos', () async {
      final service = UrlShortenerService(
        repository: repository,
        codeGenerator: _FakeCodeGenerator(['same001']),
        clock: () => now,
        maxCodeAttempts: 3,
      );

      await service.shorten(originalUrl: Uri.parse('https://example.com/1'));

      await expectLater(
        () => service.shorten(originalUrl: Uri.parse('https://example.com/2')),
        throwsA(isA<CodeGenerationException>()),
      );
    });

    test('rechaza esquemas no permitidos y bucles al propio dominio', () async {
      final service = UrlShortenerService(
        repository: repository,
        codeGenerator: _FakeCodeGenerator(['abc1234']),
        baseUrl: Uri.parse('https://short.ly'),
      );

      await expectLater(
        () => service.shorten(originalUrl: Uri.parse('javascript:alert(1)')),
        throwsA(isA<InvalidUrlException>()),
      );

      await expectLater(
        () => service.shorten(originalUrl: Uri.parse('https://short.ly/algo')),
        throwsA(isA<InvalidUrlException>()),
      );
    });

    test('resuelve una URL activa e incrementa clics', () async {
      final service = UrlShortenerService(
        repository: repository,
        codeGenerator: _FakeCodeGenerator(['abc1234']),
        clock: () => now,
      );

      await service.shorten(originalUrl: Uri.parse('https://dart.dev'));

      final first = await service.resolve('abc1234');
      final second = await service.resolve('abc1234');
      final stats = await service.getStats('abc1234');

      expect(first.clicks, 1);
      expect(second.clicks, 2);
      expect(stats.clicks, 2);
    });

    test('lanza ShortUrlExpiredException cuando expiró el TTL', () async {
      final service = UrlShortenerService(
        repository: repository,
        codeGenerator: _FakeCodeGenerator(['exp1234']),
        clock: () => now,
      );

      await service.shorten(
        originalUrl: Uri.parse('https://dart.dev'),
        ttl: const Duration(minutes: 5),
      );

      now = now.add(const Duration(minutes: 6));

      await expectLater(
        () => service.resolve('exp1234'),
        throwsA(isA<ShortUrlExpiredException>()),
      );
    });

    test('lanza ShortUrlNotFoundException para códigos inexistentes', () async {
      final service = UrlShortenerService(
        repository: repository,
        codeGenerator: _FakeCodeGenerator(['abc1234']),
      );

      await expectLater(
        () => service.resolve('missing'),
        throwsA(isA<ShortUrlNotFoundException>()),
      );
      await expectLater(
        () => service.getStats('missing'),
        throwsA(isA<ShortUrlNotFoundException>()),
      );
    });
  });
}
