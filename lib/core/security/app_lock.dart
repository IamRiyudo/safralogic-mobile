import 'package:flutter/foundation.dart';

/// Resposta do aparelho ao pedido de identificação.
enum DeviceAuthResult {
  /// Biometria ou senha do aparelho confirmadas.
  granted,

  /// Cancelou, errou, ficou bloqueado ou o sistema falhou: segue trancado.
  denied,

  /// O aparelho não tem nenhuma trava configurada (sem biometria, PIN, padrão
  /// ou senha). Não há como pedir identificação.
  unavailable,
}

/// Quem pergunta ao aparelho "é você?". Trocável em teste.
abstract interface class DeviceAuthenticator {
  Future<DeviceAuthResult> authenticate();
}

/// Trava do app: pede a biometria ou a senha do aparelho ao abrir e ao voltar do
/// segundo plano depois de [grace]. Tudo local, funciona sem sinal.
///
/// Aparelho sem trava configurada ([DeviceAuthResult.unavailable]) abre direto.
/// Prender a pessoa fora seria pior que a falta da trava: o agrônomo fica dias
/// sem sinal, sem como entrar de novo nem pedir ajuda, e o app não consegue
/// criar uma trava que o sistema não tem. Quem pega um aparelho sem trava já
/// abre o resto dele; o que protege os dados nesse caso é o banco cifrado e a
/// limpeza remota.
class AppLock extends ChangeNotifier {
  AppLock({
    required this._authenticator,
    DateTime Function()? now,
    this.grace = const Duration(seconds: 60),
  }) : _now = now ?? DateTime.now;

  final DeviceAuthenticator _authenticator;
  final DateTime Function() _now;

  /// Tempo no segundo plano a partir do qual a volta pede identificação. Cobre a
  /// câmera e o seletor de arquivos, que tiram o app da frente por instantes.
  final Duration grace;

  bool _locked = true;
  bool _lastAttemptFailed = false;
  DateTime? _backgroundAt;
  Future<void>? _asking;

  bool get locked => _locked;

  /// A janela do sistema está aberta.
  bool get authenticating => _asking != null;

  /// A última tentativa não destrancou: a tela explica e deixa tentar de novo.
  bool get lastAttemptFailed => _lastAttemptFailed;

  /// Pede a identificação. Chamadas juntas viram uma só.
  Future<void> unlock() {
    if (!_locked) return Future.value();
    final running = _asking;
    if (running != null) return running;
    final asking = _asking = _ask().whenComplete(() {
      _asking = null;
      notifyListeners();
    });
    notifyListeners();
    return asking;
  }

  Future<void> _ask() async {
    final result = await _authenticator.authenticate();
    _lastAttemptFailed = result == DeviceAuthResult.denied;
    if (result != DeviceAuthResult.denied) _locked = false;
  }

  /// A pessoa acabou de entrar com usuário e senha: já se identificou.
  void markUnlocked() {
    _locked = false;
    _lastAttemptFailed = false;
    _backgroundAt = null;
    notifyListeners();
  }

  void didEnterBackground() {
    // A própria janela da biometria pode tirar o app da frente: não conta.
    if (authenticating) return;
    _backgroundAt = _now();
  }

  /// Devolve `true` quando a volta trancou o app e a tela deve pedir a identificação.
  bool didReturn() {
    final since = _backgroundAt;
    _backgroundAt = null;
    if (since == null || _locked) return false;
    if (_now().difference(since) < grace) return false;
    _locked = true;
    _lastAttemptFailed = false;
    notifyListeners();
    return true;
  }
}
