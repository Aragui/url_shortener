final class CreateShortUrlRequest {
  const CreateShortUrlRequest({required this.url, this.ttl});

  static const maxUrlLength = 2048;

  factory CreateShortUrlRequest.fromJson(Map<String, dynamic> json) {
    final rawUrl = json['url'];
    if (rawUrl is! String || rawUrl.trim().isEmpty) {
      throw const FormatException(
        'El campo "url" es obligatorio y debe ser una cadena no vacía.',
      );
    }

    final trimmedUrl = rawUrl.trim();
    if (trimmedUrl.length > maxUrlLength) {
      throw const FormatException(
        'El campo "url" supera la longitud máxima permitida ($maxUrlLength caracteres).',
      );
    }

    final parsedUri = Uri.tryParse(trimmedUrl);
    if (parsedUri == null || !parsedUri.hasScheme) {
      throw const FormatException('El campo "url" no es una URI válida.');
    }

    final rawTtl = json['ttl_seconds'];
    if (rawTtl != null && (rawTtl is! int || rawTtl <= 0)) {
      throw const FormatException(
        'El campo "ttl_seconds" debe ser un entero positivo.',
      );
    }

    return CreateShortUrlRequest(
      url: parsedUri,
      ttl: rawTtl is int ? Duration(seconds: rawTtl) : null,
    );
  }

  final Uri url;
  final Duration? ttl;
}
