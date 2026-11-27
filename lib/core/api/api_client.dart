import 'package:dio/dio.dart';

import '../auth/auth_service.dart';
import '../config/app_config.dart';

/// Cliente da API do SafraLogic (a mesma do sistema web).
///
/// Põe o token em toda chamada, renova antes de vencer e, se o backend
/// responder 401, renova uma vez e repete a chamada.
class ApiClient {
  ApiClient({
    required this._auth,
    required this._onSessionExpired,
    this._onRemoteWipe,
  }) : dio = Dio(BaseOptions(
          baseUrl: AppConfig.apiBaseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 30),
        )) {
    dio.interceptors.add(QueuedInterceptorsWrapper(
      onRequest: _onRequest,
      onError: _onError,
    ));
  }

  final Dio dio;
  final AuthService _auth;
  final Future<void> Function() _onSessionExpired;

  /// Chamado quando o servidor avisa que o dono pediu a limpeza remota deste
  /// aparelho. Sem ele, o aviso vale como sessão expirada.
  final Future<void> Function()? _onRemoteWipe;

  static const _retried = 'safralogic_retried';

  Future<void> _wipe() => (_onRemoteWipe ?? _onSessionExpired)();

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    var token = await _auth.storage.accessToken;
    final expiresAt = await _auth.storage.expiresAt;
    final vencendo = expiresAt != null &&
        expiresAt.isBefore(DateTime.now().add(const Duration(seconds: 30)));

    if (token != null && vencendo) {
      try {
        token = await _auth.refresh();
      } on SessionExpiredException {
        await _onSessionExpired();
        return handler.reject(DioException(
          requestOptions: options,
          error: SessionExpiredException(),
        ));
      } on RemoteWipeRequestedException {
        await _wipe();
        return handler.reject(DioException(
          requestOptions: options,
          error: RemoteWipeRequestedException(),
        ));
      } on OfflineException {
        // Sem sinal: segue com o token atual; a chamada vai falhar por rede
        // e quem chamou decide o que fazer (por exemplo, usar o dado local).
      }
    }

    // Sem sessão não há o que enviar: o erro é tratado como falta de conexão,
    // e não como sessão expirada, para não avisar quem acabou de sair.
    if (token == null) {
      return handler.reject(DioException.connectionError(
        requestOptions: options,
        reason: 'Sem sessão',
      ));
    }

    options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  Future<void> _onError(
    DioException error,
    ErrorInterceptorHandler handler,
  ) async {
    final options = error.requestOptions;
    if (error.response?.statusCode != 401 || options.extra[_retried] == true) {
      return handler.next(error);
    }

    try {
      final token = await _auth.refresh();
      options.extra[_retried] = true;
      options.headers['Authorization'] = 'Bearer $token';
      final data = options.data;
      if (data is FormData) options.data = data.clone();
      // A repetição sai por um clone sem interceptadores: dentro do onError de
      // um QueuedInterceptor, o erro dela ficaria na fila que este método segura,
      // e a API inteira pararia de responder.
      final response =
          await dio.clone(interceptors: Interceptors()).fetch<dynamic>(options);
      handler.resolve(response);
    } on SessionExpiredException {
      await _onSessionExpired();
      handler.next(error);
    } on RemoteWipeRequestedException {
      await _wipe();
      handler.next(error);
    } on OfflineException {
      handler.next(error);
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}

/// O servidor respondeu 404: o registro não existe (mais).
bool isNotFoundError(Object error) =>
    error is DioException && error.response?.statusCode == 404;

/// Erro de rede (sem sinal, servidor fora do ar), não erro do servidor.
bool isNetworkError(Object error) {
  if (error is! DioException) return false;
  return switch (error.type) {
    DioExceptionType.connectionError ||
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout =>
      true,
    _ => false,
  };
}
