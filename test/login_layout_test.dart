import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_backend.dart';
import 'support/login_harness.dart';

/// Medidas do login do web a 390 x 844. A largura do texto depende da fonte,
/// por isso só conferimos posição, altura das caixas e largura dos blocos.
/// Cada medida é um teste, para um erro não esconder os outros.
void main() {
  Future<Rect> measure(WidgetTester tester, Finder Function() finder) async {
    await pumpLogin(tester, (_) => FakeReply(200));
    return tester.getRect(finder().first);
  }

  Finder card() => find
      .ancestor(
        of: find.text('Entrar no SafraLogic'),
        matching: find.byType(Container),
      )
      .first;
  Finder username() => find.byType(TextField).at(0);
  Finder button() => find.widgetWithText(FilledButton, 'Entrar');

  testWidgets('campo sem ícone também tem 44 de altura', (tester) async {
    await pumpLogin(tester, (_) => FakeReply(200));
    await tester.tap(find.text('Esqueci minha senha'));
    await tester.pumpAndSettle();

    expect(find.text('Recuperar senha'), findsOneWidget);
    expect(tester.getRect(find.byType(TextField).first).height, 44);
  });

  testWidgets('cartão: x 24 e largura 342', (tester) async {
    final r = await measure(tester, card);
    expect(r.left, 24, reason: 'x do cartão');
    expect(r.width, 342, reason: 'largura do cartão');
  });

  testWidgets('campo Usuário: x 49, largura 292, altura 44', (tester) async {
    final r = await measure(tester, username);
    final wrong = <String>[
      if (r.left != 49) 'x=${r.left} (esperado 49)',
      if (r.width != 292) 'largura=${r.width} (esperado 292)',
      if (r.height != 44) 'altura=${r.height} (esperado 44)',
    ];
    expect(wrong, isEmpty, reason: 'campo Usuário fora da medida do web');
  });

  testWidgets('botão Entrar: altura 48, largura 292', (tester) async {
    final r = await measure(tester, button);
    expect(r.height, 48, reason: 'altura do botão Entrar');
    expect(r.width, 292, reason: 'largura do botão Entrar');
  });
}
