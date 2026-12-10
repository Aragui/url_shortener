import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../application/url_shortener_service.dart';
import 'handlers/url_handlers.dart';
import 'middlewares/error_handler_middleware.dart';

Handler buildAppHandler({
  required UrlShortenerService service,
  Uri? baseUrl,
  bool enableLogging = true,
}) {
  final handlers = UrlHandlers(service: service, baseUrl: baseUrl);

  final router = Router()
    ..get('/health', handlers.health)
    ..post('/urls', handlers.shorten)
    ..get('/urls/<code>/stats', handlers.stats)
    ..get('/<code>', handlers.redirect);

  var pipeline = const Pipeline();
  if (enableLogging) {
    pipeline = pipeline.addMiddleware(logRequests());
  }

  return pipeline
      .addMiddleware(errorHandlerMiddleware())
      .addHandler(router.call);
}
