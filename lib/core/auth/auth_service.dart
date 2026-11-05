import 'package:dio/dio.dart';
import 'package:flutter_appauth/flutter_appauth.dart';

import '../config/app_config.dart';
import 'token_storage.dart';

/// O agrônomo fechou a página de login sem entrar.
class LoginCancelledException implements Exception {}

/// O Keycloak recusou o refresh token: é preciso entrar de novo.
class SessionExpiredException implements Exception {}

/// Sem conexão com o servidor (sem sinal, modo avião, backend fora do ar).
class OfflineException implements Exception {}

/// Conversa com o Keycloak: login com PKCE, renovação e saída.
class AuthService {
  AuthService({
    TokenStorage? storage,
    FlutterAppAuth? appAuth,
    Dio? dio,
  })  : storage = storage ?? TokenStorage(),
        _appAuth = appAuth ?? const FlutterAppAuth(),
        _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ));

  final TokenStorage storage;
  final FlutterAppAuth _appAuth;

  /// Dio sem interceptadores, só para falar com o Keycloak.
  final Dio _dio;

  /// Abre a página de login do Keycloak no navegador do aparelho
  /// (fluxo de código de autorização com PKCE) e guarda os tokens.
  Future<void> login() async {
    try {
      final result = await _appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          AppConfig.clientId,
          AppConfig.redirectUrl,
          serviceConfiguration: AuthorizationServiceConfiguration(
            authorizationEndpoint: AppConfig.authorizationEndpoint,
            tokenEndpoint: AppConfig.tokenEndpoint,
            endSessionEndpoint: AppConfig.logoutEndpoint,
          ),
          scopes: AppConfig.scopes,
          // Sempre pede usuário e senha, mesmo se o navegador lembrar a sessão.
          promptValues: const ['login'],
          allowInsecureConnections: AppConfig.keycloakIsHttp,
        ),
      );

      final accessToken = result.accessToken;
      if (accessToken == null) {
        throw StateError('O Keycloak não devolveu o access token.');
      }
      await storage.save(
        accessToken: accessToken,
        refreshToken: result.refreshToken,
        idToken: result.idToken,
        expiresAt: result.accessTokenExpirationDateTime,
      );
    } on FlutterAppAuthUserCancelledException {
      throw LoginCancelledException();
    }
  }

  /// Troca o refresh token por um access token novo.
  Future<String> refresh() async {
    final refreshToken = await storage.refreshToken;
    if (refreshToken == null) throw SessionExpiredException();

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        AppConfig.tokenEndpoint,
        data: {
          'grant_type': 'refresh_token',
          'client_id': AppConfig.clientId,
          'refresh_token': refreshToken,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final data = response.data!;
      final accessToken = data['access_token'] as String;
      final expiresIn = data['expires_in'] as int?;
      await storage.save(
        accessToken: accessToken,
        refreshToken: data['refresh_token'] as String?,
        idToken: data['id_token'] as String?,
        expiresAt: expiresIn == null
            ? null
            : DateTime.now().add(Duration(seconds: expiresIn)),
      );
      return accessToken;
    } on DioException catch (e) {
      // 400 invalid_grant = refresh token vencido ou revogado.
      if (e.response?.statusCode == 400 || e.response?.statusCode == 401) {
        throw SessionExpiredException();
      }
      throw OfflineException();
    }
  }

  /// Encerra a sessão no Keycloak (se houver conexão) e apaga os tokens.
  Future<void> logout() async {
    final refreshToken = await storage.refreshToken;
    if (refreshToken != null) {
      try {
        await _dio.post<void>(
          AppConfig.logoutEndpoint,
          data: {
            'client_id': AppConfig.clientId,
            'refresh_token': refreshToken,
          },
          options: Options(contentType: Headers.formUrlEncodedContentType),
        );
      } on DioException {
        // Sem sinal: a saída local vale do mesmo jeito.
      }
    }
    await storage.clear();
  }
}
