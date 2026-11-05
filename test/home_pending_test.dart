import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/features/home/home_page.dart';

import 'support/visit_support.dart';

/// "Aguardando envio" na agenda lê a fila do banco: o que aparecia continua aparecendo.
void main() {
  late VisitStack stack;

  Future<void> open(WidgetTester tester, {bool stopped = false}) async {
    stack = VisitStack(coordinator: OfflineCoordinator());
    await tester.runAsync(() async {
      await stack.local.seed('farms', {'id': 1, 'name': 'Fazenda Boa Vista'});
      await stack.local.seed(
        'fields',
        {'id': 3, 'farmId': 1, 'identification': 'Talhão 3'},
        parentEntity: 'farms',
        parentId: 1,
      );
      await stack.local.seed(
        'visits',
        {
          'id': 90,
          'fieldId': 3,
          'title': 'Visita antiga',
          'date': '2026-11-03',
          'status': 'OPEN',
        },
        parentEntity: 'fields',
        parentId: 3,
      );
      await stack.repository().create(
        fieldId: 3,
        title: 'Vistoria de pragas',
        date: DateTime(2026, 11, 4),
        clientRequestId: 'k',
      );
      await stack.repository().finalize(90);
      if (stopped) {
        await stack.local.db
            .update(stack.local.db.outboxEntries)
            .write(
              const OutboxEntriesCompanion(
                state: Value(OutboxStates.blocked),
                lastError: Value('Talhão sem ciclo ativo'),
              ),
            );
      }
    });
    await stack.pump(
      tester,
      const HomePage(),
      height: 2400,
      startServices: false,
    );
    await stack.settle(tester, rounds: 8);
  }

  testWidgets('sem sinal, a visita nova e a finalização aparecem na lista', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('Aguardando envio'), findsWidgets);
    expect(find.text('Vistoria de pragas'), findsOneWidget);
    expect(find.text('Talhão 3, Fazenda Boa Vista, 0 fotos'), findsOneWidget);
    expect(find.text('Finalizar visita'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsNothing);
  });

  testWidgets('pedido recusado mostra o motivo com as duas saídas', (
    tester,
  ) async {
    await open(tester, stopped: true);

    expect(find.text('Envio parado'), findsWidgets);
    expect(find.text('Talhão sem ciclo ativo'), findsWidgets);
    expect(find.text('Tentar de novo'), findsWidgets);
    expect(find.text('Descartar'), findsWidgets);
  });
}
