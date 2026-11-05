import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/security/app_lock.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/auth/app_lock_gate.dart';

import 'support/fake_backend.dart';

class _Authenticator implements DeviceAuthenticator {
  _Authenticator(this.results);
  final List<DeviceAuthResult> results;
  int asked = 0;

  @override
  Future<DeviceAuthResult> authenticate() async {
    asked++;
    return results.isEmpty ? DeviceAuthResult.granted : results.removeAt(0);
  }
}

void main() {
  late DateTime now;
  late _Authenticator authenticator;
  late AppLock lock;
  late AuthController auth;

  Future<void> open(
    WidgetTester tester, {
    required List<DeviceAuthResult> results,
    bool signedIn = true,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    now = DateTime(2026, 11, 5, 12);
    authenticator = _Authenticator(results);
    lock = AppLock(authenticator: authenticator, now: () => now);
    final service = buildAuthService(FakeBackend((_) => FakeReply(200)));
    if (signedIn) {
      await service.storage.save(accessToken: sampleAccessToken, refreshToken: 'r');
    }
    auth = AuthController(service);
    await tester.runAsync(auth.restore);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => AppLockGate(lock: lock, auth: auth, child: child!),
      home: const Scaffold(body: Text('Conteúdo do app')),
    ));
    await tester.pump();
  }

  testWidgets('logado e trancado: cobre o app e pede a identificação sozinho', (tester) async {
    await open(tester, results: [DeviceAuthResult.denied]);

    expect(authenticator.asked, 1);
    expect(find.text('App bloqueado'), findsOneWidget);
    expect(find.text('Desbloquear'), findsOneWidget);
    expect(find.text('Conteúdo do app').hitTestable(), findsNothing);
  });

  testWidgets('confirmou: a tela de trava some e o app aparece', (tester) async {
    await open(tester, results: [DeviceAuthResult.granted]);
    await tester.pump();

    expect(find.text('App bloqueado'), findsNothing);
    expect(find.text('Conteúdo do app'), findsOneWidget);
  });

  testWidgets('recusou: explica e o botão tenta de novo', (tester) async {
    await open(tester, results: [DeviceAuthResult.denied, DeviceAuthResult.granted]);
    await tester.pump();

    expect(find.textContaining('Não foi possível confirmar'), findsOneWidget);

    await tester.tap(find.text('Desbloquear'));
    await tester.pump();
    await tester.pump();

    expect(authenticator.asked, 2);
    expect(find.text('App bloqueado'), findsNothing);
  });

  testWidgets('a biometria falhou: dá para entrar com a senha da conta, sem apagar nada', (tester) async {
    await open(tester, results: [DeviceAuthResult.denied]);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Entrar com a senha da conta'));
    await tester.pumpAndSettle();

    expect(auth.status, AuthStatus.loggedOut);
    expect(auth.notice, contains('senha'));
  });

  testWidgets('sem sessão (tela de login): não tranca nem pergunta', (tester) async {
    await open(tester, results: [], signedIn: false);

    expect(authenticator.asked, 0);
    expect(find.text('App bloqueado'), findsNothing);
    expect(find.text('Conteúdo do app'), findsOneWidget);
  });

  testWidgets('voltar do segundo plano depois do intervalo tranca de novo e pergunta', (tester) async {
    await open(tester, results: [DeviceAuthResult.granted, DeviceAuthResult.denied]);
    await tester.pump();
    expect(find.text('App bloqueado'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = now.add(const Duration(minutes: 5));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(authenticator.asked, 2);
    expect(find.text('App bloqueado'), findsOneWidget);
  });

  testWidgets('voltar rápido do segundo plano não pede nada', (tester) async {
    await open(tester, results: [DeviceAuthResult.granted]);
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = now.add(const Duration(seconds: 10));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(authenticator.asked, 1);
    expect(find.text('App bloqueado'), findsNothing);
  });

  testWidgets('o login com senha destranca sem perguntar ao aparelho', (tester) async {
    await open(tester, results: [], signedIn: false);
    // O app nasce trancado; entrar com usuário e senha é a identificação.
    expect(lock.locked, isTrue);
    auth = AuthController(
      buildAuthService(FakeBackend((_) => FakeReply(200, loginOk()))),
      onPasswordLogin: lock.markUnlocked,
    );
    await tester.runAsync(() => auth.login(username: 'maria', password: 'Segredo@1'));

    expect(lock.locked, isFalse);
    expect(authenticator.asked, 0);
  });
}
