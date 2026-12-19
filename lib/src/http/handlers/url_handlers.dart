import 'dart:convert';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../application/url_shortener_service.dart';
import '../dtos/create_short_url_request.dart';
import '../dtos/short_url_response.dart';
import '../middlewares/error_handler_middleware.dart';

final class UrlHandlers {
  const UrlHandlers({required this._service, this._baseUrl});

  static const maxBodyBytes = 8 * 1024;

  static const _jsonHeaders = {
    'content-type': 'application/json; charset=utf-8',
  };

  final UrlShortenerService _service;
  final Uri? _baseUrl;

  Response health(Request request) {
    return Response.ok(jsonEncode({'status': 'ok'}), headers: _jsonHeaders);
  }

  Future<String> _readLimitedBody(Request request) async {
    final contentLength = request.contentLength;
    if (contentLength != null && contentLength > maxBodyBytes) {
      throw const PayloadTooLargeException(
        'El cuerpo de la petición excede el tamaño máximo permitido.',
      );
    }

    final builder = BytesBuilder(copy: false);
    await for (final chunk in request.read()) {
      if (builder.length + chunk.length > maxBodyBytes) {
        throw const PayloadTooLargeException(
          'El cuerpo de la petición excede el tamaño máximo permitido.',
        );
      }
      builder.add(chunk);
    }

    return utf8.decode(builder.takeBytes());
  }

  Future<Response> shorten(Request request) async {
    final body = await _readLimitedBody(request);
    if (body.trim().isEmpty) {
      throw const FormatException('El cuerpo JSON es obligatorio.');
    }

    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('El cuerpo debe ser un objeto JSON.');
    }

    final dto = CreateShortUrlRequest.fromJson(decoded);
    final baseUrl = _resolveBaseUrl(request);
    final created = await _service.shorten(
      originalUrl: dto.url,
      ttl: dto.ttl,
      baseUrl: baseUrl,
    );

    final response = ShortUrlResponse.fromEntity(created, baseUrl: baseUrl);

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
