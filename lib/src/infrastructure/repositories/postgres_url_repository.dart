import 'package:postgres/postgres.dart';

import '../../domain/entities/short_url.dart';
import '../../domain/repositories/url_repository.dart';

final class PostgresUrlRepository implements UrlRepository {
  PostgresUrlRepository(this._session);

  final Session _session;

  static final _insertSql = Sql.named(
    'INSERT INTO urls (code, original_url, created_at, expires_at, clicks) '
    'VALUES (@code:text, @original_url:text, @created_at:timestamptz, '
    '@expires_at:timestamptz, @clicks:int8) '
    'ON CONFLICT (code) DO NOTHING',
  );

  static final _findByCodeSql = Sql.named(
    'SELECT code, original_url, created_at, expires_at, clicks '
    'FROM urls '
    'WHERE code = @code:text',
  );

  static final _incrementClicksSql = Sql.named(
    'UPDATE urls '
    'SET clicks = clicks + 1 '
    'WHERE code = @code:text '
    'RETURNING code, original_url, created_at, expires_at, clicks',
  );

  static final _purgeExpiredSql = Sql.named(
    'DELETE FROM urls '
    'WHERE expires_at IS NOT NULL '
    'AND expires_at < @cutoff:timestamptz',
  );

  /// Abre un pool de conexiones a PostgreSQL usando parámetros explícitos.
  static Future<PostgresUrlRepository> connect({
    String host = 'localhost',
    int port = 5432,
    String database = 'url_shortener',
    String? username,
    String? password,
    SslMode sslMode = SslMode.disable,
    int maxConnections = 10,
    Duration? connectTimeout,
    Duration? queryTimeout,
    bool ensureSchema = false,
  }) async {
    if (maxConnections <= 0) {
      throw ArgumentError.value(
        maxConnections,
        'maxConnections',
        'Debe ser mayor a cero',
      );
    }

    final pool = Pool.withEndpoints(
      [
        Endpoint(
          host: host,
          port: port,
          database: database,
          username: username,
          password: password,
        ),
      ],
      settings: PoolSettings(
        sslMode: sslMode,
        maxConnectionCount: maxConnections,
        connectTimeout: connectTimeout,
        queryTimeout: queryTimeout,
      ),
    );

    return _initializePool(pool, ensureSchema: ensureSchema);
  }

  /// Abre un pool de conexiones a PostgreSQL desde una URL de conexión
  /// (`postgresql://user:pass@host:5432/db?sslmode=require`).
  static Future<PostgresUrlRepository> connectFromUrl(
    String connectionString, {
    bool ensureSchema = false,
  }) async {
    final pool = Pool.withUrl(connectionString);
    return _initializePool(pool, ensureSchema: ensureSchema);
  }

  static Future<PostgresUrlRepository> _initializePool(
    Pool<Object?> pool, {
    required bool ensureSchema,
  }) async {
    final repository = PostgresUrlRepository(pool);
    try {
      if (ensureSchema) {
        await repository.ensureSchema();
      } else {
        await pool.execute('SELECT 1');
      }
      return repository;
    } catch (_) {
      await pool.close(force: true);
      rethrow;
    }
  }

  /// Crea la tabla `urls` y sus índices si aún no existen.
  Future<void> ensureSchema() async {
    await _session.execute('''
      CREATE TABLE IF NOT EXISTS urls (
        code TEXT PRIMARY KEY CHECK (btrim(code) <> ''),
        original_url TEXT NOT NULL CHECK (original_url ~* '^https?://' AND char_length(original_url) <= 2048),
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        expires_at TIMESTAMPTZ CHECK (expires_at IS NULL OR expires_at > created_at),
        clicks BIGINT NOT NULL DEFAULT 0 CHECK (clicks >= 0)
      )
    ''');
    await _session.execute('''
      CREATE INDEX IF NOT EXISTS idx_urls_expires_at
        ON urls (expires_at)
        WHERE expires_at IS NOT NULL
    ''');
  }

  @override
  Future<bool> saveIfAbsent(ShortUrl shortUrl) async {
    final result = await _session.execute(
      _insertSql,
      parameters: {
        'code': shortUrl.code,
        'original_url': shortUrl.originalUrl.toString(),
        'created_at': shortUrl.createdAt.toUtc(),
        'expires_at': shortUrl.expiresAt?.toUtc(),
        'clicks': shortUrl.clicks,
      },
    );
    return result.affectedRows > 0;
  }

  @override
  Future<ShortUrl?> findByCode(String code) async {
    final result = await _session.execute(
      _findByCodeSql,
      parameters: {'code': code},
    );

    if (result.isEmpty) return null;
    return _mapRow(result.first);
  }

  @override
  Future<ShortUrl?> incrementClicks(String code) async {
    final result = await _session.execute(
      _incrementClicksSql,
      parameters: {'code': code},
    );

    if (result.isEmpty) return null;
    return _mapRow(result.first);
  }

  Future<int> purgeExpired({
    DateTime? now,
    Duration retention = Duration.zero,
  }) async {
    if (retention.isNegative) {
      throw ArgumentError.value(
        retention,
        'retention',
        'No puede ser negativa',
      );
    }

    final cutoff = (now ?? DateTime.now()).toUtc().subtract(retention);
    final result = await _session.execute(
      _purgeExpiredSql,
      parameters: {'cutoff': cutoff},
    );
    return result.affectedRows;
  }

  Future<void> close({bool force = false}) async {
    if (_session case final SessionExecutor executor) {
      await executor.close(force: force);
    }
  }

  ShortUrl _mapRow(ResultRow row) {
    return ShortUrl(
      code: row[0] as String,
      originalUrl: Uri.parse(row[1] as String),
      createdAt: (row[2] as DateTime).toUtc(),
      expiresAt: (row[3] as DateTime?)?.toUtc(),
      clicks: row[4] as int,
    );
  }
}
