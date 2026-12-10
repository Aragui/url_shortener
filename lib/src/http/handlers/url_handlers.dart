import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../application/url_shortener_service.dart';
import '../dtos/create_short_url_request.dart';
import '../dtos/short_url_response.dart';

final class UrlHandlers {
  const UrlHandlers({required this._service, this._baseUrl});

  static const _jsonHeaders = {
    'content-type': 'application/json; charset=utf-8',
  };

  final UrlShortenerService _service;
  final Uri? _baseUrl;

  Response health(Request request) {
    return Response.ok(jsonEncode({'status': 'ok'}), headers: _jsonHeaders);
  }

  Future<Response> shorten(Request request) async {
    final body = await request.readAsString();
    if (body.trim().isEmpty) {
      throw const FormatException('El cuerpo JSON es obligatorio.');
    }

    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('El cuerpo debe ser un objeto JSON.');
    }

    final dto = CreateShortUrlRequest.fromJson(decoded);
    final created = await _service.shorten(originalUrl: dto.url, ttl: dto.ttl);

    final response = ShortUrlResponse.fromEntity(
      created,
      baseUrl: _resolveBaseUrl(request),
    );

    return Response(
      201,
      body: jsonEncode(response.toJson()),
      headers: _jsonHeaders,
    );
  }

  Future<Response> stats(Request request) async {
    final code = request.params['code'] ?? '';
    final shortUrl = await _service.getStats(code);
    final response = ShortUrlResponse.fromEntity(
      shortUrl,
      baseUrl: _resolveBaseUrl(request),
    );

    return Response.ok(jsonEncode(response.toJson()), headers: _jsonHeaders);
  }

  Future<Response> redirect(Request request) async {
    final code = request.params['code'] ?? '';
    final shortUrl = await _service.resolve(code);

    return Response.found(
      shortUrl.originalUrl.toString(),
      headers: const {'cache-control': 'no-store'},
    );
  }

  Uri _resolveBaseUrl(Request request) {
    final configured = _baseUrl;
    if (configured != null) return configured;

    final reqUri = request.requestedUri;
    return Uri(
      scheme: reqUri.scheme,
      host: reqUri.host,
      port: reqUri.hasPort ? reqUri.port : null,
    );
  }
}
