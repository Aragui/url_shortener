import 'package:test/test.dart';
import 'package:url_shortener/url_shortener.dart';

void main() {
  group('ShortUrl', () {
    test('rechaza código vacío o esquema distinto de http/https', () {
      expect(
        () => ShortUrl.create(
          code: '   ',
          originalUrl: Uri.parse('https://dart.dev'),
        ),
        throwsArgumentError,
      );

      expect(
        () => ShortUrl.create(
          code: 'abc1234',
          originalUrl: Uri.parse('ftp://example.com/file'),
        ),
        throwsArgumentError,
      );
    });

    test('isExpired respeta la frontera exacta de expiresAt', () {
      final createdAt = DateTime.utc(2026, 12, 9, 12);
      final shortUrl = ShortUrl.create(
        code: 'abc1234',
        originalUrl: Uri.parse('https://dart.dev'),
        now: createdAt,
        ttl: const Duration(seconds: 60),
      );

      final exactExpiry = createdAt.add(const Duration(seconds: 60));
      expect(shortUrl.isExpired(exactExpiry), isFalse);
      expect(
        shortUrl.isExpired(exactExpiry.add(const Duration(milliseconds: 1))),
        isTrue,
      );
    });
  });

  group('Base62CodeGenerator', () {
    test('genera códigos Base62 con la longitud configurada', () {
      final generator = Base62CodeGenerator(length: 8);
      final base62 = RegExp(r'^[0-9a-zA-Z]{8}$');

      for (var i = 0; i < 20; i++) {
        expect(generator.generate(), matches(base62));
      }
    });

    test('lanza ArgumentError si length es menor o igual a cero', () {
      expect(() => Base62CodeGenerator(length: 0), throwsArgumentError);
      expect(() => Base62CodeGenerator(length: -1), throwsArgumentError);
    });
  });

  group('InMemoryUrlRepository', () {
    test(
      'purgeExpired respeta la ventana de retención y conserva sin TTL',
      () async {
        final repository = InMemoryUrlRepository();
        final createdAt = DateTime.utc(2026, 12, 9, 12);

        final permanent = ShortUrl.create(
          code: 'perm001',
          originalUrl: Uri.parse('https://dart.dev'),
          now: createdAt,
        );
        final expiring = ShortUrl.create(
          code: 'temp001',
          originalUrl: Uri.parse('https://example.com'),
          now: createdAt,
          ttl: const Duration(minutes: 10),
        );

        expect(await repository.saveIfAbsent(permanent), isTrue);
        expect(await repository.saveIfAbsent(expiring), isTrue);
        expect(await repository.saveIfAbsent(expiring), isFalse);
        expect(repository.length, 2);

        // Expiró hace 30 minutos, pero la retención es de 1 hora: no se purga aún.
        final withinRetention = createdAt.add(const Duration(minutes: 40));
        expect(
          repository.purgeExpired(
            now: withinRetention,
            retention: const Duration(hours: 1),
          ),
          0,
        );
        expect(repository.length, 2);

        // Expiró hace 61 minutos: ahora sí se purga y el permanente sigue intacto.
        final pastRetention = createdAt.add(const Duration(minutes: 71));
        expect(
          repository.purgeExpired(
            now: pastRetention,
            retention: const Duration(hours: 1),
          ),
          1,
        );
        expect(repository.length, 1);
        expect(await repository.findByCode('temp001'), isNull);
        expect(await repository.findByCode('perm001'), isNotNull);
      },
    );

    test('purgeExpired lanza ArgumentError si retention es negativa', () {
      final repository = InMemoryUrlRepository();
      expect(
        () => repository.purgeExpired(retention: const Duration(seconds: -1)),
        throwsArgumentError,
      );
    });
  });
}
