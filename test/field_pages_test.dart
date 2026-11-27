import 'package:dio/dio.dart' show DioException, DioExceptionType, RequestOptions;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/pending_sends.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/core/widgets/app_alert.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/field/field_page.dart';
import 'package:safralogic_mobile/features/field/field_situation.dart';
import 'package:safralogic_mobile/features/field/fields_page.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';

import 'support/fake_backend.dart';
import 'support/visit_support.dart';

class _FakeRepo extends AgendaRepository {
  _FakeRepo(this.local, {this.fail = false}) : super();

  final AgendaSnapshot? local;
  final bool fail;

  @override
  Future<AgendaSnapshot?> loadLocal() async => local;

  @override
  Future<AgendaSnapshot> sync({bool Function()? isCurrent}) async {
    if (fail) {
      throw DioException(
        requestOptions: RequestOptions(),
        type: DioExceptionType.connectionError,
      );
    }
    return local!;
  }
}

AgendaSnapshot _snap({
  List<Field>? fields,
  List<Operation> operations = const [],
  List<Visit> visits = const [],
}) => AgendaSnapshot(
  syncedAt: DateTime(2026, 11, 5, 8),
  farms: const [
    Farm(id: 1, name: 'Fazenda Boa Vista', city: 'Rio Verde', state: 'GO'),
    Farm(
      id: 2,
      name: 'Fazenda Santa Maria do Rio Preto Grande do Sul Agropecuária e Participações',
      city: 'Sorriso',
      state: 'MT',
    ),
  ],
  fields:
      fields ??
      const [
        Field(
          id: 3,
          farmId: 1,
          identification: 'Talhão 1',
          area: 40,
          currentCrop: 'Soja',
          soilType: 'Argiloso',
        ),
        Field(id: 4, farmId: 1, identification: 'Talhão 2'),
        Field(
          id: 5,
          farmId: 2,
          identification: 'Talhão da Várzea Baixa junto ao Córrego Água Fria, lado esquerdo da estrada principal',
          area: 1234567.89,
          currentCrop:
              'Milho segunda safra com consórcio de braquiária ruziziensis',
        ),
      ],
  operations: operations,
  visits: visits,
);

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  AgendaSnapshot? snap, {
  double width = 390,
  bool fail = false,
  PendingSends? pending,
}) async {
  tester.view.physicalSize = Size(width, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final backend = FakeBackend((_) => FakeReply(200, {}));
  final service = buildAuthService(backend);
  final auth = AuthController(service);
  final api = ApiClient(auth: service, onSessionExpired: auth.sessionExpired);
  // A janela de plantio da ficha pede ao servidor: responde a rede falsa, sem relógio de conexão pendente.
  api.dio.httpClientAdapter = backend;
  final agenda = AgendaController(_FakeRepo(snap, fail: fail));
  await agenda.start();

  await tester.pumpWidget(
    AppScope(
      auth: auth,
      api: api,
      agenda: agenda,
      pending: pending,
      settings: AppSettings(),
      child: MaterialApp(theme: AppTheme.light(), home: page),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1));
}

void testPage(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, body);

void main() {
  const widths = [320.0, 390.0, 1024.0];

  group('situação do talhão', () {
    test('próxima operação, atraso e resumo escritos', () {
      final now = DateTime(2026, 11, 5);
      final s = FieldSituation([
        Operation(
          id: 1,
          fieldId: 3,
          type: OperationType.liming,
          pending: false,
          date: DateTime(2026, 10, 1),
        ),
        Operation(
          id: 2,
          fieldId: 3,
          type: OperationType.spraying,
          pending: true,
          date: DateTime(2026, 11, 1),
        ),
        Operation(
          id: 3,
          fieldId: 3,
          type: OperationType.planting,
          pending: true,
          date: DateTime(2026, 11, 5),
          time: '07:30:00',
        ),
      ], now: now);

      expect(s.done, 1);
      expect(s.overdue, 1);
      expect(s.next!.id, 2);
      expect(s.when(s.next!), 'Atrasada, era 01/11/2026');
      expect(s.when(s.pending.last), 'Hoje, às 07:30');
      expect(s.summary, '2 a fazer, 1 atrasada');
      expect(FieldSituation([], now: now).summary, 'Todas feitas');
    });
  });

  for (final w in widths) {
    testPage('lista de talhões em $w px: pior caso sem estouro', (
      tester,
    ) async {
      final today = DateTime.now();
      await _pump(
        tester,
        const FieldsPage(),
        _snap(
          operations: [
            Operation(
              id: 1,
              fieldId: 3,
              type: OperationType.spraying,
              pending: true,
              date: DateTime(today.year, today.month, today.day - 3),
            ),
          ],
        ),
        width: w,
      );

      expect(find.text('Talhões'), findsOneWidget);
      // Antipadrão 24: nada de contagem sob o título.
      expect(find.textContaining('talhões, '), findsNothing);
      expect(find.text('Talhão 1'), findsOneWidget);
      expect(find.textContaining('Atrasada, era'), findsOneWidget);
      expect(find.text('1 operação atrasada'), findsOneWidget);
      expect(find.byType(Card), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testPage('busca filtra e mostra vazio com a saída', (tester) async {
    await _pump(tester, const FieldsPage(), _snap());
    await tester.enterText(find.byType(TextField), 'soja');
    await tester.pump();
    expect(find.text('Talhão 1'), findsOneWidget);
    expect(find.text('Talhão 2'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.textContaining('Nada encontrado'), findsOneWidget);
    await tester.tap(find.text('Limpar busca'));
    await tester.pump();
    expect(find.text('Talhão 2'), findsOneWidget);
  });

  testPage('lista vazia explica o que é o talhão', (tester) async {
    await _pump(tester, const FieldsPage(), _snap(fields: const []));
    expect(find.text('Nenhum talhão cadastrado'), findsWidgets);
    expect(find.byType(EmptyState), findsOneWidget);
  });

  testPage('um talhão só', (tester) async {
    await _pump(
      tester,
      const FieldsPage(),
      _snap(
        fields: const [
          Field(id: 3, farmId: 1, identification: 'Único', area: 1),
        ],
      ),
    );
    expect(find.text('Único'), findsWidgets);
    expect(find.text('1 talhão, 1 ha no total'), findsNothing);
  });

  testPage('sem dados e sem sinal: erro inline com nova tentativa', (
    tester,
  ) async {
    await _pump(tester, const FieldsPage(), null, fail: true);
    await tester.pump();
    expect(find.byType(AppAlert), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
  });

  testPage('muitos talhões rolam sem erro', (tester) async {
    final many = [
      for (var i = 0; i < 300; i++)
        Field(
          id: 100 + i,
          farmId: 1,
          identification: 'Talhão $i',
          area: 10.0 + i,
        ),
    ];
    await _pump(tester, const FieldsPage(), _snap(fields: many));
    expect(find.textContaining('300 talhões'), findsNothing); // sem contagem sob o título
    expect(tester.takeException(), isNull);
  });

  for (final w in widths) {
    testPage('ficha do talhão em $w px: resumo, abas e pior caso', (
      tester,
    ) async {
      final today = DateTime.now();
      final ops = [
        for (var i = 0; i < 45; i++)
          Operation(
            id: i,
            fieldId: 5,
            type: OperationType.values[i % 6],
            pending: i.isEven,
            date: DateTime(today.year, today.month, today.day - 10 + i),
            time: '07:30:00',
            area: 12.5,
          ),
      ];
      final visits = [
        Visit(
          id: 1,
          fieldId: 5,
          title: 'Monitoramento de pragas com título extremamente longo que não cabe em uma linha de celular',
          date: DateTime(2026, 11, 2),
          open: true,
          diagnostico: 'Lagarta do cartucho em estágio inicial nas bordas do talhão, com folhas raspadas',
          photoKeys: const ['a', 'b'],
          diagnosticItems: const [
            DiagnosticItem(name: 'Lagarta-do-cartucho', nivel: 'SEVERO'),
            DiagnosticItem(name: 'Cigarrinha', nivel: 'LEVE'),
            DiagnosticItem(name: 'Ferrugem asiática', nivel: 'MODERADO'),
            DiagnosticItem(name: 'Percevejo', nivel: 'LEVE'),
          ],
        ),
      ];
      await _pump(
        tester,
        const FieldPage(fieldId: 5),
        _snap(operations: ops, visits: visits),
        width: w,
      );

      expect(
        find.text('Resumo do talhão'),
        findsNothing,
      ); // rótulo só para leitor de tela
      expect(find.text('Próxima operação'), findsOneWidget);
      expect(find.text('Operações feitas'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Registrar visita'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Registrar visita'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.textContaining('Aguardando envio'), findsNothing);

      await tester.tap(find.textContaining('Operações').last);
      await tester.pump();
      expect(find.textContaining('Mostrando 1 a 20 de 45'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Mostrar mais'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Mostrar mais'));
      await tester.pump();
      await tester.tap(find.text('Mostrar mais'));
      await tester.pump();
      expect(find.textContaining('Mostrando 1 a 40 de 45'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testPage('ficha sem operações, sem visitas e sem dados do talhão', (
    tester,
  ) async {
    await _pump(tester, const FieldPage(fieldId: 4), _snap());
    expect(find.text('Nenhuma agendada'), findsOneWidget);
    expect(find.text('Não informada'), findsOneWidget);
    expect(find.text('Solo: não informado'), findsOneWidget);
    expect(find.text('Nenhuma visita neste talhão'), findsOneWidget);
    await tester.tap(find.textContaining('Operações').last);
    await tester.pump();
    expect(find.text('Nenhuma operação nesta safra'), findsOneWidget);
  });

  testPage('talhão inexistente mostra aviso com saída', (tester) async {
    await _pump(tester, const FieldPage(fieldId: 999), _snap());
    expect(find.text('Talhão não encontrado'), findsOneWidget);
    expect(find.text('Voltar para talhões'), findsOneWidget);
  });

  testWidgets('visita que só espera envio (sem erro) não ganha seção e some do "Envio parado"', (tester) async {
    final stack = VisitStack();
    addTearDown(() async {
      stack.pending.closeAccount();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      stack.pending.dispose();
      await stack.local.close();
    });
    await tester.runAsync(() async {
      await stack.local.seed('fields', {'id': 3, 'farmId': 1, 'identification': 'Talhão 1'});
      await stack.repository().create(
        fieldId: 3,
        title: 'Visita offline',
        date: DateTime(2026, 11, 4),
        clientRequestId: 'k',
      );
      await stack.pending.start();
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await _pump(tester, const FieldPage(fieldId: 3), _snap(), pending: stack.pending);
    expect(find.text('Aguardando envio'), findsNothing);
    expect(find.text('Envio parado'), findsNothing);
    expect(find.text('Tentar enviar de novo'), findsNothing);
  });

  testWidgets(
    'visita com erro de envio: motivo escrito, tentar de novo e descartar com confirmação',
    (tester) async {
      final stack = VisitStack();
      addTearDown(() async {
        stack.pending.closeAccount();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        stack.pending.dispose();
        await stack.local.close();
      });
      await tester.runAsync(() async {
        await stack.local.seed('fields', {'id': 3, 'farmId': 1, 'identification': 'Talhão 1'});
        await stack.repository().create(
          fieldId: 3,
          title: 'Visita offline',
          date: DateTime(2026, 11, 4),
          clientRequestId: 'k',
        );
        await stack.local.db.update(stack.local.db.outboxEntries).write(
          const OutboxEntriesCompanion(state: Value(OutboxStates.blocked), lastError: Value('Foto grande demais.')),
        );
        await stack.pending.start();
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await _pump(tester, const FieldPage(fieldId: 3), _snap(), pending: stack.pending);
      expect(find.text('Aguardando envio'), findsNothing);
      expect(find.text('Nenhuma visita neste talhão'), findsNothing, reason: 'a lista não está vazia');
      expect(find.text('Envio parado'), findsNWidgets(2), reason: 'o título da seção e o selo da visita');
      expect(find.text('Foto grande demais.'), findsOneWidget);
      await tester.ensureVisible(find.text('Descartar visita'));
      await tester.pump();
      await tester.tap(find.text('Descartar visita'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar esta visita'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Visita offline'), findsOneWidget);

      await tester.tap(find.text('Tentar enviar de novo'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      expect((await tester.runAsync(stack.local.outbox))!.single.state, OutboxStates.pending);
    },
  );
}
