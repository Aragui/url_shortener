sealed class UrlShortenerException implements Exception {
  const UrlShortenerException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

final class InvalidUrlException extends UrlShortenerException {
  const InvalidUrlException(super.message);
}

final class ShortUrlNotFoundException extends UrlShortenerException {
  const ShortUrlNotFoundException(this.code)
    : super('No se encontró una URL para el código "$code".');

  final String code;
}

final class ShortUrlExpiredException extends UrlShortenerException {
  const ShortUrlExpiredException(this.code)
    : super('El enlace "$code" ha expirado.');

  final String code;
}

final class CodeGenerationException extends UrlShortenerException {
  const CodeGenerationException([
    super.message = 'No se pudo generar un código único disponible.',
  ]);
}
