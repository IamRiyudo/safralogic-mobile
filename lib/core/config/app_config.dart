/// Endereços do backend e do Keycloak.
///
/// Os valores padrão usam `localhost` porque, no desenvolvimento, o celular ou
/// o emulador alcança o PC pelo `adb reverse`:
///   adb reverse tcp:8092 tcp:8092   (API)
///   adb reverse tcp:8081 tcp:8081   (Keycloak)
/// Assim o token sai com o mesmo emissor (issuer) que o backend espera.
///
/// Para apontar para outro servidor, use --dart-define, por exemplo:
///   flutter run --dart-define=API_BASE_URL=https://api.exemplo.com/api/v1
class AppConfig {
  const AppConfig._();

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8092/api/v1',
  );

  static const keycloakUrl = String.fromEnvironment(
    'KEYCLOAK_URL',
    defaultValue: 'http://localhost:8081',
  );

  static const realm = String.fromEnvironment(
    'KEYCLOAK_REALM',
    defaultValue: 'safralogic-realm',
  );

  /// Client público do app no Keycloak (fluxo de código com PKCE).
  static const clientId = String.fromEnvironment(
    'KEYCLOAK_CLIENT_ID',
    defaultValue: 'safralogic-mobile',
  );

  /// Precisa bater com o "Valid redirect URIs" do client no Keycloak e com o
  /// appAuthRedirectScheme do Android e o CFBundleURLSchemes do iOS.
  static const redirectUrl = 'br.com.safralogic.mobile:/oauthredirect';

  static const scopes = ['openid', 'profile', 'email', 'offline_access'];

  static String get _oidc => '$keycloakUrl/realms/$realm/protocol/openid-connect';
  static String get authorizationEndpoint => '$_oidc/auth';
  static String get tokenEndpoint => '$_oidc/token';
  static String get logoutEndpoint => '$_oidc/logout';

  /// Keycloak local roda em http; em produção será https.
  static bool get keycloakIsHttp => keycloakUrl.startsWith('http://');
}
