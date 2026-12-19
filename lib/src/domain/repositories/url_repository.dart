import '../entities/short_url.dart';

abstract interface class UrlRepository {
  Future<bool> saveIfAbsent(ShortUrl shortUrl);

  Future<ShortUrl?> findByCode(String code);

  Future<ShortUrl?> incrementClicks(String code);
}
