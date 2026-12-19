import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../application/url_shortener_service.dart';
import 'handlers/url_handlers.dart';
import 'middlewares/error_handler_middleware.dart';

Handler buildAppHandler({
  required UrlShortenerService service,
  Uri? baseUrl,
  bool enableLogging = true,
  void Function(Object error, StackTrace stackTrace)? onError,
}) {
  final handlers = UrlHandlers(service: service, baseUrl: baseUrl);

  final router =
      Router(
          notFoundHandler: (Request request) => Response.notFound(
            jsonEncode({'error': 'Ruta no encontrada'}),
            headers: const {'content-type': 'application/json; charset=utf-8'},
          ),
        )
        ..get('/health', handlers.health)
        ..post('/urls', handlers.shorten)
        ..get('/urls/<code>/stats', handlers.stats)
        ..get('/<code>', handlers.redirect);

  var pipeline = const Pipeline();
  if (enableLogging) {
    pipeline = pipeline.addMiddleware(logRequests());
  }

  return pipeline
      .addMiddleware(errorHandlerMiddleware(onError: onError))
      .addHandler(router.call);
}
