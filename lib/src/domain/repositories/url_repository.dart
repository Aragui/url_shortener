import '../entities/short_url.dart';

abstract interface class UrlRepository {
  Future<void> save(ShortUrl shortUrl);

  Future<ShortUrl?> findByCode(String code);

  Future<bool> exists(String code);

  Future<ShortUrl?> incrementClicks(String code);
}
