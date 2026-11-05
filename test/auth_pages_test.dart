import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_backend.dart';
import 'support/login_harness.dart';

Finder inputAt(int index) => find.byType(TextField).at(index);

Future<void> tapEntrar(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('entrar com campos vazios avisa e não chama o servidor',
      (tester) async {
    final backend = await pumpLogin(tester, (_) => FakeReply(200, loginOk()));

    await tapEntrar(tester);

    expect(find.text('Digite o seu usuário.'), findsOneWidget);
    expect(find.text('Digite a sua senha.'), findsOneWidget);
    expect(backend.requests, isEmpty);
  });

  testWidgets('401 mostra o aviso e mantém o usuário digitado', (tester) async {
    final backend = await pumpLogin(tester, (_) => FakeReply(401));

    await tester.enterText(inputAt(0), 'maria');
    await tester.enterText(inputAt(1), 'errada');
    await tapEntrar(tester);

    expect(backend.requests, hasLength(1));
    expect(find.text('Usuário ou senha incorretos.'), findsOneWidget);
    final username = tester.widget<TextField>(inputAt(0));
    expect(username.controller!.text, 'maria');
  });

  testWidgets('sem conexão mostra o aviso de internet', (tester) async {
    await pumpLogin(tester, (_) => throw StateError('offline'));

    await tester.enterText(inputAt(0), 'maria');
    await tester.enterText(inputAt(1), 'Segredo@1');
    await tapEntrar(tester);

    expect(
      find.text('Sem conexão com o servidor. Confira a internet e tente de novo.'),
      findsOneWidget,
    );
  });

  testWidgets('428 abre "Defina sua senha" sem pedir a senha temporária',
      (tester) async {
    await pumpLogin(tester, (_) => FakeReply(428, {'userId': 'u-42'}));

    await tester.enterText(inputAt(0), 'maria');
    await tester.enterText(inputAt(1), 'Temp@123');
    await tapEntrar(tester);

    expect(find.text('Defina sua senha'), findsOneWidget);
    expect(find.text('Nova senha'), findsOneWidget);
    expect(find.text('Confirmar nova senha'), findsOneWidget);
    // A senha digitada no login já serve de prova de posse.
    expect(find.text('Senha temporária (a do e-mail)'), findsNothing);
  });

  testWidgets('"Esqueci minha senha" abre "Recuperar senha"', (tester) async {
    await pumpLogin(tester, (_) => FakeReply(200));

    await tester.tap(find.text('Esqueci minha senha'));
    await tester.pumpAndSettle();

    expect(find.text('Recuperar senha'), findsOneWidget);
    expect(find.text('Enviar código'), findsOneWidget);
  });

  testWidgets('depois de enviar o e-mail aparece "Já tenho o código"',
      (tester) async {
    // Largura maior: a fonte de teste (Ahem) é mais larga que a Inter e
    // estouraria o botão com seta, o que não acontece no aparelho.
    final backend = await pumpLogin(tester, (_) => FakeReply(200), width: 600);

    await tester.tap(find.text('Esqueci minha senha'));
    await tester.pumpAndSettle();
    await tester.enterText(inputAt(0), 'maria@fazenda.com.br');
    await tester.tap(find.widgetWithText(FilledButton, 'Enviar código'));
    await tester.pumpAndSettle();

    expect(backend.last.path, '/auth/forgot-password');
    expect(find.text('Verifique seu e-mail'), findsOneWidget);
    expect(find.text('Já tenho o código'), findsOneWidget);
  });

  testWidgets('e-mail inválido na recuperação não chama o servidor',
      (tester) async {
    final backend = await pumpLogin(tester, (_) => FakeReply(200));

    await tester.tap(find.text('Esqueci minha senha'));
    await tester.pumpAndSettle();
    await tester.enterText(inputAt(0), 'maria');
    await tester.tap(find.widgetWithText(FilledButton, 'Enviar código'));
    await tester.pumpAndSettle();

    expect(backend.requests, isEmpty);
    expect(find.textContaining('Confira o e-mail'), findsOneWidget);
  });

  testWidgets('o olho alterna mostrar e ocultar a senha', (tester) async {
    await pumpLogin(tester, (_) => FakeReply(200));
    bool obscured() => tester.widget<TextField>(inputAt(1)).obscureText;

    expect(obscured(), isTrue);

    await tester.tap(find.byTooltip('Mostrar senha'));
    await tester.pump();
    expect(obscured(), isFalse);
    expect(find.byTooltip('Ocultar senha'), findsOneWidget);

    await tester.tap(find.byTooltip('Ocultar senha'));
    await tester.pump();
    expect(obscured(), isTrue);
  });
}
