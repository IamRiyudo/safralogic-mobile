import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'auth_errors.dart';
import 'token_storage.dart';

export 'auth_errors.dart';

/// Conversa com o backend do SafraLogic: login, renovação, saída e senha.
class AuthService {
  AuthService({TokenStorage? storage, Dio? dio})
      : storage = storage ?? TokenStorage(),
        _dio = dio ??
            Dio(BaseOptions(
              baseUrl: AppConfig.apiBaseUrl,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ));

  final TokenStorage storage;

  /// Dio sem interceptadores: o Spring responde 401 a um Bearer vencido mesmo
  /// em rota pública, então estas chamadas não levam o token da sessão.
  final Dio _dio;

  /// Entra com usuário e senha e guarda a sessão.
  ///
  /// `offlineAccess` pede a sessão longa: o agrônomo fica dias sem sinal e o
  /// app precisa renovar o token quando a conexão voltar.
  Future<void> login({
    required String username,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {
          'username': username,
          'password': password,
          'offlineAccess': true,
        },
      );
      await _saveTokens(response.data!);
    } on DioException catch (e) {
      final userId = _passwordChangeUserId(e);
      if (userId != null) throw PasswordChangeRequiredException(userId);
      if (e.response?.statusCode == 401) throw InvalidCredentialsException();
      throw _toFailure(e);
    }
  }

  /// Código estável que o backend põe no 401 da renovação quando o dono pediu a
  /// limpeza remota depois de este refresh token ter sido emitido.
  static const _remoteWipeCode = 'REMOTE_WIPE_REQUESTED';

  /// Troca o refresh token por um access token novo.
  Future<String> refresh() async {
    final refreshToken = await storage.refreshToken;
    if (refreshToken == null) throw SessionExpiredException();

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/refresh-token',
        data: {'refreshToken': refreshToken},
      );
      return await _saveTokens(response.data!);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401 && _errorCode(e.response?.data) == _remoteWipeCode) {
        throw RemoteWipeRequestedException();
      }
      if (status == 400 || status == 401) throw SessionExpiredException();
      throw OfflineException();
    }
  }

  /// Encerra a sessão no servidor (se houver conexão) e apaga os tokens.
  Future<void> logout() async {
    final refreshToken = await storage.refreshToken;
    if (refreshToken != null) {
      try {
        // Sem Bearer: a rota é pública, e o token vencido daria 401 antes de
        // chegar ao servidor, deixando a sessão viva.
        await _dio.post<void>(
          '/auth/logout',
          data: {'refreshToken': refreshToken},
        );
      } on DioException {
        // Sem sinal: a saída local vale do mesmo jeito.
      }
    }
    await storage.clear();
  }

  /// Pede o código de recuperação por e-mail.
  Future<void> requestPasswordReset(String email) async {
    try {
      await _dio.post<void>('/auth/forgot-password', data: {'email': email});
    } on DioException catch (e) {
      throw _toFailure(e);
    }
  }

  /// Redefine a senha com o código de 6 números que chegou por e-mail.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    try {
      await _dio.post<void>(
        '/auth/reset-password',
        data: {'email': email, 'code': code, 'newPassword': newPassword},
      );
    } on DioException catch (e) {
      throw _toFailure(e);
    }
  }

  /// Primeiro acesso: troca a senha temporária pela definitiva. A rota é
  /// pública, e a senha temporária é a prova de posse da conta.
  Future<void> setPermanentPassword({
    required String userId,
    required String temporaryPassword,
    required String newPassword,
  }) async {
    try {
      await _dio.put<void>(
        '/users/$userId/set-password',
        data: {
          'temporaryPassword': temporaryPassword,
          'newPassword': newPassword,
        },
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw TemporaryPasswordMismatchException();
      }
      throw _toFailure(e);
    }
  }

  Future<String> _saveTokens(Map<String, dynamic> data) async {
    final accessToken = data['accessToken'];
    if (accessToken is! String) throw AuthRequestException();
    final expiresIn = (data['expiresIn'] as num?)?.toInt();
    await storage.save(
      accessToken: accessToken,
      refreshToken: data['refreshToken'] as String?,
      expiresAt: expiresIn == null
          ? null
          : DateTime.now().add(Duration(seconds: expiresIn)),
    );
    return accessToken;
  }

  /// 428 é o aviso de senha temporária, não um erro de credencial.
  String? _passwordChangeUserId(DioException e) {
    final body = e.response?.data;
    if (e.response?.statusCode != 428 || body is! Map) return null;
    return body['userId'] as String?;
  }

  String? _errorCode(Object? body) {
    if (body is! Map) return null;
    final code = body['code'];
    return code is String ? code : null;
  }

  /// O corpo de erro do backend traz `messages`; `message` vem do limite de
  /// tentativas, que responde fora do tradutor de exceções.
  String? _serverMessage(Object? body) {
    if (body is! Map) return null;
    final messages = body['messages'];
    if (messages is List && messages.isNotEmpty && messages.first is String) {
      return messages.first as String;
    }
    final message = body['message'];
    return message is String ? message : null;
  }

  Exception _toFailure(DioException e) {
    final response = e.response;
    if (response == null) return OfflineException();
    if (response.statusCode == 429) return TooManyAttemptsException();
    return AuthRequestException(
      statusCode: response.statusCode,
      serverMessage: _serverMessage(response.data),
    );
  }
}
