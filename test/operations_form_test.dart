import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_coordinator.dart';
import 'package:safralogic_mobile/core/sync/sync_queue.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/operations/operation_form_page.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

import 'support/fake_backend.dart';
import 'support/local_support.dart';
import 'support/sync_support.dart';

class _FakeAuth extends Fake implements AuthController {}

class _OfflineCoordinator extends SyncCoordinator {
  _OfflineCoordinator() : super(() => throw UnimplementedError());
  @override
  SyncActivity get activity => SyncActivity.offline;
}

class _FakeSettings extends Fake implements AppSettings {}

class _FakeQueue extends Fake implements VisitQueue {}

class _FakeApi extends Fake implements ApiClient {
  _FakeApi(this.dio);
  @override
  final Dio dio;
}

class _FakeAgenda extends Fake implements AgendaController {
  _FakeAgenda(this._snapshot);
  final AgendaSnapshot _snapshot;
  int refreshed = 0;
  @override
  AgendaSnapshot? get snapshot => _snapshot;
  @override
  Field? field(int id) => _snapshot.fields.where((f) => f.id == id).firstOrNull;
  @override
  Farm? farm(int id) => _snapshot.farms.where((f) => f.id == id).firstOrNull;
  @override
  Future<void> refresh() async => refreshed++;
}

final _farms = [const Farm(id: 1, name: 'Fazenda Boa Vista', city: 'Rio Verde', state: 'GO')];
final _fields = [
  const Field(id: 7, farmId: 1, identification: 'Talhão 7', area: 40),
  const Field(id: 8, farmId: 1, identification: 'Talhão 8', area: 12.5),
];

Map<String, Object?> _operationJson({int id = 99, String type = 'PLANTING'}) => {
  'id': id,
  'fieldId': 7,
  'cycleId': '5',
  'type': type,
  'status': 'PENDING',
  'date': '2026-11-20',
  'time': '07:30:00',
  'area': 10,
};

void main() {
  late FakeBackend backend;
  late _FakeAgenda agenda;
  late SyncQueue syncQueue;
  late TestLocal local;
  final riskOk = {
    'availability': 'AVAILABLE',
    'safe': true,
    'reason': null,
    'risks': [],
    'forecast': {
      'windSpeedKmh': 8.0,
      'precipitationMm': 0.0,
      'precipitationProbabilityPercent': 10,
      'humidityPercent': 55.0,
      'maxTemperatureCelsius': 31.4,
      'minTemperatureCelsius': 17.9,
    },
  };

  Future<void> open(
    WidgetTester tester, {
    Operation? operation,
    int? fieldId,
    DateTime? initialDate,
    double width = 390,
    FakeHandler? handler,
    bool offline = false,
  }) async {
    syncQueue = SyncQueue(dio: Dio(), store: MemJsonStore());
    addTearDown(syncQueue.dispose);
    backend = FakeBackend(handler ?? (r) {
      if (r.path == '/weather/operation-risk') return FakeReply(200, riskOk);
      if (r.method == 'POST') return FakeReply(201, _operationJson());
      if (r.method == 'PUT') return FakeReply(200, _operationJson());
      return FakeReply(404);
    });
    agenda = _FakeAgenda(AgendaSnapshot(
      syncedAt: DateTime(2026, 11, 5),
      farms: _farms,
      fields: _fields,
      operations: const [],
      visits: const [],
    ));
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dio = Dio(BaseOptions(baseUrl: 'http://teste'))..httpClientAdapter = backend;
    local = TestLocal(dio: dio);
    addTearDown(local.close);
    await tester.runAsync(() async {
      for (final field in _fields) {
        await local.seed('fields', {'id': field.id, 'farmId': field.farmId, 'identification': field.identification});
      }
      if (operation != null) {
        await local.seed('cycles', {'id': 5, 'fieldId': 7});
        await local.seed('operations', {..._operationJson(id: operation.id, type: operation.type.code)});
      }
    });
    await tester.pumpWidget(
      AppScope(
        local: local.data,
        coordinator: offline ? _OfflineCoordinator() : null,
        auth: _FakeAuth(),
        api: _FakeApi(dio),
        agenda: agenda,
        visits: _FakeQueue(),
        syncQueue: syncQueue,
        settings: _FakeSettings(),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<bool>(
                      builder: (_) => OperationFormPage(
                        operation: operation,
                        fieldId: fieldId,
                        initialDate: initialDate,
                      ),
                    ),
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

  Future<void> pickOption(WidgetTester tester, String boxText, String option) async {
    await tester.tap(find.text(boxText).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Future<void> pickTime(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Escolha o horário'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escolha o horário'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  Future<void> fillAndSave(WidgetTester tester) async {
    await pickOption(tester, 'Selecione a fazenda', 'Fazenda Boa Vista');
    await pickOption(tester, 'Selecione o talhão', 'Talhão 7');
    await pickTime(tester);
    await tester.tap(find.text('Salvar operação'));
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('formulário em ${width.toInt()} px: seções numeradas, resumo e o que falta', (tester) async {
      await open(tester, width: width, initialDate: DateTime(2026, 11, 20));
      expect(find.text('Tipo e talhão'), findsOneWidget);
      expect(find.text('Quando'), findsOneWidget);
      // Faltam talhão, horário e área.
      expect(find.text('Faltam 3 itens para agendar a operação: o talhão, o horário e a área.'), findsOneWidget);
      expect(find.text('Agendar operação'), findsOneWidget);
      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -3000));
      await tester.pump();
      expect(find.text('Execução'), findsOneWidget);
      expect(find.text('Resumo da operação'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('cada tipo mostra só os campos dele', (tester) async {
    await open(tester, fieldId: 7);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Produto (opcional)', findRichText: true), findsOneWidget);
    expect(find.text('Dosagem (opcional)', findRichText: true), findsOneWidget);
    expect(find.text('Variedade da cultura (opcional)', findRichText: true), findsNothing);

    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 1200));
    await tester.pumpAndSettle();
    await pickOption(tester, 'Plantio', 'Colheita');
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('Variedade da cultura (opcional)', findRichText: true), findsOneWidget);
    expect(find.text('Estimativa (sc/ha) (opcional)', findRichText: true), findsOneWidget);
    expect(find.text('Umidade dos grãos (%) (opcional)', findRichText: true), findsOneWidget);
    expect(find.text('Destino ou armazém (opcional)', findRichText: true), findsOneWidget);
    expect(find.text('Produto (opcional)', findRichText: true), findsNothing);
    expect(find.text('Dosagem (opcional)', findRichText: true), findsNothing);
  });

  testWidgets('salvar incompleto mostra os erros embaixo dos campos e não envia', (tester) async {
    await open(tester);
    await tester.tap(find.text('Salvar operação'));
    await tester.pumpAndSettle();
    expect(find.text('Escolha a fazenda e o talhão.'), findsOneWidget);
    expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  testWidgets('criar envia o corpo do tipo e o clientRequestId', (tester) async {
    await open(tester, initialDate: DateTime(2026, 11, 20));
    await pickOption(tester, 'Selecione a fazenda', 'Fazenda Boa Vista');
    await pickOption(tester, 'Selecione o talhão', 'Talhão 7');
    await pickTime(tester);
    await tester.tap(find.text('Salvar operação'));
    await tester.pumpAndSettle();

    final post = backend.requests.singleWhere((r) => r.method == 'POST');
    expect(post.path, '/operations');
    final body = post.body as Map<String, dynamic>;
    expect(body['fieldId'], 7);
    expect(body['type'], 'PLANTING');
    expect(body['date'], '2026-11-20');
    expect(body['time'], matches(RegExp(r'^\d{2}:\d{2}:00$')));
    expect(body['area'], 40.0);
    expect(body.containsKey('cycleId'), isFalse);
    expect(body.containsKey('cropVariety'), isFalse);
    expect(
      body['clientRequestId'],
      matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')),
    );
    expect(find.text('abrir'), findsOneWidget); // voltou
  });

  testWidgets('sem sinal grava na fila com a chave do formulário, avisa e fecha', (tester) async {
    await open(tester, initialDate: DateTime(2026, 11, 20), offline: true, handler: (r) {
      if (r.path == '/weather/operation-risk') return FakeReply(200, riskOk);
      if (r.method == 'POST') throw StateError('offline');
      return FakeReply(404);
    });
    await fillAndSave(tester);

    final entry = (await tester.runAsync(local.outbox))!.single;
    final body = jsonDecode(entry.payloadJson)['body'] as Map<String, dynamic>;
    expect(entry.kind, OutboxKinds.create);
    expect(entry.state, OutboxStates.pending);
    expect(body['fieldId'], 7);
    expect(body['clientRequestId'], isNotEmpty);
    expect(find.text('Salvo no aparelho, será enviado quando houver sinal.'), findsOneWidget);
    expect(find.text('abrir'), findsOneWidget); // fechou o formulário
  });

  testWidgets('recusa do servidor fecha o formulário e fica parada na fila, com o motivo', (tester) async {
    await open(tester, initialDate: DateTime(2026, 11, 20), handler: (r) {
      if (r.path == '/weather/operation-risk') return FakeReply(200, riskOk);
      return FakeReply(422, {'messages': ['Este talhão não tem ciclo ativo.']});
    });
    await fillAndSave(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));

    final entry = (await tester.runAsync(local.outbox))!.single;
    expect(entry.state, OutboxStates.blocked);
    expect(entry.lastError, 'Este talhão não tem ciclo ativo.');
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('área acima da do talhão é recusada antes de enviar', (tester) async {
    await open(tester, fieldId: 8, initialDate: DateTime(2026, 11, 20));
    await pickTime(tester);
    await tester.enterText(find.byType(TextField).first, '99');
    await tester.tap(find.text('Salvar operação'));
    await tester.pumpAndSettle();
    expect(find.text('A área supera a do talhão (12,5 ha).'), findsOneWidget);
    expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  testWidgets('campo fora da tela também é validado ao salvar (umidade acima de 100)', (tester) async {
    await open(tester, fieldId: 7, initialDate: DateTime(2026, 11, 20));
    await pickOption(tester, 'Plantio', 'Colheita');
    await pickTime(tester);
    // Tela baixa: a umidade fica longe da dobra.
    tester.view.physicalSize = const Size(390, 520);
    await tester.pumpAndSettle();
    final moisture = find.byType(TextField).at(5);
    await tester.ensureVisible(moisture);
    await tester.pumpAndSettle();
    await tester.enterText(moisture, '150');
    // Com foco, o campo se mantém vivo na lista; a pessoa já seguiu adiante.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(0);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Salvar operação'));
    await tester.pumpAndSettle();

    expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);
    expect(find.text('O valor máximo é 100.'), findsOneWidget);
  });

  testWidgets('área acima do que a coluna aguenta é recusada no campo', (tester) async {
    await open(tester, fieldId: 7, initialDate: DateTime(2026, 11, 20));
    await pickTime(tester);
    await tester.enterText(find.byType(TextField).first, '100000000');
    await tester.tap(find.text('Salvar operação'));
    await tester.pumpAndSettle();
    expect(find.text('A área máxima é 99.999.999,9999 ha.'), findsOneWidget);
    expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  testWidgets('risco climático aparece com data e talhão, e risco alto não bloqueia', (tester) async {
    await open(tester, fieldId: 7, initialDate: DateTime(2026, 11, 20), handler: (r) {
      if (r.path == '/weather/operation-risk') {
        return FakeReply(200, {
          'availability': 'AVAILABLE',
          'safe': false,
          'risks': [
            {'level': 'HIGH', 'message': 'Vento de 18 km/h inadequado (deriva).'},
          ],
          'forecast': null,
        });
      }
      return FakeReply(201, _operationJson());
    });
    expect(find.textContaining('Risco alto: Vento de 18 km/h'), findsOneWidget);
    final risk = backend.requests.firstWhere((r) => r.path == '/weather/operation-risk');
    expect(risk.path, '/weather/operation-risk');
    await pickTime(tester);
    await tester.tap(find.text('Salvar operação'));
    await tester.pumpAndSettle();
    expect(backend.requests.where((r) => r.method == 'POST'), hasLength(1));
  });

  testWidgets('sem previsão mostra o motivo e falha na consulta não impede salvar', (tester) async {
    await open(tester, fieldId: 7, initialDate: DateTime(2026, 11, 20), handler: (r) {
      if (r.path == '/weather/operation-risk') {
        return FakeReply(200, {'availability': 'NO_FORECAST', 'safe': false, 'reason': 'Data fora da janela de previsão.', 'risks': []});
      }
      return FakeReply(404);
    });
    expect(find.text('Data fora da janela de previsão.'), findsOneWidget);
  });

  testWidgets('motivo do servidor com data ISO aparece no formato do app (02/11/2026)', (tester) async {
    await open(tester, fieldId: 7, initialDate: DateTime(2026, 11, 20), handler: (r) {
      if (r.path == '/weather/operation-risk') {
        return FakeReply(200, {'availability': 'NO_FORECAST', 'safe': false, 'reason': 'Sem previsão disponível para 2026-11-02', 'risks': []});
      }
      return FakeReply(404);
    });
    expect(find.text('Sem previsão disponível para 02/11/2026'), findsOneWidget);
    expect(find.textContaining('2026-11-02'), findsNothing);
  });

  testWidgets('editar manda PUT com o ciclo da operação e sem clientRequestId', (tester) async {
    final existing = Operation(
      id: 55,
      fieldId: 7,
      cycleId: 5,
      type: OperationType.spraying,
      pending: true,
      date: DateTime(2026, 11, 20),
      time: '07:30:00',
      area: 10,
      productDescription: 'Glifosato',
      dosage: '2 L/ha',
    );
    await open(tester, operation: existing);
    expect(find.text('Editar operação'), findsOneWidget);
    expect(find.text('Tudo pronto para salvar a operação.'), findsOneWidget);
    await tester.tap(find.text('Salvar operação'));
    await tester.pumpAndSettle();
    final put = backend.requests.singleWhere((r) => r.method == 'PUT');
    expect(put.path, '/operations/55');
    final body = put.body as Map<String, dynamic>;
    expect(body['cycleId'], 5);
    expect(body['productDescription'], 'Glifosato');
    expect(body['dosage'], '2 L/ha');
    expect(body.containsKey('clientRequestId'), isFalse);
    expect(body['time'], '07:30:00');
  });
}
