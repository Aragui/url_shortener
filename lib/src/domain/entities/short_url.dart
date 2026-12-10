final class ShortUrl {
  const ShortUrl({
    required this.code,
    required this.originalUrl,
    required this.createdAt,
    this.expiresAt,
    this.clicks = 0,
  });

  factory ShortUrl.create({
    required String code,
    required Uri originalUrl,
    DateTime? now,
    Duration? ttl,
  }) {
    if (code.trim().isEmpty) {
      throw ArgumentError.value(code, 'code', 'El código no puede estar vacio');
    }
    if (originalUrl.scheme != 'http' && originalUrl.scheme != 'https') {
      throw ArgumentError.value(
        originalUrl,
        'originalUrl',
        'Solo se permiten URLs http o https',
      );
    }

    final created = (now ?? DateTime.now()).toUtc();
    return ShortUrl(
      code: code,
      originalUrl: originalUrl,
      createdAt: created,
      expiresAt: ttl != null ? created.add(ttl) : null,
    );
  }

  final String code;
  final Uri originalUrl;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final int clicks;

  bool isExpired([DateTime? now]) {
    final expires = expiresAt;
    if (expires == null) return false;

    return (now ?? DateTime.now().toUtc()).isAfter(expires);
  }

  ShortUrl copyWith({
    String? code,
    Uri? originalUrl,
    DateTime? createdAt,
    DateTime? expiresAt,
    int? clicks,
  }) {
    return ShortUrl(
      code: code ?? this.code,
      originalUrl: originalUrl ?? this.originalUrl,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      clicks: clicks ?? this.clicks,
    );
  }

  ShortUrl incrementClicks() => copyWith(clicks: clicks + 1);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShortUrl &&
          runtimeType == other.runtimeType &&
          code == other.code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() =>
      'ShortUrl(code: $code, originalUrl: $originalUrl, clicks: $clicks)';
}
