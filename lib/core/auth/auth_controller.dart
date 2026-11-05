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
  bool _busy = false;
  String? _error;

  AuthStatus get status => _status;
  AuthUser? get user => _user;
  bool get busy => _busy;
  String? get error => _error;

  /// Na abertura do app: se já existe sessão guardada, entra direto,
  /// mesmo sem sinal. O token é renovado na primeira chamada à API.
  Future<void> restore() async {
    final accessToken = await _service.storage.accessToken;
    final refreshToken = await _service.storage.refreshToken;
    if (accessToken == null || refreshToken == null) {
      _set(AuthStatus.loggedOut);
      return;
    }
    _user = AuthUser.fromTokens(
      accessToken: accessToken,
      idToken: await _service.storage.idToken,
    );
    _set(AuthStatus.loggedIn);
  }

  Future<void> login() async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      await _service.login();
      _user = AuthUser.fromTokens(
        accessToken: (await _service.storage.accessToken)!,
        idToken: await _service.storage.idToken,
      );
      _busy = false;
      _set(AuthStatus.loggedIn);
    } on LoginCancelledException {
      _busy = false;
      notifyListeners();
    } catch (e) {
      debugPrint('Falha no login: $e');
      _busy = false;
      _error = 'Não foi possível entrar. Confira a conexão com o servidor '
          'e tente de novo.';
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await _service.logout();
    _user = null;
    _set(AuthStatus.loggedOut);
  }

  /// Chamado pela API quando o Keycloak recusa a renovação do token.
  Future<void> sessionExpired() async {
    await _service.storage.clear();
    _user = null;
    _error = 'Sua sessão expirou. Entre de novo.';
    _set(AuthStatus.loggedOut);
  }

  void _set(AuthStatus status) {
    _status = status;
    notifyListeners();
  }
}
