import 'package:local_auth/local_auth.dart';

import 'app_lock.dart';

/// [DeviceAuthenticator] sobre o `local_auth`: biometria ou, se não houver ou
/// falhar, a senha, o PIN ou o padrão do aparelho.
class LocalAuthAuthenticator implements DeviceAuthenticator {
  LocalAuthAuthenticator([LocalAuthentication? auth])
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<DeviceAuthResult> authenticate() async {
    try {
      if (!await _auth.isDeviceSupported()) return DeviceAuthResult.unavailable;
      final confirmed = await _auth.authenticate(
        localizedReason: 'Confirme que é você para abrir o SafraLogic.',
      );
      return confirmed ? DeviceAuthResult.granted : DeviceAuthResult.denied;
    } on LocalAuthException catch (e) {
      // Só a falta de trava libera. Qualquer outro erro (cancelou, bloqueio por
      // excesso de tentativas, falha do sistema) mantém trancado: abrir por erro
      // seria abrir para quem não deveria.
      return e.code == LocalAuthExceptionCode.noCredentialsSet
          ? DeviceAuthResult.unavailable
          : DeviceAuthResult.denied;
    } on Exception {
      return DeviceAuthResult.denied;
    }
  }
}
