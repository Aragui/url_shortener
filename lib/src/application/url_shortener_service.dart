import '../domain/entities/short_url.dart';
import '../domain/errors/url_shortener_exception.dart';
import '../domain/repositories/url_repository.dart';
import '../domain/services/code_generator.dart';

final class UrlShortenerService {
  UrlShortenerService({
    required this._repository,
    required this._codeGenerator,
    DateTime Function()? clock,
    this._baseUrl,
    this._maxCodeAttempts = 5,
  }) : _clock = clock ?? DateTime.now;

  final UrlRepository _repository;
  final CodeGenerator _codeGenerator;
  final DateTime Function() _clock;
  final Uri? _baseUrl;
  final int _maxCodeAttempts;

  Future<ShortUrl> shorten({required Uri originalUrl, Duration? ttl}) async {
    _validateUrl(originalUrl);

    if (ttl != null && ttl <= Duration.zero) {
      throw const InvalidUrlException(
        'El tiempo de expiración debe ser mayor a cero.',
      );
    }

    final code = await _generateUniqueCode();
    final shortUrl = ShortUrl.create(
      code: code,
      originalUrl: originalUrl,
      now: _clock(),
      ttl: ttl,
    );

    await _repository.save(shortUrl);
    return shortUrl;
  }

  Future<ShortUrl> resolve(String code) async {
    final normalizedCode = code.trim();
    final found = await _repository.findByCode(normalizedCode);
    if (found == null) {
      throw ShortUrlNotFoundException(normalizedCode);
    }

    if (found.isExpired(_clock().toUtc())) {
      throw ShortUrlExpiredException(normalizedCode);
    }

    final updated = await _repository.incrementClicks(normalizedCode);
    if (updated == null) {
      throw ShortUrlNotFoundException(normalizedCode);
    }

    return updated;
  }

  Future<ShortUrl> getStats(String code) async {
    final normalizedCode = code.trim();
    final found = await _repository.findByCode(normalizedCode);
    if (found == null) {
      throw ShortUrlNotFoundException(normalizedCode);
    }
    return found;
  }

  void _validateUrl(Uri url) {
    if ((url.scheme != 'http' && url.scheme != 'https') || url.host.isEmpty) {
      throw const InvalidUrlException(
        'Solo se permiten URLs válidas con esquema http o https.',
      );
    }

    final base = _baseUrl;
    if (base != null &&
        url.host.toLowerCase() == base.host.toLowerCase() &&
        url.port == base.port) {
      throw const InvalidUrlException(
        'No se puede acortar una URL que apunta al propio servicio.',
      );
    }
  }

  Future<String> _generateUniqueCode() async {
    for (var attempt = 0; attempt < _maxCodeAttempts; attempt++) {
      final candidate = _codeGenerator.generate();
      if (!await _repository.exists(candidate)) {
        return candidate;
      }
    }
    throw const CodeGenerationException();
  }
}
