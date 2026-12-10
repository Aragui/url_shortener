import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../domain/errors/url_shortener_exception.dart';

Middleware errorHandlerMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      try {
        return await innerHandler(request);
      } on HijackException {
        rethrow;
      } on FormatException catch (e) {
        return _jsonError(400, e.message);
      } on UrlShortenerException catch (e) {
        final statusCode = switch (e) {
          InvalidUrlException() => 400,
          ShortUrlNotFoundException() => 404,
          ShortUrlExpiredException() => 410,
          CodeGenerationException() => 503,
        };
        return _jsonError(statusCode, e.message);
      } catch (_) {
        return _jsonError(500, 'Error interno del servidor.');
      }
    };
  };
}

Response _jsonError(int statusCode, String message) {
  return Response(
    statusCode,
    body: jsonEncode({'error': message}),
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}
