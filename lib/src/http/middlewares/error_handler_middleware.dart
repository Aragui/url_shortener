import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

import '../../domain/errors/url_shortener_exception.dart';

final class PayloadTooLargeException implements Exception {
  const PayloadTooLargeException(this.message);

  final String message;
}

Middleware errorHandlerMiddleware({
  void Function(Object error, StackTrace stackTrace)? onError,
}) {
  return (Handler innerHandler) {
    return (Request request) async {
      try {
        return await innerHandler(request);
      } on HijackException {
        rethrow;
      } on PayloadTooLargeException catch (e) {
        return _jsonError(413, e.message);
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
      } catch (error, stackTrace) {
        if (onError != null) {
          onError(error, stackTrace);
        } else {
          stderr.writeln('Error no controlado: $error\n$stackTrace');
        }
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
