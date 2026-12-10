import '../../domain/entities/short_url.dart';
import '../../domain/repositories/url_repository.dart';

final class InMemoryUrlRepository implements UrlRepository {
  final Map<String, ShortUrl> _storage = {};

  @override
  Future<void> save(ShortUrl shortUrl) async {
    _storage[shortUrl.code] = shortUrl;
  }

  @override
  Future<ShortUrl?> findByCode(String code) async {
    return _storage[code];
  }

  @override
  Future<bool> exists(String code) async {
    return _storage.containsKey(code);
  }

  @override
  Future<ShortUrl?> incrementClicks(String code) async {
    final existing = _storage[code];
    if (existing == null) return null;

    final updated = existing.incrementClicks();
    _storage[code] = updated;
    return updated;
  }
}
