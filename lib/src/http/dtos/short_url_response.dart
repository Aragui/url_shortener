import '../../domain/entities/short_url.dart';

final class ShortUrlResponse {
  const ShortUrlResponse({
    required this.code,
    required this.shortUrl,
    required this.originalUrl,
    required this.createdAt,
    required this.clicks,
    this.expiresAt,
  });

  factory ShortUrlResponse.fromEntity(ShortUrl entity, {required Uri baseUrl}) {
    final normalizedBase = baseUrl.path.isEmpty || baseUrl.path.endsWith('/')
        ? baseUrl
        : baseUrl.replace(path: '${baseUrl.path}/');

    return ShortUrlResponse(
      code: entity.code,
      shortUrl: normalizedBase.resolve(entity.code).toString(),
      originalUrl: entity.originalUrl.toString(),
      createdAt: entity.createdAt.toUtc().toIso8601String(),
      expiresAt: entity.expiresAt?.toUtc().toIso8601String(),
      clicks: entity.clicks,
    );
  }

  final String code;
  final String shortUrl;
  final String originalUrl;
  final String createdAt;
  final String? expiresAt;
  final int clicks;

  Map<String, dynamic> toJson() => {
    'code': code,
    'short_url': shortUrl,
    'original_url': originalUrl,
    'created_at': createdAt,
    if (expiresAt != null) 'expires_at': expiresAt,
    'clicks': clicks,
  };
}
