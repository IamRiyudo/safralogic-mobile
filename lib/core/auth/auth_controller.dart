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

  AuthStatus get status => _status;
  AuthUser? get user => _user;

  /// Aviso que vem de fora do formulário: a sessão que expirou.
  String? get error => _error;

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
