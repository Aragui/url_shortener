import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'package:url_shortener/url_shortener.dart';

final class _RecordedQuery {
  _RecordedQuery(this.query, this.parameters);

  final Object query;
  final Object? parameters;
}

final class _FakeCodeGenerator implements CodeGenerator {
  _FakeCodeGenerator(this._codes);

  final List<String> _codes;
  var _index = 0;

  @override
  String generate() => _codes[_index++ % _codes.length];
}

final class _FakePostgresSession implements Session, SessionExecutor {
  final Map<String, List<Object?>> _rows = {};
  final List<_RecordedQuery> queries = [];

  Object? incrementClicksQuery;
  bool _isOpen = true;
  bool closeCalled = false;
  bool? lastCloseForce;

  static final _urlsSchema = ResultSchema([
    ResultSchemaColumn(typeOid: 25, type: Type.text, columnName: 'code'),
    ResultSchemaColumn(
      typeOid: 25,
      type: Type.text,
      columnName: 'original_url',
    ),
    ResultSchemaColumn(
      typeOid: 1184,
      type: Type.timestampWithTimezone,
      columnName: 'created_at',
    ),
    ResultSchemaColumn(
      typeOid: 1184,
      type: Type.timestampWithTimezone,
      columnName: 'expires_at',
    ),
    ResultSchemaColumn(
      typeOid: 20,
      type: Type.bigInteger,
      columnName: 'clicks',
    ),
  ]);

  @override
  bool get isOpen => _isOpen;

  @override
  Future<void> get closed => Future.value();

  @override
  Future<Result> execute(
    Object query, {
    Object? parameters,
    bool ignoreRows = false,
    QueryMode? queryMode,
    Duration? timeout,
  }) async {
    queries.add(_RecordedQuery(query, parameters));

    if (query is String) {
      return Result(rows: const [], affectedRows: 0, schema: ResultSchema([]));
    }

    final params = parameters as Map<String, Object?>;

    if (params.containsKey('original_url')) {
      final code = params['code'] as String;
      if (_rows.containsKey(code)) {
        return Result(
          rows: const [],
          affectedRows: 0,
          schema: ResultSchema([]),
        );
      }
      _rows[code] = [
        code,
        params['original_url'] as String,
        params['created_at'] as DateTime,
        params['expires_at'] as DateTime?,
        params['clicks'] as int,
      ];
      return Result(rows: const [], affectedRows: 1, schema: ResultSchema([]));
    }

    if (params.containsKey('cutoff')) {
      final cutoff = params['cutoff'] as DateTime;
      final toRemove = <String>[];
      _rows.forEach((code, values) {
        final expiresAt = values[3] as DateTime?;
        if (expiresAt != null && expiresAt.isBefore(cutoff)) {
          toRemove.add(code);
        }
      });
      for (final code in toRemove) {
        _rows.remove(code);
      }
      return Result(
        rows: const [],
        affectedRows: toRemove.length,
        schema: ResultSchema([]),
      );
    }

    final code = params['code'] as String;
    final existing = _rows[code];
    if (existing == null) {
      return Result(rows: const [], affectedRows: 0, schema: _urlsSchema);
    }

    if (identical(query, incrementClicksQuery)) {
      final updated = [
        existing[0],
        existing[1],
        existing[2],
        existing[3],
        (existing[4] as int) + 1,
      ];
      _rows[code] = updated;
      return Result(
        rows: [ResultRow(values: updated, schema: _urlsSchema)],
        affectedRows: 1,
        schema: _urlsSchema,
      );
    }

    return Result(
      rows: [ResultRow(values: existing, schema: _urlsSchema)],
      affectedRows: 1,
      schema: _urlsSchema,
    );
  }

  @override
  Future<void> close({bool force = false}) async {
    _isOpen = false;
    closeCalled = true;
    lastCloseForce = force;
  }

  @override
  Future<List<Result>> executeAll(
    Object query, {
    bool ignoreRows = false,
    Duration? timeout,
  }) => throw UnimplementedError();

  @override
  Future<Statement> prepare(Object query) => throw UnimplementedError();

  @override
  Future<R> run<R>(
    Future<R> Function(Session session) fn, {
    SessionSettings? settings,
  }) => fn(this);

  @override
  Future<R> runTx<R>(
    Future<R> Function(TxSession session) fn, {
    TransactionSettings? settings,
  }) => throw UnimplementedError();
}

void main() {
  group('PostgresUrlRepository', () {
    late _FakePostgresSession session;
    late PostgresUrlRepository repository;

    setUp(() async {
      session = _FakePostgresSession();
      repository = PostgresUrlRepository(session);

      // Captura la instancia de Sql usada por incrementClicks para distinguirla
      // de findByCode dentro del fake.
      await repository.incrementClicks('__probe__');
      session.incrementClicksQuery = session.queries.last.query;
      session.queries.clear();
    });

    test(
      'saveIfAbsent inserta la entidad completa en UTC y evita duplicados',
      () async {
        final localCreatedAt = DateTime(2026, 12, 9, 12);
        final localExpiresAt = localCreatedAt.add(const Duration(minutes: 30));
        final shortUrl = ShortUrl(
          code: 'abc1234',
          originalUrl: Uri.parse('https://dart.dev/guides'),
          createdAt: localCreatedAt,
          expiresAt: localExpiresAt,
          clicks: 3,
        );

        expect(await repository.saveIfAbsent(shortUrl), isTrue);
        expect(await repository.saveIfAbsent(shortUrl), isFalse);

        final params = session.queries.first.parameters as Map<String, Object?>;
        expect(params['code'], 'abc1234');
        expect(params['original_url'], 'https://dart.dev/guides');
        expect(params['created_at'], localCreatedAt.toUtc());
        expect((params['created_at'] as DateTime).isUtc, isTrue);
        expect(params['expires_at'], localExpiresAt.toUtc());
        expect((params['expires_at'] as DateTime).isUtc, isTrue);
        expect(params['clicks'], 3);
      },
    );

    test('findByCode devuelve ShortUrl mapeado o null si no existe', () async {
      final createdAt = DateTime.utc(2026, 12, 9, 12);
      final shortUrl = ShortUrl.create(
        code: 'abc1234',
        originalUrl: Uri.parse('https://dart.dev'),
        now: createdAt,
      );

      expect(await repository.findByCode('missing'), isNull);

      await repository.saveIfAbsent(shortUrl);
      final found = await repository.findByCode('abc1234');

      expect(found, isNotNull);
      expect(found!.code, 'abc1234');
      expect(found.originalUrl, Uri.parse('https://dart.dev'));
      expect(found.createdAt, createdAt);
      expect(found.createdAt.isUtc, isTrue);
      expect(found.expiresAt, isNull);
      expect(found.clicks, 0);
    });

    test('incrementClicks incrementa atómicamente y devuelve el ShortUrl actualizado', () async {
      final createdAt = DateTime.utc(2026, 12, 9, 12);
      final shortUrl = ShortUrl.create(
        code: 'abc1234',
        originalUrl: Uri.parse('https://dart.dev'),
        now: createdAt,
      );

      expect(await repository.incrementClicks('missing'), isNull);

      await repository.saveIfAbsent(shortUrl);

      final first = await repository.incrementClicks('abc1234');
      expect(first, isNotNull);
      expect(first!.clicks, 1);

      final second = await repository.incrementClicks('abc1234');
      expect(second, isNotNull);
      expect(second!.clicks, 2);
    });

    test(
      'funciona integrado con UrlShortenerService (colisión, resolve y stats)',
      () async {
        var now = DateTime.utc(2026, 12, 9, 12);
        final service = UrlShortenerService(
          repository: repository,
          codeGenerator: _FakeCodeGenerator(['dup0001', 'dup0001', 'uniq002']),
          clock: () => now,
        );

        final first = await service.shorten(
          originalUrl: Uri.parse('https://example.com/1'),
          ttl: const Duration(minutes: 5),
        );
        final second = await service.shorten(
          originalUrl: Uri.parse('https://example.com/2'),
        );

        expect(first.code, 'dup0001');
        expect(second.code, 'uniq002');

        final resolved = await service.resolve('dup0001');
        expect(resolved.clicks, 1);
        expect((await service.getStats('dup0001')).clicks, 1);

        now = now.add(const Duration(minutes: 6));
        await expectLater(
          () => service.resolve('dup0001'),
          throwsA(isA<ShortUrlExpiredException>()),
        );
      },
    );

    test(
      'purgeExpired respeta la ventana de retención y conserva sin TTL',
      () async {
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

        await repository.saveIfAbsent(permanent);
        await repository.saveIfAbsent(expiring);

        // Exactamente en la frontera de retención (10 min TTL + 1 h retención):
        // todavía no se purga.
        final exactBoundary = createdAt.add(const Duration(minutes: 70));
        expect(
          await repository.purgeExpired(
            now: exactBoundary,
            retention: const Duration(hours: 1),
          ),
          0,
        );

        // Un milisegundo después sí se purga el expirado, conservando el permanente.
        final pastBoundary = exactBoundary.add(const Duration(milliseconds: 1));
        expect(
          await repository.purgeExpired(
            now: pastBoundary,
            retention: const Duration(hours: 1),
          ),
          1,
        );
        expect(await repository.findByCode('temp001'), isNull);
        expect(await repository.findByCode('perm001'), isNotNull);
      },
    );

    test('purgeExpired lanza ArgumentError si retention es negativa', () async {
      await expectLater(
        () => repository.purgeExpired(retention: const Duration(seconds: -1)),
        throwsArgumentError,
      );
    });

    test('ensureSchema ejecuta las sentencias DDL de tabla e índice', () async {
      await repository.ensureSchema();

      expect(session.queries, hasLength(2));
      expect(
        session.queries[0].query as String,
        contains('CREATE TABLE IF NOT EXISTS urls'),
      );
      expect(
        session.queries[1].query as String,
        contains('CREATE INDEX IF NOT EXISTS idx_urls_expires_at'),
      );
    });

    test('close delega en SessionExecutor.close', () async {
      await repository.close(force: true);

      expect(session.closeCalled, isTrue);
      expect(session.lastCloseForce, isTrue);
    });

    test('connect lanza ArgumentError si maxConnections <= 0', () async {
      await expectLater(
        () => PostgresUrlRepository.connect(maxConnections: 0),
        throwsArgumentError,
      );
    });
  });
}
