import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/storage/remote_wipe_handler.dart';

import 'support/fake_backend.dart';

void main() {
  late AuthController auth;
  late List<String> calls;

  Future<void> wipeData() async => calls.add('apagou dados');

  setUp(() async {
    calls = [];
    final service = buildAuthService(FakeBackend((_) => FakeReply(200, loginOk())));
    auth = AuthController(service);
    await service.storage.save(
      accessToken: sampleAccessToken,
      refreshToken: 'r1',
    );
    await auth.restore();
    auth.addListener(() => calls.add('sessão ${auth.status.name}'));
  });

  test('pedido do dono chegou: apaga os dados, limpa os tokens e avisa no login', () async {
    final handler = RemoteWipeHandler(auth: auth, wipeData: wipeData);

    await handler.handle();

    expect(calls, ['apagou dados', 'sessão loggedOut']);
    expect(auth.status, AuthStatus.loggedOut);
    expect(await auth.service.storage.refreshToken, isNull);
    expect(await auth.service.storage.accessToken, isNull);
    expect(auth.error, contains('apagados'));
  });

  test('pedido feito por este aparelho: não apaga os dados, só encerra a sessão', () async {
    final handler = RemoteWipeHandler(auth: auth, wipeData: wipeData);
    await auth.beginOwnWipe();

    await handler.handle();

    expect(calls, ['sessão loggedOut']);
    expect(await auth.service.storage.refreshToken, isNull);
    expect(auth.error, isNull);
    expect(auth.notice, contains('Entre de novo'));
  });

  test('pedido feito por este aparelho e cancelado: o aviso volta a apagar', () async {
    final handler = RemoteWipeHandler(auth: auth, wipeData: wipeData);
    await auth.beginOwnWipe();
    await auth.cancelOwnWipe();

    await handler.handle();

    expect(calls.first, 'apagou dados');
  });

  test('o app fechou depois do pedido: a marca sobrevive e nada é apagado', () async {
    await auth.beginOwnWipe();
    final reopened = AuthController(auth.service);
    await reopened.restore();
    final handler = RemoteWipeHandler(auth: reopened, wipeData: wipeData);

    await handler.handle();

    expect(calls, isNot(contains('apagou dados')));
    expect(reopened.status, AuthStatus.loggedOut);
  });

  test('a marca do próprio pedido não passa para a próxima sessão', () async {
    final handler = RemoteWipeHandler(auth: auth, wipeData: wipeData);
    await auth.beginOwnWipe();
    await handler.handle();
    await auth.login(username: 'maria', password: 'Segredo@1');
    calls.clear();

    await handler.handle();

    expect(calls.first, 'apagou dados');
  });

  test('duas chamadas seguidas apagam uma vez só', () async {
    final handler = RemoteWipeHandler(auth: auth, wipeData: wipeData);

    await Future.wait([handler.handle(), handler.handle()]);

    expect(calls.where((c) => c == 'apagou dados'), hasLength(1));
  });
}
