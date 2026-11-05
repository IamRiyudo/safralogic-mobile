import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Tokens da sessão guardados de forma segura no aparelho
/// (Keystore no Android, Keychain no iOS).
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _accessToken = 'access_token';
  static const _refreshToken = 'refresh_token';
  static const _expiresAt = 'access_token_expires_at';

  /// Este aparelho pediu a limpeza dos outros. Fica fora de [clear] e sobrevive ao
  /// app fechar: sem ela, o aviso do servidor apagaria a fila do próprio aparelho.
  static const _ownWipe = 'own_wipe_requested';

  /// Chave do id token de versões antigas do app, apagada junto na saída.
  static const _legacyIdToken = 'id_token';

  Future<void> save({
    required String accessToken,
    String? refreshToken,
    DateTime? expiresAt,
  }) async {
    await _storage.write(key: _accessToken, value: accessToken);
    if (refreshToken != null) {
      await _storage.write(key: _refreshToken, value: refreshToken);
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

  Future<DateTime?> get expiresAt async {
    final value = await _storage.read(key: _expiresAt);
    return value == null ? null : DateTime.tryParse(value);
  }

  Future<void> markOwnWipe() => _storage.write(key: _ownWipe, value: 'true');
  Future<void> clearOwnWipe() => _storage.delete(key: _ownWipe);
  Future<bool> get ownWipeMarked async => await _storage.read(key: _ownWipe) != null;

  Future<void> clear() async {
    await _storage.delete(key: _accessToken);
    await _storage.delete(key: _refreshToken);
    await _storage.delete(key: _legacyIdToken);
    await _storage.delete(key: _expiresAt);
  }
}
