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
  }) : _clock = clock ?? DateTime.now {
    if (_maxCodeAttempts <= 0) {
      throw ArgumentError.value(
        _maxCodeAttempts,
        'maxCodeAttempts',
        'Debe ser mayor a cero',
      );
    }
  }
  final UrlRepository _repository;
  final CodeGenerator _codeGenerator;
  final DateTime Function() _clock;
  final Uri? _baseUrl;
  final int _maxCodeAttempts;

  static const _reservedCodes = {'health', 'urls'};

  Future<ShortUrl> shorten({
    required Uri originalUrl,
    Duration? ttl,
    Uri? baseUrl,
  }) async {
    _validateUrl(originalUrl, effectiveBaseUrl: _baseUrl ?? baseUrl);

    if (ttl != null && ttl <= Duration.zero) {
      throw const InvalidUrlException(
        'El tiempo de expiración debe ser mayor a cero.',
      );
    }

    final now = _clock();

    for (var attempt = 0; attempt < _maxCodeAttempts; attempt++) {
      final candidate = _codeGenerator.generate();
      if (_reservedCodes.contains(candidate.toLowerCase())) {
        continue;
      }
      final shortUrl = ShortUrl.create(
        code: candidate,
        originalUrl: originalUrl,
        now: now,
        ttl: ttl,
      );

      if (await _repository.saveIfAbsent(shortUrl)) {
        return shortUrl;
      }
    }
    throw const CodeGenerationException();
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

  void _validateUrl(Uri url, {Uri? effectiveBaseUrl}) {
    if ((url.scheme != 'http' && url.scheme != 'https') || url.host.isEmpty) {
      throw const InvalidUrlException(
        'Solo se permiten URLs válidas con esquema http o https.',
      );
    }

    final base = effectiveBaseUrl;
    if (base != null && _pointsToSameService(url, base)) {
      throw const InvalidUrlException(
        'No se puede acortar una URL que apunta al propio servicio.',
      );
    }
  }

  bool _pointsToSameService(Uri url, Uri base) {
    if (url.host.toLowerCase() != base.host.toLowerCase()) {
      return false;
    }
    return url.port == base.port ||
        (_isDefaultWebPort(url) && _isDefaultWebPort(base));
  }

  bool _isDefaultWebPort(Uri uri) =>
      (uri.scheme == 'http' && uri.port == 80) ||
      (uri.scheme == 'https' && uri.port == 443);
}
