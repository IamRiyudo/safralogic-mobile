import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/more/more_page.dart';
import 'package:safralogic_mobile/features/stock/stock_page.dart';

import 'support/login_harness.dart';

void main() {
  testWidgets('Sair pede confirmação e só sai depois do sim', (tester) async {
    await pumpWidgetInScope(tester, const Scaffold(body: MorePage()));

    expect(find.text('Meu perfil'), findsOneWidget);
    // Configurações fica fora do menu (Carlos, 08/12/2026): a tela continua no
    // código, só sem caminho até ela.
    expect(find.text('Configurações'), findsNothing);

    await tester.tap(find.text('Sair'));
    await tester.pumpAndSettle();
    expect(find.text('Sair do app?'), findsOneWidget);
    expect(
      find.text('Os dados guardados neste aparelho serão apagados.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Sair do app?'), findsNothing);
  });

  testWidgets('a aba Mais tem a linha Estoque, que abre a lista de insumos', (
    tester,
  ) async {
    await pumpWidgetInScope(tester, const Scaffold(body: MorePage()));
    expect(find.text('Estoque'), findsOneWidget);
    await tester.tap(find.text('Estoque'));
    await tester.pumpAndSettle();
    expect(find.byType(StockPage), findsOneWidget);
  });
}
