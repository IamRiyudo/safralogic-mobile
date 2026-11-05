import 'jwt.dart';

/// Dados do usuário logado, tirados do id token do Keycloak.
class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    required this.roles,
  });

  final String id;
  final String name;
  final String email;
  final List<String> roles;

  String get firstName {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.isEmpty || parts.first.isEmpty ? email : parts.first;
  }

  bool get isAgronomo => roles.contains('AGRONOMO');

  factory AuthUser.fromTokens({required String accessToken, String? idToken}) {
    final id = decodeJwtPayload(idToken ?? accessToken);
    final access = decodeJwtPayload(accessToken);
    final realmAccess = access['realm_access'];
    final roles = realmAccess is Map && realmAccess['roles'] is List
        ? List<String>.from(realmAccess['roles'] as List)
        : const <String>[];

    return AuthUser(
      id: (id['sub'] ?? access['sub'] ?? '') as String,
      name: (id['name'] ?? id['preferred_username'] ?? '') as String,
      email: (id['email'] ?? '') as String,
      roles: roles,
    );
  }
}
