import '../../domain/entities/short_url.dart';
import '../../domain/repositories/url_repository.dart';

final class InMemoryUrlRepository implements UrlRepository {
  final Map<String, ShortUrl> _storage = {};

  int get length => _storage.length;

  int purgeExpired({DateTime? now, Duration retention = Duration.zero}) {
    if (retention.isNegative) {
      throw ArgumentError.value(
        retention,
        'retention',
        'No puede ser negativa',
      );
    }

    final reference = (now ?? DateTime.now()).toUtc();
    final before = _storage.length;
    _storage.removeWhere((_, shortUrl) {
      final expiresAt = shortUrl.expiresAt;
      if (expiresAt == null) return false;
      return reference.isAfter(expiresAt.add(retention));
    });

    return before - _storage.length;
  }

  @override
  Future<bool> saveIfAbsent(ShortUrl shortUrl) async {
    if (_storage.containsKey(shortUrl.code)) {
      return false;
    }
    _storage[shortUrl.code] = shortUrl;
    return true;
  }

  @override
  Future<ShortUrl?> findByCode(String code) async {
    return _storage[code];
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
