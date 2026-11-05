import '../auth/auth_controller.dart';

/// Reação ao aviso `REMOTE_WIPE_REQUESTED` (aparelho perdido): apaga os dados da
/// conta e devolve o app ao login com o aviso.
///
/// O aparelho que fez o próprio pedido (Meu perfil) recebe o mesmo aviso no
/// próximo contato, porque o servidor encerra todas as sessões, a dele
/// inclusive. Esse não apaga nada: o dono está com ele, e as pendências ainda
/// não enviadas seguem na fila para o novo login.
class RemoteWipeHandler {
  RemoteWipeHandler({required this.auth, required this.wipeData});

  final AuthController auth;

  /// Apaga fotos pendentes, banco, chave e pasta da conta.
  final Future<void> Function() wipeData;

  Future<void>? _running;

  /// Várias chamadas da API podem receber o aviso ao mesmo tempo: apaga uma vez.
  Future<void> handle() => _running ??= _run().whenComplete(() => _running = null);

  Future<void> _run() async {
    if (await auth.ownWipeRequested) {
      await auth.ownWipeDone();
      return;
    }
    await wipeData();
    await auth.remoteWipeReceived();
  }
}
