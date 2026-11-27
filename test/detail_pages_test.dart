import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/core/widgets/app_alert.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/agenda/operation_detail_page.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_detail_page.dart';

import 'support/fake_backend.dart';
import 'support/local_support.dart';

/// Agenda com um talhão e uma fazenda, sem rede.
class _FakeAgenda extends AgendaController {
  _FakeAgenda(super.repository);

  int refreshes = 0;

  @override
  Field? field(int id) => const Field(
    id: 1,
    farmId: 1,
    identification: 'Talhão 7 da encosta norte com nome muito comprido para testar quebra de linha',
  );

  @override
  Farm? farm(int id) =>
      const Farm(id: 1, name: 'Fazenda Santa Maria do Rio Verde de Cima');

  @override
  Future<void> refresh() async => refreshes++;
}

late TestLocal lastLocal;

Future<(FakeBackend, _FakeAgenda)> _pump(
  WidgetTester tester,
  Widget page, {
  double width = 390,
  FakeHandler? handler,
  bool signedIn = true,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final backend = FakeBackend(handler ?? (_) => FakeReply(200, {}));
  final service = buildAuthService(backend);
  if (signedIn) await service.storage.save(accessToken: sampleAccessToken);
  final auth = AuthController(service);
  final api = ApiClient(auth: service, onSessionExpired: auth.sessionExpired)
    ..dio.httpClientAdapter = backend;
  final agenda = _FakeAgenda(AgendaRepository());
  final local = TestLocal(dio: api.dio);
  addTearDown(local.close);
  await tester.runAsync(() => local.seed('operations', {'id': 5, 'fieldId': 1, 'date': '2026-11-20'}));
  lastLocal = local;

  await tester.pumpWidget(
    AppScope(
      local: local.data,
      auth: auth,
      api: api,
      agenda: agenda,
      settings: AppSettings(),
      child: MaterialApp(theme: AppTheme.light(), home: page),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  return (backend, agenda);
}

Operation _operation({
  bool pending = true,
  OperationType type = OperationType.harvesting,
  double? cost,
}) => Operation(
  id: 5,
  fieldId: 1,
  type: type,
  pending: pending,
  date: DateTime.now(),
  time: '07:30:00',
  area: 1234.5,
  equipment: 'Colheitadeira John Deere S790 com plataforma de 40 pés e equipamento extra',
  operator: 'José Aparecido de Oliveira Santos Filho',
  cropVariety: 'Variedade com nome enorme sem espaços: ${'ABCDEFGHIJ' * 6}',
  estimatedYield: 62.5,
  grainMoisture: 13,
  destination: 'Cooperativa',
  cost: cost,
);

void main() {
  for (final width in [320.0, 390.0, 1024.0]) {
    testWidgets(
      'operação pendente em ${width.toInt()} px, dados de pior caso sem estouro',
      (tester) async {
        await _pump(
          tester,
          OperationDetailPage(operation: _operation()),
          width: width,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Colheita'), findsWidgets);
        expect(find.text('Pendente'), findsOneWidget);
        expect(find.text('Onde'), findsOneWidget);
        expect(find.text('Quando'), findsOneWidget);
        expect(find.text('Hoje, ${_today()}'), findsOneWidget);
        expect(find.text('Concluir operação'), findsOneWidget);
        expect(
          tester.getSize(find.byType(FilledButton)).height,
          greaterThanOrEqualTo(48),
        );
      },
    );
  }

  testWidgets('operação concluída fica só leitura e oferece Reabrir', (
    tester,
  ) async {
    await _pump(
      tester,
      OperationDetailPage(operation: _operation(pending: false)),
    );

    expect(find.text('Concluída'), findsOneWidget);
    expect(find.text('Reabrir operação'), findsOneWidget);
    expect(find.text('Concluir operação'), findsNothing);
  });

  testWidgets('operação sem campos opcionais não mostra bloco vazio', (
    tester,
  ) async {
    final bare = Operation(
      id: 1,
      fieldId: 1,
      type: OperationType.spraying,
      pending: true,
      date: DateTime(2026, 11, 20),
    );
    await _pump(tester, OperationDetailPage(operation: bare));

    expect(find.text('Produto'), findsNothing);
    expect(find.text('Execução'), findsNothing);
    expect(find.text('Hora'), findsNothing);
  });

  testWidgets('concluir pede confirmação; cancelar não chama a API', (
    tester,
  ) async {
    final (backend, _) = await _pump(
      tester,
      OperationDetailPage(operation: _operation()),
    );

    await tester.tap(find.text('Concluir operação'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Concluir colheita?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(backend.requests, isEmpty);
  });

  testWidgets('confirmar concluir manda o pedido e fecha', (
    tester,
  ) async {
    final (backend, _) = await _pump(
      tester,
      OperationDetailPage(operation: _operation()),
    );

    await tester.tap(find.text('Concluir operação'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Concluir'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 300));

    expect(backend.last.method, 'PUT');
    expect(backend.last.path, contains('/operations/5/finalize'));
  });

  testWidgets('concluir sem sinal marca no aparelho e fica na fila', (tester) async {
    await _pump(
      tester,
      OperationDetailPage(operation: _operation()),
      handler: (_) => throw StateError('offline'),
    );

    await tester.tap(find.text('Concluir operação'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Concluir'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 300));

    final saved = await tester.runAsync(() => lastLocal.data.byId('operations', 5));
    final queued = (await tester.runAsync(lastLocal.outbox))!;
    expect(saved?['status'], 'COMPLETED');
    expect(queued.single.kind, 'finalize');
    expect(find.byType(AppAlert), findsNothing);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'visita em ${width.toInt()} px, dados de pior caso sem estouro',
      (tester) async {
        final visit = Visit(
          id: 1,
          fieldId: 1,
          title: 'Monitoramento quinzenal da lavoura com um título que não cabe numa linha só em tela pequena',
          date: DateTime(2026, 11, 2),
          open: true,
          diagnostico: 'Texto longo. ' * 60,
          atividades: 'Atividade',
          proximasEtapas: 'Voltar em 15 dias',
          photoKeys: List.generate(7, (i) => 'fotos/$i.jpg'),
          diagnosticItems: [
            const DiagnosticItem(
              name: 'Lagarta-do-cartucho-do-milho-spodoptera-frugiperda-resistente',
              nivel: 'SEVERO',
              type: 'PEST',
            ),
            const DiagnosticItem(
              name: 'Ferrugem',
              nivel: 'MODERADO',
              type: 'DISEASE',
            ),
            const DiagnosticItem(name: 'Boro', nivel: 'LEVE'),
          ],
        );
        await _pump(tester, VisitDetailPage(visit: visit), width: width);
        await tester.pump(const Duration(milliseconds: 300));

        expect(tester.takeException(), isNull);
        expect(find.text('Em aberto'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Leve'), 300);
        expect(find.text('Severo', skipOffstage: false), findsOneWidget);
        expect(find.text('Moderado', skipOffstage: false), findsOneWidget);
        expect(find.text('Leve', skipOffstage: false), findsOneWidget);
        expect(find.text('Itens diagnósticos', skipOffstage: false), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      },
    );
  }

  testWidgets(
    'visita vazia: sem fotos nem itens, mostra o estado vazio e some o que não há',
    (tester) async {
      final visit = Visit(
        id: 1,
        fieldId: 1,
        title: 'V',
        date: DateTime(2026, 11, 2),
        open: false,
      );
      await _pump(tester, VisitDetailPage(visit: visit));

      expect(find.text('Finalizada'), findsOneWidget);
      expect(find.text('Nenhuma foto nesta visita'), findsOneWidget);
      expect(find.text('Itens diagnósticos', skipOffstage: false), findsNothing);
      expect(find.text('O que foi visto'), findsNothing);
      expect(find.text('Próximas etapas'), findsNothing);
    },
  );

  testWidgets('foto que não carrega mostra o aviso e tenta de novo ao tocar', (
    tester,
  ) async {
    final visit = Visit(
      id: 1,
      fieldId: 1,
      title: 'V',
      date: DateTime(2026, 11, 2),
      open: false,
      photoKeys: const ['a.jpg'],
    );
    final (backend, _) = await _pump(
      tester,
      VisitDetailPage(visit: visit),
      handler: (_) => throw StateError('offline'),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Tentar de novo'), findsOneWidget);
    final before = backend.requests.length;
    await tester.ensureVisible(find.text('Tentar de novo'));
    await tester.pump();
    await tester.tap(find.text('Tentar de novo'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(backend.requests.length, greaterThan(before));
  });

  testWidgets('operação com custo mostra o valor e oferece corrigir, também depois de concluída', (tester) async {
    await _pump(
      tester,
      OperationDetailPage(operation: _operation(pending: false, cost: 1533.95)),
    );
    tester.view.physicalSize = const Size(390, 2400);
    await tester.pump();
    expect(find.text('Custo'), findsOneWidget);
    expect(find.text('R\$ 1.533,95'), findsOneWidget);
    expect(find.text('Alterar custo'), findsOneWidget);
    expect(find.text('Informar custo'), findsNothing);
  });

  testWidgets('operação sem custo não inventa valor e oferece informar o custo', (tester) async {
    await _pump(tester, OperationDetailPage(operation: _operation()));
    tester.view.physicalSize = const Size(390, 2400);
    await tester.pump();
    expect(find.text('Custo'), findsNothing);
    expect(find.text('Informar custo'), findsOneWidget);
    await tester.tap(find.text('Informar custo'));
    await tester.pumpAndSettle();
    expect(find.text('Custo da operação'), findsWidgets);
    expect(find.text('Salvar custo'), findsOneWidget);
  });
}

String _today() {
  final d = DateTime.now();
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}
