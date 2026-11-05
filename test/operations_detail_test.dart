import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/agenda/operation_detail_page.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

import 'support/fake_backend.dart';
import 'support/local_support.dart';

class _FakeAuth extends Fake implements AuthController {}

class _FakeSettings extends Fake implements AppSettings {}

class _FakeQueue extends Fake implements VisitQueue {}

class _FakeApi extends Fake implements ApiClient {
  _FakeApi(this.dio);
  @override
  final Dio dio;
}

class _Agenda extends Fake implements AgendaController {
  int refreshed = 0;
  final _snap = AgendaSnapshot(
    syncedAt: DateTime(2026, 11, 5),
    farms: const [Farm(id: 1, name: 'Fazenda Boa Vista')],
    fields: const [Field(id: 7, farmId: 1, identification: 'Talhão 7', area: 40)],
    operations: const [],
    visits: const [],
  );
  @override
  AgendaSnapshot? get snapshot => _snap;
  @override
  Field? field(int id) => _snap.fields.firstOrNull;
  @override
  Farm? farm(int id) => _snap.farms.firstOrNull;
  @override
  Future<void> refresh() async => refreshed++;
}

Operation _op({bool pending = true}) => Operation(
  id: 55,
  fieldId: 7,
  cycleId: 5,
  type: OperationType.spraying,
  pending: pending,
  date: DateTime(2026, 11, 20),
  time: '07:30:00',
  area: 10,
);

void main() {
  late FakeBackend backend;
  late _Agenda agenda;
  late TestLocal local;

  Future<void> open(WidgetTester tester, Operation op, FakeHandler handler, {double width = 390}) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    backend = FakeBackend(handler);
    agenda = _Agenda();
    final dio = Dio(BaseOptions(baseUrl: 'http://teste'))..httpClientAdapter = backend;
    local = TestLocal(dio: dio);
    addTearDown(local.close);
    await tester.runAsync(() => local.seed('operations', {'id': op.id, 'fieldId': op.fieldId, 'date': '2026-11-20'}));
    await tester.pumpWidget(
      AppScope(
        local: local.data,
        auth: _FakeAuth(),
        api: _FakeApi(dio),
        agenda: agenda,
        visits: _FakeQueue(),
        settings: _FakeSettings(),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => OperationDetailPage(operation: op, showFieldButton: false)),
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  Map<String, Object?> opJson() => {'id': 55, 'fieldId': 7, 'type': 'SPRAYING', 'status': 'PENDING', 'date': '2026-11-20', 'time': '07:30:00'};

  testWidgets('pendente oferece Editar, Reagendar e Excluir; concluída só Excluir', (tester) async {
    await open(tester, _op(), (_) => FakeReply(200, opJson()));
    expect(find.text('Editar operação'), findsOneWidget);
    expect(find.text('Reagendar'), findsOneWidget);
    expect(find.text('Excluir operação'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await open(tester, _op(pending: false), (_) => FakeReply(200, opJson()));
    expect(find.text('Editar operação'), findsNothing);
    expect(find.text('Reagendar'), findsNothing);
    expect(find.text('Excluir operação'), findsOneWidget);
  });

  testWidgets('excluir pergunta antes, manda DELETE e fecha', (tester) async {
    await open(tester, _op(), (_) => FakeReply(204));
    await tester.ensureVisible(find.text('Excluir operação'));
    await tester.tap(find.text('Excluir operação'));
    await tester.pumpAndSettle();
    expect(backend.requests.where((r) => r.method == 'DELETE'), isEmpty); // ainda só perguntou
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(backend.requests.where((r) => r.method == 'DELETE'), isEmpty);

    await tester.tap(find.text('Excluir operação'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir').last);
    await tester.pumpAndSettle();
    expect(backend.requests.singleWhere((r) => r.method == 'DELETE').path, '/operations/55');
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('excluir sem sinal some da lista, fecha e fica na fila', (tester) async {
    await open(tester, _op(), (r) => throw StateError('offline'));
    await tester.ensureVisible(find.text('Excluir operação'));
    await tester.tap(find.text('Excluir operação'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir').last);
    await tester.pumpAndSettle();

    expect(find.text('abrir'), findsOneWidget);
    expect(await tester.runAsync(() => local.data.byId('operations', 55)), isNull);
    expect((await tester.runAsync(local.outbox))!.single.kind, OutboxKinds.delete);
  });

  testWidgets('reagendar manda só data e hora por PATCH', (tester) async {
    await open(tester, _op(), (r) {
      if (r.path == '/weather/operation-risk') {
        return FakeReply(200, {'availability': 'UNAVAILABLE', 'safe': false, 'reason': 'Previsão indisponível.', 'risks': []});
      }
      return FakeReply(200, opJson());
    });
    await tester.ensureVisible(find.text('Reagendar'));
    await tester.tap(find.text('Reagendar'));
    await tester.pumpAndSettle();
    expect(find.text('Reagendar produto'), findsNothing);
    expect(find.text('Marcada para 20/11/2026, 07:30.'), findsOneWidget);
    // Sem mudança, o botão fica desligado.
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Reagendar')).onPressed, isNull);

    await tester.tap(find.text('20/11/2026').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('21'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reagendar'));
    await tester.pumpAndSettle();

    final patch = backend.requests.singleWhere((r) => r.method == 'PATCH');
    expect(patch.path, '/operations/55/reschedule');
    expect(patch.body, {'date': '2026-11-21', 'time': '07:30:00'});
        expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('reagendar recusado pelo servidor fica parado na fila, com o motivo', (tester) async {
    await open(tester, _op(), (r) {
      if (r.method == 'PATCH') return FakeReply(400, {'messages': ['Operação concluída não pode ser reagendada.']});
      return FakeReply(200, {'availability': 'UNAVAILABLE', 'safe': false, 'risks': []});
    });
    await tester.ensureVisible(find.text('Reagendar'));
    await tester.tap(find.text('Reagendar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20/11/2026').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('21'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reagendar'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    final entry = (await tester.runAsync(local.outbox))!.single;
    expect(entry.state, OutboxStates.blocked);
    expect(entry.lastError, 'Operação concluída não pode ser reagendada.');
  });
}
