import 'dart:io';

import 'package:shelf/shelf_io.dart';
import 'package:url_shortener/url_shortener.dart';

void main(List<String> args) async {
  final ip = InternetAddress.anyIPv4;
  final port = int.parse(Platform.environment['PORT'] ?? '8080');
  final rawBaseUrl = Platform.environment['BASE_URL'];
  final baseUrl = rawBaseUrl != null && rawBaseUrl.trim().isNotEmpty
      ? Uri.parse(rawBaseUrl.trim())
      : null;

  final repository = InMemoryUrlRepository();
  final codeGenerator = Base62CodeGenerator();
  final service = UrlShortenerService(
    repository: repository,
    codeGenerator: codeGenerator,
    baseUrl: baseUrl,
  );

  final handler = buildAppHandler(service: service, baseUrl: baseUrl);
  final server = await serve(handler, ip, port);
  print('Server listening on port ${server.port}');
}
