import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/auth/auth_service.dart';

import 'package:safralogic_mobile/core/auth/auth_controller.dart';

import 'support/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late AuthService service;

  void build(FakeHandler handler) {
    backend = FakeBackend(handler);
    service = buildAuthService(backend);
  }

  void buildOffline() {
    backend = FakeBackend.offline();
    service = buildAuthService(backend);
  }

  group('login', () {
    test('pede sessão longa (offlineAccess) e guarda os tokens', () async {
      build((_) => FakeReply(200, loginOk()));

      await service.login(username: 'maria', password: 'Segredo@1');

      expect(backend.last.path, '/auth/login');
      expect(backend.last.body, {
        'username': 'maria',
        'password': 'Segredo@1',
        'offlineAccess': true,
      });
      expect(await service.storage.accessToken, sampleAccessToken);
      expect(await service.storage.refreshToken, 'refresh-1');
      final expiresAt = await service.storage.expiresAt;
      expect(expiresAt, isNotNull);
      expect(
        expiresAt!.difference(DateTime.now()).inSeconds,
        inInclusiveRange(290, 300),
      );
    });

    test('401 vira InvalidCredentialsException e não guarda nada', () async {
      build((_) => FakeReply(401, {'message': 'Bad credentials'}));

      await expectLater(
        service.login(username: 'maria', password: 'errada'),
        throwsA(isA<InvalidCredentialsException>()),
      );
      expect(await service.storage.accessToken, isNull);
    });

    test('428 com userId vira PasswordChangeRequiredException', () async {
      build((_) => FakeReply(428, {'userId': 'u-42'}));

      await expectLater(
        service.login(username: 'maria', password: 'Temp@123'),
        throwsA(isA<PasswordChangeRequiredException>()
            .having((e) => e.userId, 'userId', 'u-42')),
      );
      expect(await service.storage.accessToken, isNull);
    });

    test('428 sem userId não vira troca de senha', () async {
      build((_) => FakeReply(428, {'message': 'x'}));

      await expectLater(
        service.login(username: 'maria', password: 'Temp@123'),
        throwsA(isA<AuthRequestException>()
            .having((e) => e.statusCode, 'statusCode', 428)),
      );
    });

    test('429 vira TooManyAttemptsException', () async {
      build((_) => FakeReply(429));

      await expectLater(
        service.login(username: 'maria', password: 'x'),
        throwsA(isA<TooManyAttemptsException>()),
      );
    });

    test('sem conexão vira OfflineException', () async {
      buildOffline();

      await expectLater(
        service.login(username: 'maria', password: 'x'),
        throwsA(isA<OfflineException>()),
      );
    });

    test('500 com mensagem vira AuthRequestException com o texto do servidor',
        () async {
      build((_) => FakeReply(500, {'message': 'Falha interna'}));

      await expectLater(
        service.login(username: 'maria', password: 'x'),
        throwsA(isA<AuthRequestException>()
            .having((e) => e.statusCode, 'statusCode', 500)
            .having((e) => e.serverMessage, 'serverMessage', 'Falha interna')),
      );
    });
  });

  group('refresh', () {
    Future<void> signedIn() async {
      await service.storage.save(
        accessToken: 'velho',
        refreshToken: 'refresh-velho',
      );
    }

    test('troca o refresh token e guarda o novo par', () async {
      build((_) => FakeReply(200, loginOk()));
      await signedIn();

      final token = await service.refresh();

      expect(token, sampleAccessToken);
      expect(backend.last.path, '/auth/refresh-token');
      expect(backend.last.body, {'refreshToken': 'refresh-velho'});
      expect(await service.storage.refreshToken, 'refresh-1');
    });

    for (final status in [400, 401]) {
      test('$status vira SessionExpiredException', () async {
        build((_) => FakeReply(status, {'message': 'invalid_grant'}));
        await signedIn();

        await expectLater(
          service.refresh(),
          throwsA(isA<SessionExpiredException>()),
        );
      });
    }

    test('401 com REMOTE_WIPE_REQUESTED vira RemoteWipeRequestedException', () async {
      build((_) => FakeReply(401, {
            'code': 'REMOTE_WIPE_REQUESTED',
            'messages': ['Limpeza remota solicitada para esta conta'],
          }));
      await signedIn();

      await expectLater(
        service.refresh(),
        throwsA(isA<RemoteWipeRequestedException>()),
      );
    });

    test('400 com outro código continua sendo sessão expirada', () async {
      build((_) => FakeReply(401, {'code': 'OUTRO_CODIGO'}));
      await signedIn();

      await expectLater(
        service.refresh(),
        throwsA(isA<SessionExpiredException>()),
      );
    });

    test('sem rede vira OfflineException e mantém a sessão', () async {
      buildOffline();
      await signedIn();

      await expectLater(service.refresh(), throwsA(isA<OfflineException>()));
      expect(await service.storage.refreshToken, 'refresh-velho');
    });

    test('500 do servidor também não derruba a sessão (OfflineException)',
        () async {
      build((_) => FakeReply(500));
      await signedIn();

      await expectLater(service.refresh(), throwsA(isA<OfflineException>()));
      expect(await service.storage.refreshToken, 'refresh-velho');
    });

    test('sem refresh token guardado vira SessionExpiredException', () async {
      build((_) => FakeReply(200, loginOk()));

      await expectLater(
        service.refresh(),
        throwsA(isA<SessionExpiredException>()),
      );
      expect(backend.requests, isEmpty);
    });
  });

  group('logout', () {
    Future<void> signedIn() => service.storage.save(
          accessToken: 'acesso',
          refreshToken: 'refresh',
          expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        );

    Future<void> expectCleared() async {
      expect(await service.storage.accessToken, isNull);
      expect(await service.storage.refreshToken, isNull);
      expect(await service.storage.expiresAt, isNull);
    }

    test('avisa o servidor e apaga os tokens', () async {
      build((_) => FakeReply(204));
      await signedIn();

      await service.logout();

      expect(backend.last.path, '/auth/logout');
      expect(backend.last.body, {'refreshToken': 'refresh'});
      await expectCleared();
    });

    test('apaga os tokens mesmo sem rede', () async {
      buildOffline();
      await signedIn();

      await service.logout();

      await expectCleared();
    });

    test('apaga os tokens mesmo se o servidor recusar', () async {
      build((_) => FakeReply(401));
      await signedIn();

      await service.logout();

      await expectCleared();
    });
  });

  group('recuperação de senha', () {
    test('forgot-password manda o e-mail', () async {
      build((_) => FakeReply(200));

      await service.requestPasswordReset('maria@fazenda.com.br');

      expect(backend.last.path, '/auth/forgot-password');
      expect(backend.last.body, {'email': 'maria@fazenda.com.br'});
    });

    test('forgot-password com 429 vira TooManyAttemptsException', () async {
      build((_) => FakeReply(429));

      await expectLater(
        service.requestPasswordReset('maria@fazenda.com.br'),
        throwsA(isA<TooManyAttemptsException>()),
      );
    });

    test('forgot-password sem rede vira OfflineException', () async {
      buildOffline();

      await expectLater(
        service.requestPasswordReset('maria@fazenda.com.br'),
        throwsA(isA<OfflineException>()),
      );
    });

    test('reset-password manda e-mail, código e senha nova', () async {
      build((_) => FakeReply(200));

      await service.resetPassword(
        email: 'maria@fazenda.com.br',
        code: '123456',
        newPassword: 'Nova@1234',
      );

      expect(backend.last.path, '/auth/reset-password');
      expect(backend.last.body, {
        'email': 'maria@fazenda.com.br',
        'code': '123456',
        'newPassword': 'Nova@1234',
      });
    });

    test('reset-password com código errado traz o status e a mensagem',
        () async {
      build((_) => FakeReply(400, {'message': 'Código inválido'}));

      await expectLater(
        service.resetPassword(
          email: 'maria@fazenda.com.br',
          code: '000000',
          newPassword: 'Nova@1234',
        ),
        throwsA(isA<AuthRequestException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e.serverMessage, 'serverMessage', 'Código inválido')),
      );
    });
  });

  group('primeiro acesso (set-password)', () {
    test('manda a senha temporária e a definitiva para o usuário certo',
        () async {
      build((_) => FakeReply(200));

      await service.setPermanentPassword(
        userId: 'u-42',
        temporaryPassword: 'Temp@123',
        newPassword: 'Nova@1234',
      );

      expect(backend.last.method, 'PUT');
      expect(backend.last.path, '/users/u-42/set-password');
      expect(backend.last.body, {
        'temporaryPassword': 'Temp@123',
        'newPassword': 'Nova@1234',
      });
    });

    test('401 vira TemporaryPasswordMismatchException', () async {
      build((_) => FakeReply(401));

      await expectLater(
        service.setPermanentPassword(
          userId: 'u-42',
          temporaryPassword: 'errada',
          newPassword: 'Nova@1234',
        ),
        throwsA(isA<TemporaryPasswordMismatchException>()),
      );
    });

    test('sem rede vira OfflineException', () async {
      buildOffline();

      await expectLater(
        service.setPermanentPassword(
          userId: 'u-42',
          temporaryPassword: 'Temp@123',
          newPassword: 'Nova@1234',
        ),
        throwsA(isA<OfflineException>()),
      );
    });
  });

  test('mostra o texto de messages, o formato real do erro do backend', () async {
    final backend = FakeBackend((_) => FakeReply(400, {
          'status': 400,
          'error': 'Bad Request',
          'messages': ['O código de recuperação informado é inválido ou expirado.'],
          'path': '/api/v1/auth/reset-password',
        }));
    final service = buildAuthService(backend);

    await expectLater(
      service.resetPassword(email: 'a@b.com', code: '111111', newPassword: 'abcdef'),
      throwsA(isA<AuthRequestException>().having(
        (e) => e.serverMessage,
        'mensagem',
        'O código de recuperação informado é inválido ou expirado.',
      )),
    );
  });

  test('senha trocada volta ao login com o aviso e sem sessão', () async {
    final service = buildAuthService(FakeBackend((_) => FakeReply(200)));
    await service.storage.save(accessToken: sampleAccessToken, refreshToken: 'r');
    final auth = AuthController(service);
    await auth.restore();

    await auth.passwordChanged();

    expect(auth.status, AuthStatus.loggedOut);
    expect(auth.notice, 'Senha trocada. Entre com a nova senha.');
    expect(await service.storage.refreshToken, isNull);
  });
}
