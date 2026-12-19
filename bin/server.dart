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

  final repository = InMemoryUrlRepository();
  final codeGenerator = Base62CodeGenerator();
  final service = UrlShortenerService(
    repository: repository,
    codeGenerator: codeGenerator,
    baseUrl: baseUrl,
  );

  final handler = buildAppHandler(service: service, baseUrl: baseUrl);
  final server = await serve(handler, ip, port);
  print('Servidor escuchando en el puerto ${server.port}');

  final cleanupTimer = Timer.periodic(
    Duration(seconds: cleanupIntervalSeconds),
    (_) {
      repository.purgeExpired(
        retention: Duration(seconds: expiredRetentionSeconds),
      );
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
  }

  sigintSub = ProcessSignal.sigint.watch().listen(shutdown);

  if (!Platform.isWindows) {
    sigtermSub = ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
