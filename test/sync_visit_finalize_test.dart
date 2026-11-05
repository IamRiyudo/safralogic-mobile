import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/sync/sync_job.dart';
import 'package:safralogic_mobile/core/sync/sync_queue.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/agenda/sync_job_tile.dart';
import 'package:safralogic_mobile/features/more/more_page.dart';
import 'package:safralogic_mobile/features/visit/visit_detail_page.dart';
import 'package:safralogic_mobile/features/visit/visit_repository.dart';

import 'support/onda4_support.dart';
import 'support/sync_support.dart';

Visit _openVisit() => Visit(
  id: 7,
  fieldId: 3,
  title: 'Vistoria de pragas',
  date: DateTime(2026, 10, 20),
  open: true,
  diagnostico: 'Lagarta no V4',
  atividades: 'Caminhada em X',
  proximasEtapas: 'Pulverizar em 5 dias',
);

AgendaSnapshot _snap() => AgendaSnapshot(
  syncedAt: DateTime(2026, 11, 5),
  farms: const [Farm(id: 1, name: 'Fazenda Boa Vista')],
  fields: const [Field(id: 3, farmId: 1, identification: 'Talhão 1')],
  operations: const [],
  visits: const [],
);

void main() {
  late SyncQueue queue;

  setUp(() {
    queue = SyncQueue(dio: Dio(), store: MemJsonStore());
    addTearDown(queue.dispose);
  });

  testWidgets('finalizar sem sinal entra na fila e a tela mostra "Finalização aguardando envio"', (tester) async {
    final spy = SpyBackend((_) => throw StateError('offline'));
    await pumpWithSyncQueue(
      tester,
      VisitDetailPage(visit: _openVisit(), repository: VisitRepository(dioOn(spy))),
      queue,
      _snap(),
    );
    await tester.tap(find.text('Finalizar visita'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Finalizar visita').last);
    await tester.pumpAndSettle();

    final job = queue.items.single;
    expect(job.kind, SyncKinds.finalizeVisit);
    expect(job.method, 'PUT');
    expect(job.path, '/visits/7/finalize');
    expect(job.clientRequestId, isNull);
    expect(find.text('Finalização aguardando envio'), findsOneWidget);
    expect(find.text('Em aberto'), findsNothing);
    expect(find.text('Visita técnica'), findsOneWidget); // não fechou
    expect(find.widgetWithText(FilledButton, 'Finalizar visita'), findsNothing);
    expect(find.textContaining('Sem sinal'), findsNothing);
  });

  testWidgets('finalização recusada pelo servidor mostra o motivo, Tentar de novo e Descartar com confirmação', (tester) async {
    final job = await queue.enqueue(
      kind: SyncKinds.finalizeVisit,
      method: 'PUT',
      path: '/visits/7/finalize',
      title: 'Finalizar visita',
      targetId: 7,
    );
    job
      ..blocked = true
      ..lastError = 'Visita não encontrada';
    await pumpWithSyncQueue(
      tester,
      VisitDetailPage(visit: _openVisit(), repository: VisitRepository(Dio())),
      queue,
      _snap(),
    );
    expect(find.text('Visita não encontrada'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);

    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(find.text('Descartar a finalização?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(queue.items, hasLength(1)); // cancelar não descarta

    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Descartar'));
    await tester.pumpAndSettle();
    expect(queue.isEmpty, isTrue);
    expect(find.text('Em aberto'), findsOneWidget); // voltou ao normal
  });

  testWidgets('na lista, o pedido parado por 422 escreve o motivo e descartar pede confirmação', (tester) async {
    final job = await queue.enqueue(
      kind: SyncKinds.createOperation,
      method: 'POST',
      path: '/operations',
      title: 'Plantio',
      subtitle: 'Talhão 1, 20/11/2026 às 07:30',
      body: {'fieldId': 3},
      clientRequestId: 'k',
    );
    job
      ..blocked = true
      ..lastError = 'Nenhuma safra ativa neste talhão';
    await pumpWithSyncQueue(
      tester,
      Scaffold(body: SingleChildScrollView(child: SyncJobTile(job: job))),
      queue,
      _snap(),
    );
    expect(find.text('Plantio'), findsOneWidget);
    expect(find.text('Envio parado'), findsOneWidget);
    expect(find.text('Nenhuma safra ativa neste talhão'), findsOneWidget);

    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(find.text('Descartar esta operação?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(queue.items, hasLength(1));

    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Descartar'));
    await tester.pumpAndSettle();
    expect(queue.isEmpty, isTrue);
  });

  testWidgets('pedido aguardando mostra o selo "Aguardando envio" sem ações', (tester) async {
    final job = await queue.enqueue(
      kind: SyncKinds.createOperation,
      method: 'POST',
      path: '/operations',
      title: 'Colheita',
      clientRequestId: 'k',
    );
    await pumpWithSyncQueue(
      tester,
      Scaffold(body: SyncJobTile(job: job)),
      queue,
      _snap(),
    );
    expect(find.text('Aguardando envio'), findsOneWidget);
    expect(find.text('Descartar'), findsNothing);
  });

  testWidgets('Sair avisa dos envios pendentes e apaga a fila', (tester) async {
    await queue.enqueue(
      kind: SyncKinds.createOperation,
      method: 'POST',
      path: '/operations',
      title: 'Plantio',
      clientRequestId: 'k',
    );
    await queue.enqueue(
      kind: SyncKinds.finalizeVisit,
      method: 'PUT',
      path: '/visits/7/finalize',
      title: 'Finalizar visita',
      targetId: 7,
    );
    await pumpWithSyncQueue(tester, const Scaffold(body: MorePage()), queue, _snap());

    await tester.tap(find.text('Sair'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Há 1 operação agendada, 1 finalização de visita ainda não enviadas. '
        'Se sair agora, elas serão perdidas.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Sair'));
    await tester.pumpAndSettle();
    expect(queue.isEmpty, isTrue);
  });
}
