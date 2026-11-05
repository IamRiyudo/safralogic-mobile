import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Tokens do Keycloak guardados de forma segura no aparelho
/// (Keystore no Android, Keychain no iOS).
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _accessToken = 'access_token';
  static const _refreshToken = 'refresh_token';
  static const _idToken = 'id_token';
  static const _expiresAt = 'access_token_expires_at';

  Future<void> save({
    required String accessToken,
    String? refreshToken,
    String? idToken,
    DateTime? expiresAt,
  }) async {
    await _storage.write(key: _accessToken, value: accessToken);
    if (refreshToken != null) {
      await _storage.write(key: _refreshToken, value: refreshToken);
    }
    if (idToken != null) {
      await _storage.write(key: _idToken, value: idToken);
    }
    if (expiresAt != null) {
      await _storage.write(
        key: _expiresAt,
        value: expiresAt.toUtc().toIso8601String(),
      );
    }
  }

  Future<String?> get accessToken => _storage.read(key: _accessToken);
  Future<String?> get refreshToken => _storage.read(key: _refreshToken);
  Future<String?> get idToken => _storage.read(key: _idToken);

  Future<DateTime?> get expiresAt async {
    final value = await _storage.read(key: _expiresAt);
    return value == null ? null : DateTime.tryParse(value);
  }

  Future<void> clear() async {
    await _storage.delete(key: _accessToken);
    await _storage.delete(key: _refreshToken);
    await _storage.delete(key: _idToken);
    await _storage.delete(key: _expiresAt);
  }
}
