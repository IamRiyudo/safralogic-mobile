/// O servidor recusou a renovação: é preciso entrar de novo.
class SessionExpiredException implements Exception {}

/// O dono da conta pediu a limpeza remota (aparelho perdido): o servidor recusou
/// a renovação com o código `REMOTE_WIPE_REQUESTED`. O app apaga os dados locais.
class RemoteWipeRequestedException implements Exception {}

/// Sem conexão com o servidor (sem sinal, modo avião, backend fora do ar).
class OfflineException implements Exception {}

/// Usuário ou senha não conferem.
class InvalidCredentialsException implements Exception {}

/// Passou do limite de tentativas por minuto do backend.
class TooManyAttemptsException implements Exception {}

/// Primeiro acesso: a senha é temporária e precisa ser trocada.
class PasswordChangeRequiredException implements Exception {
  PasswordChangeRequiredException(this.userId);

  final String userId;
}

/// A senha temporária digitada no primeiro acesso não confere.
class TemporaryPasswordMismatchException implements Exception {}

/// O servidor recusou o pedido por outro motivo.
class AuthRequestException implements Exception {
  AuthRequestException({this.statusCode, this.serverMessage});

  final int? statusCode;
  final String? serverMessage;
}
