import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_coordinator.dart';
import 'package:safralogic_mobile/core/widgets/surface.dart';
import 'package:safralogic_mobile/features/sync/conflict_page.dart';
import 'package:safralogic_mobile/features/sync/field_labels.dart';
import 'package:safralogic_mobile/features/sync/pending_sends_page.dart';

import 'support/visit_support.dart';

class _Coordinator extends SyncCoordinator {
  _Coordinator() : super(() => throw UnimplementedError());
  int syncs = 0;

  @override
  Future<void> sync() async => syncs++;
}

void main() {
  late VisitStack stack;
  late _Coordinator coordinator;

  Future<void> conflict({Map<String, dynamic>? mine}) async {
    final db = stack.local.db;
    await db.into(db.outboxEntries).insert(
      OutboxEntriesCompanion.insert(
        opId: 'op1',
        entity: 'operations',
        localId: 'r1',
        kind: OutboxKinds.update,
        payloadJson: jsonEncode(
          SyncRequest(
            method: 'PUT',
            path: '/operations/1',
            body: mine ?? {'date': '2026-11-04', 'area': 12, 'operator': 'Ana Paula'},
          ).toJson(),
        ),
        baseJson: Value(jsonEncode({'date': '2026-11-03', 'area': 10, 'operator': 'Ana Paula'})),
        baseEtag: const Value('"v2"'),
        state: const Value(OutboxStates.conflict),
        attempts: const Value(1),
        serverJson: Value(jsonEncode({'date': '2026-11-06', 'area': 9, 'operator': 'Ana Paula'})),
        createdAt: DateTime(2026, 11, 4, 9, 30),
      ),
    );
  }

  Future<void> open(WidgetTester tester) async {
    coordinator = _Coordinator();
    stack = VisitStack(coordinator: coordinator);
    await tester.runAsync(conflict);
    await stack.pump(tester, const PendingSendsPage(), coordinator: coordinator, height: 1800);
    await stack.settle(tester, rounds: 6);
    await tester.tap(find.text('Resolver conflito'));
    await tester.pumpAndSettle();
  }

  Future<OutboxEntry?> entry(WidgetTester tester) => tester.runAsync<OutboxEntry?>(
    () => stack.local.db.select(stack.local.db.outboxEntries).getSingleOrNull(),
  );

  testWidgets('mostra campo por campo, um dado por linha, com rótulo traduzido', (tester) async {
    await open(tester);

    expect(find.byType(ConflictPage), findsOneWidget);
    expect(find.text('Data'), findsOneWidget);
    expect(find.text('Área'), findsOneWidget);
    expect(find.text('Operador'), findsNothing, reason: 'só entra o que os dois lados mudaram');
    expect(find.textContaining('Sua versão'), findsNWidgets(2));
    expect(find.textContaining('Versão do servidor'), findsNWidgets(2));
    expect(find.text('04/11/2026'), findsOneWidget);
    expect(find.text('06/11/2026'), findsOneWidget);
    expect(find.text('Manter a minha'), findsOneWidget);
    expect(
      find.ancestor(of: find.widgetWithText(FilledButton, 'Manter a minha'), matching: find.byType(Surface)),
      findsOneWidget,
      reason: 'a ação principal mora numa caixa, não solta no fundo (antipadrão 25)',
    );
  });

  testWidgets('manter a minha reenvia: volta à fila e chama o motor', (tester) async {
    await open(tester);
    // Só a área é mudada dos dois lados aqui; ajusta a expectativa abaixo pelo estado.
    await tester.tap(find.text('Manter a minha'));
    await tester.pumpAndSettle();

    final e = await entry(tester);
    expect(e!.state, OutboxStates.pending);
    expect(e.baseEtag, '"v2"');
    expect(coordinator.syncs, greaterThan(0));
    expect(find.byType(ConflictPage), findsNothing);
  });

  testWidgets('escolha por campo: uma do servidor muda o botão e vai no envio', (tester) async {
    await open(tester);

    await tester.tap(find.textContaining('Versão do servidor').first);
    await tester.pump();
    expect(find.text('Enviar com as minhas escolhas'), findsOneWidget);

    await tester.tap(find.text('Enviar com as minhas escolhas'));
    await tester.pumpAndSettle();
    final body = jsonDecode((await entry(tester))!.payloadJson)['body'] as Map<String, dynamic>;
    expect(body['date'], '2026-11-06');
    expect(body['area'], 12);
  });

  testWidgets('registro inteiro do servidor: pede confirmação e descarta a alteração', (tester) async {
    await open(tester);

    await tester.tap(find.text('Do servidor'));
    await tester.pump();
    expect(find.text('Usar a do servidor'), findsOneWidget);
    await tester.tap(find.text('Usar a do servidor'));
    await tester.pumpAndSettle();
    expect(find.text('Usar a versão do servidor?'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(await entry(tester), isNotNull);

    await tester.tap(find.text('Usar a do servidor'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Usar a do servidor').last);
    await tester.pumpAndSettle();
    expect(await entry(tester), isNull);
  });

  test('rótulos e valores em português', () {
    expect(fieldLabel('operator'), 'Operador');
    expect(fieldLabel('plannedArea'), 'Planned area');
    expect(fieldValueText(true), 'Sim');
    expect(fieldValueText(12.5), '12,5');
    expect(fieldValueText('2026-11-04'), '04/11/2026');
    expect(fieldValueText(null), 'Sem valor');
  });
}
