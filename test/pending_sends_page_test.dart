import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_coordinator.dart';
import 'package:safralogic_mobile/features/agenda/sync_job_tile.dart';
import 'package:safralogic_mobile/features/more/more_page.dart';
import 'package:safralogic_mobile/features/sync/pending_sends_page.dart';

import 'support/visit_support.dart';

class _Coordinator extends SyncCoordinator {
  _Coordinator({this.state = SyncActivity.idle, this.last}) : super(() => throw UnimplementedError());

  final SyncActivity state;
  final DateTime? last;
  int syncs = 0;

  @override
  SyncActivity get activity => state;

  @override
  DateTime? get lastUploadAt => last;

  @override
  Future<void> sync() async => syncs++;
}

void main() {
  late VisitStack stack;

  Future<void> add(
    int n, {
    String state = OutboxStates.pending,
    String entity = 'operations',
    String kind = OutboxKinds.update,
    Map<String, dynamic> body = const {'area': 12},
    String? serverJson,
    String? error,
    DateTime? at,
  }) async {
    final db = stack.local.db;
    await db.into(db.outboxEntries).insert(
      OutboxEntriesCompanion.insert(
        opId: 'op$n',
        entity: entity,
        localId: 'r$n',
        kind: kind,
        payloadJson: jsonEncode(SyncRequest(method: 'PUT', path: '/$entity/$n', body: body).toJson()),
        baseJson: Value(jsonEncode({'area': 10, 'date': '2026-11-03'})),
        baseEtag: const Value('"v2"'),
        state: Value(state),
        lastError: Value(error),
        attempts: Value(state == OutboxStates.pending ? 0 : 1),
        serverJson: Value(serverJson),
        createdAt: at ?? DateTime(2026, 11, 3, 9, 30),
      ),
    );
  }

  Future<void> open(WidgetTester tester, Widget page, {SyncCoordinator? coordinator, double width = 390}) async {
    await stack.pump(tester, page, coordinator: coordinator, width: width, height: 1600);
    await stack.settle(tester, rounds: 6);
  }

  setUp(() => stack = VisitStack());

  testWidgets('sem nada na fila: estado vazio escrito', (tester) async {
    await open(tester, const PendingSendsPage(), coordinator: _Coordinator());

    expect(find.text('Nada aguardando envio'), findsOneWidget);
    expect(find.text('Enviar agora'), findsOneWidget);
  });

  testWidgets('partes com título, data e hora do registro e o último envio', (tester) async {
    await tester.runAsync(() async {
      await add(1, state: OutboxStates.blocked, error: 'Talhão sem ciclo ativo');
      await add(
        2,
        state: OutboxStates.conflict,
        serverJson: jsonEncode({'area': 10, 'date': '2026-11-06'}),
        body: const {'date': '2026-11-04'},
      );
      await add(3);
    });
    final coordinator = _Coordinator(last: DateTime(2026, 11, 5, 14, 32));
    await open(tester, const PendingSendsPage(), coordinator: coordinator);

    expect(find.textContaining('Parados', findRichText: true), findsOneWidget);
    expect(find.textContaining('Conflitos', findRichText: true), findsOneWidget);
    expect(find.textContaining('Na fila', findRichText: true), findsOneWidget);
    expect(find.text('Registrado em 03/11/2026 às 09:30'), findsNWidgets(3));
    expect(find.text('05/11/2026 às 14:32'), findsOneWidget);
    expect(find.text('Conflito'), findsOneWidget);
    expect(find.text('Resolver conflito'), findsOneWidget);

    await tester.tap(find.text('Enviar agora'));
    await tester.pump();
    expect(coordinator.syncs, 1);
  });

  testWidgets('sem sinal e enviando ficam escritos, não só em cor', (tester) async {
    await tester.runAsync(() => add(1));
    await open(tester, const PendingSendsPage(), coordinator: _Coordinator(state: SyncActivity.offline));
    expect(find.textContaining('Sem sinal'), findsWidgets);
  });

  testWidgets('enviando: o botão avisa e não aceita outro toque', (tester) async {
    await tester.runAsync(() => add(1));
    final coordinator = _Coordinator(state: SyncActivity.syncing);
    await open(tester, const PendingSendsPage(), coordinator: coordinator);

    expect(find.text('Enviando agora'), findsOneWidget);
    await tester.tap(find.text('Enviando'));
    await tester.pump();
    expect(coordinator.syncs, 0);
  });

  testWidgets('fila de 500 itens monta só as linhas que aparecem', (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 500; i++) {
        await add(i);
      }
    });
    await open(tester, const PendingSendsPage(), coordinator: _Coordinator());

    final built = tester.widgetList(find.byType(SyncJobTile)).length;
    expect(built, greaterThan(0));
    expect(built, lessThan(40));
    expect(find.text('500 envios'), findsOneWidget);
  });

  testWidgets('aba Mais abre a tela com a contagem na linha', (tester) async {
    await tester.runAsync(() async {
      await add(1);
      await add(2);
    });
    await open(tester, const Scaffold(body: MorePage()), coordinator: _Coordinator());

    expect(find.text('Aguardando envio'), findsOneWidget);
    expect(find.text('2 envios'), findsOneWidget);
    await tester.tap(find.text('Aguardando envio'));
    await tester.pumpAndSettle();
    expect(find.byType(PendingSendsPage), findsOneWidget);
  });
}
