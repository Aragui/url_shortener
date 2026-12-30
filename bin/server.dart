import 'dart:io';
import 'dart:async';

import 'package:shelf/shelf_io.dart';
import 'package:url_shortener/url_shortener.dart';

int? _parseInt(String raw, {required int min, int? max}) {
  final value = int.tryParse(raw.trim());
  if (value == null || value < min || (max != null && value > max)) return null;

  return value;
}

Uri? _parseBaseUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  return uri;
}

void main(List<String> args) async {
  final ip = InternetAddress.anyIPv4;
  final rawPort = Platform.environment['PORT'] ?? '8080';
  final port = _parseInt(rawPort, min: 1, max: 65535);
  if (port == null) {
    stderr.writeln(
      'PORT inválido: "$rawPort". Debe ser un entero entre 1 y 65535',
    );
    exitCode = 64;
    return;
  }
  final rawBaseUrl = Platform.environment['BASE_URL'];
  Uri? baseUrl;

  if (rawBaseUrl != null && rawBaseUrl.trim().isNotEmpty) {
    baseUrl = _parseBaseUrl(rawBaseUrl);
    if (baseUrl == null) {
      stderr.writeln(
        'BASE_URL inválida: "$rawBaseUrl". Debe ser una URL http o https con host.',
      );
      exitCode = 64;
      return;
    }
  }

  final rawCleanupInterval =
      Platform.environment['CLEANUP_INTERVAL_SECONDS'] ?? '600';
  final cleanupIntervalSeconds = _parseInt(rawCleanupInterval, min: 1);

  if (cleanupIntervalSeconds == null) {
    stderr.writeln(
      'CLEANUP_INTERVAL_SECONDS inválido: "$rawCleanupInterval". Debe ser un entero mayor o igual a 1.',
    );
    exitCode = 64;
    return;
  }

  final rawExpiredRetention =
      Platform.environment['EXPIRED_RETENTION_SECONDS'] ?? '3600';
  final expiredRetentionSeconds = _parseInt(rawExpiredRetention, min: 0);
  if (expiredRetentionSeconds == null) {
    stderr.writeln(
      'EXPIRED_RETENTION_SECONDS inválido: "$rawExpiredRetention". Debe ser un entero mayor o igual a 0.',
    );
    exitCode = 64;
    return;
  }

  final rawDatabaseUrl = Platform.environment['DATABASE_URL']?.trim();
  final UrlRepository repository;
  final Future<int> Function({Duration retention}) purgeExpired;
  final Future<void> Function({bool force}) closeRepository;

  if (rawDatabaseUrl != null && rawDatabaseUrl.isNotEmpty) {
    try {
      final postgresRepository = await PostgresUrlRepository.connectFromUrl(
        rawDatabaseUrl,
      );
      repository = postgresRepository;
      purgeExpired = ({Duration retention = Duration.zero}) =>
          postgresRepository.purgeExpired(retention: retention);
      closeRepository = ({bool force = false}) =>
          postgresRepository.close(force: force);
      stdout.writeln('Usando persistencia en PostgreSQL.');
    } catch (error) {
      stderr.writeln('No se pudo conectar a PostgreSQL: $error');
      exitCode = 1;
      return;
    }
  } else {
    final inMemoryRepository = InMemoryUrlRepository();
    repository = inMemoryRepository;
    purgeExpired = ({Duration retention = Duration.zero}) async =>
        inMemoryRepository.purgeExpired(retention: retention);
    closeRepository = ({bool force = false}) async {};
    stdout.writeln('Usando almacenamiento en memoria.');
  }

  final codeGenerator = Base62CodeGenerator();
  final service = UrlShortenerService(
    repository: repository,
    codeGenerator: codeGenerator,
    baseUrl: baseUrl,
  );

  final handler = buildAppHandler(service: service, baseUrl: baseUrl);
  late final HttpServer server;
  try {
    server = await serve(handler, ip, port);
  } catch (_) {
    await closeRepository(force: true);
    rethrow;
  }
  stdout.writeln('Servidor escuchando en el puerto ${server.port}');

  final retention = Duration(seconds: expiredRetentionSeconds);
  var purging = false;

  final cleanupTimer = Timer.periodic(
    Duration(seconds: cleanupIntervalSeconds),
    (_) async {
      if (purging) return;
      purging = true;
      try {
        await purgeExpired(retention: retention);
      } catch (error, stackTrace) {
        stderr.writeln(
          'Error al purgar enlaces expirados: $error\n$stackTrace',
        );
      } finally {
        purging = false;
      }
    },
  );

  late final StreamSubscription<ProcessSignal> sigintSub;
  StreamSubscription<ProcessSignal>? sigtermSub;
  var shuttingDown = false;

  Future<void> shutdown(ProcessSignal signal) async {
    if (shuttingDown) return;
    shuttingDown = true;
    stdout.writeln('Recibida señal $signal, cerrando servidor...');
    cleanupTimer.cancel();
    await sigintSub.cancel();
    await sigtermSub?.cancel();
    await server.close();
    await closeRepository();
  }

  sigintSub = ProcessSignal.sigint.watch().listen(shutdown);

  if (!Platform.isWindows) {
    sigtermSub = ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
