import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:safralogic_mobile/core/security/app_lock.dart';
import 'package:safralogic_mobile/core/security/local_auth_authenticator.dart';

class _Authenticator implements DeviceAuthenticator {
  _Authenticator(this.results);

  final List<DeviceAuthResult> results;
  int asked = 0;

  /// Quando preenchido, a resposta só sai quando o teste completar.
  Completer<DeviceAuthResult>? hold;

  @override
  Future<DeviceAuthResult> authenticate() {
    asked++;
    final held = hold;
    if (held != null) return held.future;
    return Future.value(results.removeAt(0));
  }
}

void main() {
  late DateTime now;
  late _Authenticator authenticator;
  late AppLock lock;

  AppLock build(List<DeviceAuthResult> results) {
    authenticator = _Authenticator(results);
    return lock = AppLock(authenticator: authenticator, now: () => now);
  }

  setUp(() => now = DateTime(2026, 11, 5, 12));

  group('abertura do app', () {
    test('nasce trancado: quem abre o app precisa se identificar', () {
      build([]);
      expect(lock.locked, isTrue);
    });

    test('biometria ou senha do aparelho confirmadas destrancam', () async {
      build([DeviceAuthResult.granted]);
      await lock.unlock();
      expect(lock.locked, isFalse);
    });

    test('recusa ou cancelamento mantém trancado e deixa tentar de novo', () async {
      build([DeviceAuthResult.denied, DeviceAuthResult.granted]);

      await lock.unlock();
      expect(lock.locked, isTrue);
      expect(lock.lastAttemptFailed, isTrue);

      await lock.unlock();
      expect(lock.locked, isFalse);
      expect(lock.lastAttemptFailed, isFalse);
    });

    test('aparelho sem trava configurada não prende a pessoa fora', () async {
      build([DeviceAuthResult.unavailable]);
      await lock.unlock();
      expect(lock.locked, isFalse);
    });

    test('pedidos juntos viram um só: a janela do sistema abre uma vez', () async {
      build([]);
      authenticator.hold = Completer();

      final first = lock.unlock();
      final second = lock.unlock();
      authenticator.hold!.complete(DeviceAuthResult.granted);
      await Future.wait([first, second]);

      expect(authenticator.asked, 1);
    });

    test('entrar com usuário e senha destranca sem pedir a biometria', () {
      build([]);
      lock.markUnlocked();
      expect(lock.locked, isFalse);
      expect(authenticator.asked, 0);
    });
  });

  group('volta do segundo plano', () {
    Future<AppLock> unlocked() async {
      build([DeviceAuthResult.granted]);
      await lock.unlock();
      return lock;
    }

    test('antes do intervalo: segue aberto', () async {
      await unlocked();
      lock.didEnterBackground();
      now = now.add(const Duration(seconds: 59));

      expect(lock.didReturn(), isFalse);
      expect(lock.locked, isFalse);
    });

    test('no intervalo ou depois: tranca e pede para se identificar', () async {
      await unlocked();
      lock.didEnterBackground();
      now = now.add(const Duration(seconds: 60));

      expect(lock.didReturn(), isTrue);
      expect(lock.locked, isTrue);
    });

    test('voltar sem ter ido ao segundo plano (janela do sistema) não tranca', () async {
      await unlocked();
      now = now.add(const Duration(hours: 1));

      expect(lock.didReturn(), isFalse);
      expect(lock.locked, isFalse);
    });

    test('a janela da biometria não conta como segundo plano', () async {
      build([]);
      authenticator.hold = Completer();
      final asking = lock.unlock();
      lock.didEnterBackground();
      authenticator.hold!.complete(DeviceAuthResult.granted);
      await asking;
      now = now.add(const Duration(hours: 1));

      expect(lock.didReturn(), isFalse);
      expect(lock.locked, isFalse);
    });

    test('o intervalo vale a cada ida: voltar cedo não adia a próxima', () async {
      await unlocked();
      lock.didEnterBackground();
      now = now.add(const Duration(seconds: 30));
      lock.didReturn();
      lock.didEnterBackground();
      now = now.add(const Duration(seconds: 30));

      expect(lock.didReturn(), isFalse);
      expect(lock.locked, isFalse);
    });
  });

  group('LocalAuthAuthenticator', () {
    LocalAuthAuthenticator over(_FakeLocalAuth fake) => LocalAuthAuthenticator(fake);

    test('aparelho sem suporte a trava: indisponível', () async {
      final result = await over(_FakeLocalAuth(supported: false)).authenticate();
      expect(result, DeviceAuthResult.unavailable);
    });

    test('sem credencial configurada: indisponível', () async {
      final fake = _FakeLocalAuth(
        error: const LocalAuthException(code: LocalAuthExceptionCode.noCredentialsSet),
      );
      expect(await over(fake).authenticate(), DeviceAuthResult.unavailable);
    });

    test('confirmou: liberado; não confirmou: recusado', () async {
      expect(await over(_FakeLocalAuth(ok: true)).authenticate(), DeviceAuthResult.granted);
      expect(await over(_FakeLocalAuth(ok: false)).authenticate(), DeviceAuthResult.denied);
    });

    test('cancelou, bloqueio temporário ou erro do sistema: recusado, nunca liberado', () async {
      for (final code in [
        LocalAuthExceptionCode.userCanceled,
        LocalAuthExceptionCode.temporaryLockout,
        LocalAuthExceptionCode.biometricLockout,
        LocalAuthExceptionCode.deviceError,
      ]) {
        final fake = _FakeLocalAuth(error: LocalAuthException(code: code));
        expect(await over(fake).authenticate(), DeviceAuthResult.denied, reason: code.name);
      }
      final platform = _FakeLocalAuth(platformError: PlatformException(code: 'x'));
      expect(await over(platform).authenticate(), DeviceAuthResult.denied);
    });

    test('pede a biometria ou a senha do aparelho, não só a biometria', () async {
      final fake = _FakeLocalAuth(ok: true);
      await over(fake).authenticate();
      expect(fake.biometricOnly, isFalse);
    });
  });
}

class _FakeLocalAuth extends Fake implements LocalAuthentication {
  _FakeLocalAuth({this.supported = true, this.ok = true, this.error, this.platformError});

  final bool supported;
  final bool ok;
  final LocalAuthException? error;
  final PlatformException? platformError;
  bool? biometricOnly;

  @override
  Future<bool> isDeviceSupported() async => supported;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<Object?> authMessages = const [],
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
  }) async {
    this.biometricOnly = biometricOnly;
    if (error != null) throw error!;
    if (platformError != null) throw platformError!;
    return ok;
  }
}
