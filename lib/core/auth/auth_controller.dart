import 'package:flutter/foundation.dart';

import 'auth_service.dart';
import 'auth_user.dart';

enum AuthStatus { checking, loggedOut, loggedIn }

/// Estado do login, observado pelas telas.
class AuthController extends ChangeNotifier {
  AuthController(this._service);

  final AuthService _service;

  AuthStatus _status = AuthStatus.checking;
  AuthUser? _user;
  String? _error;
  String? _notice;

  AuthStatus get status => _status;
  AuthUser? get user => _user;

  /// Conta dentro do app, ou nada enquanto ninguém estiver logado.
  String? get accountId => _status == AuthStatus.loggedIn ? _user?.id : null;

  /// Aviso que vem de fora do formulário: a sessão que expirou.
  String? get error => _error;

  /// Aviso positivo mostrado no login, como o da senha trocada.
  String? get notice => _notice;

  /// As telas de senha falam direto com o serviço: não mudam a sessão.
  AuthService get service => _service;

  /// Na abertura do app: se já existe sessão guardada, entra direto,
  /// mesmo sem sinal. O token é renovado na primeira chamada à API.
  Future<void> restore() async {
    try {
      final accessToken = await _service.storage.accessToken;
      final refreshToken = await _service.storage.refreshToken;
      if (accessToken == null || refreshToken == null) {
        _set(AuthStatus.loggedOut);
        return;
      }
      _user = AuthUser.fromTokens(accessToken: accessToken);
      _set(AuthStatus.loggedIn);
    } on Exception catch (e) {
      // Cofre ilegível não pode deixar o app preso na abertura.
      debugPrint('Falha ao ler a sessão: ${e.runtimeType}');
      _set(AuthStatus.loggedOut);
    }
  }

  /// Entra com usuário e senha. Quem chama trata as exceções do [AuthService],
  /// porque cada uma leva a um aviso ou a uma tela diferente.
  Future<void> login({
    required String username,
    required String password,
  }) async {
    _error = null;
    _notice = null;
    await _service.login(username: username, password: password);
    _user = AuthUser.fromTokens(
      accessToken: (await _service.storage.accessToken)!,
    );
    _set(AuthStatus.loggedIn);
  }

  Future<void> logout() async {
    await _service.logout();
    _user = null;
    _error = null;
    _set(AuthStatus.loggedOut);
  }

  /// A troca de senha encerra as sessões no servidor: volta ao login agora.
  Future<void> passwordChanged() async {
    await _service.storage.clear();
    _user = null;
    _error = null;
    _notice = 'Senha trocada. Entre com a nova senha.';
    _set(AuthStatus.loggedOut);
  }

  /// Chamado pela API quando o servidor recusa a renovação do token.
  Future<void> sessionExpired() async {
    await _service.storage.clear();
    _user = null;
    _error = 'Sua sessão expirou. Entre novamente.';
    _set(AuthStatus.loggedOut);
  }

  void _set(AuthStatus status) {
    _status = status;
    notifyListeners();
  }
}
