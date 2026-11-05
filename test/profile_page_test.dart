import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/auth/auth_user.dart';
import 'package:safralogic_mobile/features/profile/profile_page.dart';

import 'support/biblioteca_support.dart';
import 'support/fake_backend.dart';
import 'support/local_support.dart';

const _user = AuthUser(id: 'u-1', name: 'Maria Souza', email: 'maria@exemplo.com', roles: ['AGRONOMO']);

Dio _dio(FakeBackend backend) => Dio(BaseOptions(baseUrl: 'http://fake.test'))..httpClientAdapter = backend;

Future<void> _open(WidgetTester tester, TestLocal local, FakeBackend backend, {bool offline = false}) async {
  await pumpWithLocal(tester, const ProfilePage(), local, offline: offline, user: _user, dio: _dio(backend));
  await tester.pump();
}

void main() {
  late TestLocal local;
  setUp(() => local = TestLocal());
  tearDown(() => local.close());

  testWidgets('nome, papel e e-mail vêm do token, sem pedido ao servidor', (tester) async {
    final backend = FakeBackend((r) => FakeReply(500));
    await _open(tester, local, backend, offline: true);

    expect(find.text('Maria Souza, agrônomo'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'maria@exemplo.com'), findsOneWidget);
    expect(backend.requests, isEmpty);
  });

  testWidgets('sem sinal conhecido: trocar o e-mail avisa na hora e não envia nem enfileira', (tester) async {
    final backend = FakeBackend((r) => FakeReply(204));
    await _open(tester, local, backend, offline: true);

    await tester.enterText(find.widgetWithText(TextField, 'maria@exemplo.com'), 'nova@exemplo.com');
    await tester.pump();
    await tester.tap(find.text('Salvar e-mail'));
    await tester.pump();

    expect(find.textContaining('Sem sinal. Trocar o e-mail precisa de conexão'), findsOneWidget);
    expect(backend.requests, isEmpty);
    expect(await local.outbox(), isEmpty);
  });

  testWidgets('sem sinal conhecido: trocar a senha explica que ela não fica na fila', (tester) async {
    final backend = FakeBackend((r) => FakeReply(204));
    final auth = await pumpWithLocal(tester, const ProfilePage(), local, offline: true, user: _user, dio: _dio(backend));
    await tester.pump();

    final fields = find.byType(TextField);
    await tester.ensureVisible(fields.at(1));
    await tester.enterText(fields.at(1), 'Senha@Atual1');
    await tester.enterText(fields.at(2), 'Senha@Nova123');
    await tester.enterText(fields.at(3), 'Senha@Nova123');
    await tester.ensureVisible(find.text('Trocar senha'));
    await tester.tap(find.text('Trocar senha'));
    await tester.pump();

    expect(find.textContaining('a senha nunca é guardada no aparelho'), findsOneWidget);
    expect(backend.requests, isEmpty);
    expect(await local.outbox(), isEmpty);
    expect(auth.passwordChangedCalled, isFalse);
  });

  testWidgets('a conexão cai no meio do pedido: mesma mensagem clara, e a pessoa pode tentar de novo', (tester) async {
    final backend = FakeBackend((r) => throw StateError('offline'));
    await _open(tester, local, backend);

    await tester.enterText(find.widgetWithText(TextField, 'maria@exemplo.com'), 'nova@exemplo.com');
    await tester.pump();
    await tester.tap(find.text('Salvar e-mail'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.textContaining('Sem sinal. Trocar o e-mail precisa de conexão'), findsOneWidget);
    expect(await local.outbox(), isEmpty);
  });

  testWidgets('com sinal, o e-mail vai direto ao servidor', (tester) async {
    final backend = FakeBackend((r) => FakeReply(204));
    await _open(tester, local, backend);

    await tester.enterText(find.widgetWithText(TextField, 'maria@exemplo.com'), 'nova@exemplo.com');
    await tester.pump();
    await tester.tap(find.text('Salvar e-mail'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(backend.requests.single.method, 'PUT');
    expect(backend.requests.single.path, '/users/u-1/email');
    expect(backend.requests.single.body, {'email': 'nova@exemplo.com'});
  });
}
