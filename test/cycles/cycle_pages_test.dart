import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/cycles/cycle_models.dart';
import 'package:safralogic_mobile/features/cycles/cycle_results_repository.dart';
import 'package:safralogic_mobile/features/cycles/cycles_tab.dart';
import 'package:safralogic_mobile/features/cycles/expected_price_page.dart';
import 'package:safralogic_mobile/features/cycles/harvest_form_page.dart';
import 'package:safralogic_mobile/features/cycles/cycle_result_page.dart';
import 'package:safralogic_mobile/features/cycles/operation_cost_pages.dart';
import 'package:safralogic_mobile/features/cycles/operation_cost_repository.dart';

import '../support/fake_backend.dart';
import '../support/local_support.dart';
import '../support/onda4_support.dart';
import '../support/register_local.dart';

Map<String, Object?> resultJson({Map<String, Object?> extra = const {}}) => {
      'cycleId': 2,
      'name': 'Safra Soja 2022',
      'culture': 'Soja',
      'startDate': '2025-10-01',
      'status': 'ACTIVE',
      'operationsWithoutCost': 0,
      'totalCost': 15000,
      'areaHectares': 10,
      'harvestedBags': 600,
      'salePricePerBag': 125,
      'costPerHectare': 1500,
      'productivityBagsPerHectare': 60,
      'costPerBag': 25,
      'grossRevenue': 75000,
      'operationalProfit': 60000,
      'profitabilityPercent': 400,
      'breakEvenBagsPerHectare': 12,
      'expectedSalePricePerBag': null,
      'breakEvenPriceSource': 'HARVEST',
      ...extra,
    };

void main() {
  late TestLocal local;
  late Repos repos;

  setUp(() async {
    local = TestLocal();
    repos = Repos(local);
    await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
    await seedRow(local, 'farms', farmJson(1, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
    await seedRow(local, 'fields', fieldJson(3), parentEntity: 'farms', parentId: 1);
    await seedRow(local, 'cycles', cycleJson(2, 'ACTIVE'), parentEntity: 'fields', parentId: 3);
  });
  tearDown(() => local.close());

  Cycle cycle({String status = 'ACTIVE', Map<String, Object?> extra = const {}}) =>
      Cycle.fromJson({...cycleJson(2, status), ...extra});

  void bigScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('Lançar colheita', () {
    Future<void> open(WidgetTester tester, {Cycle? c}) async {
      bigScreen(tester);
      await tester.pumpWidget(host(HarvestFormPage(cycle: c ?? cycle(), fieldArea: 150.5, repository: repos.cycles)));
    }

    testWidgets('sacas são obrigatórias e o aviso aparece no campo, sem gravar', (tester) async {
      await open(tester);
      expect(find.text('Lançar colheita'), findsWidgets);
      await tester.tap(find.text('Salvar colheita'));
      await tester.pump();
      expect(find.text('Informe as sacas colhidas.'), findsOneWidget);
      expect(local.writes, 0);
    });

    testWidgets('valor fora da faixa avisa no campo certo', (tester) async {
      await open(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '1,234');
      await tester.enterText(fields.at(1), '0');
      await tester.enterText(fields.at(2), '1,234');
      await tester.tap(find.text('Salvar colheita'));
      await tester.pump();
      expect(find.text('Use até 2 casas decimais.'), findsNWidgets(2));
      expect(find.text('Digite uma área maior que zero, ou deixe vazio.'), findsOneWidget);
      expect(local.writes, 0);
    });

    testWidgets('área colhida maior que a do talhão é recusada no campo', (tester) async {
      await open(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '600');
      await tester.enterText(fields.at(1), '200');
      await tester.tap(find.text('Salvar colheita'));
      await tester.pump();
      expect(find.text('A área colhida não pode ser maior que a do talhão (150,5 ha).'), findsOneWidget);
      expect(local.writes, 0);
    });

    testWidgets('colheita válida entra na fila e fecha', (tester) async {
      bigScreen(tester);
      bool? result;
      await tester.pumpWidget(host(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => result = await Navigator.of(context).push<bool>(MaterialPageRoute(
              builder: (_) => HarvestFormPage(cycle: cycle(), fieldArea: 150.5, repository: repos.cycles),
            )),
            child: const Text('abrir'),
          ),
        ),
      )));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '1.250,5');
      await tester.enterText(fields.at(2), '125');
      await tester.tap(find.text('Salvar colheita'));
      await tester.pumpAndSettle();

      final entry = (await tester.runAsync(local.outbox))!.single;
      expect(pathOf(entry), '/cycles/2/harvest');
      expect(bodyOf(entry), {'harvestedBags': 1250.5, 'salePricePerBag': 125});
      expect(result, isTrue);
    });

    testWidgets('corrigir traz os valores atuais e muda o título', (tester) async {
      await open(tester, c: cycle(extra: {'harvestedBags': 500, 'harvestedAreaHectares': 10.5, 'salePricePerBag': 70}));
      expect(find.text('Corrigir colheita'), findsWidgets);
      expect(find.widgetWithText(TextField, '500,00'), findsOneWidget);
      expect(find.widgetWithText(TextField, '10,50'), findsOneWidget);
      expect(find.widgetWithText(TextField, '70,00'), findsOneWidget);
    });
  });

  group('Preço esperado', () {
    testWidgets('zero avisa; valor válido entra na fila; apagar manda null', (tester) async {
      bigScreen(tester);
      await tester.pumpWidget(host(ExpectedPricePage(
        cycle: cycle(extra: {'expectedSalePricePerBag': 100}),
        repository: repos.cycles,
      )));
      expect(find.text('Alterar preço esperado'), findsWidgets);
      expect(find.text('Preço informado hoje: R\$ 100,00'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '0');
      await tester.tap(find.text('Salvar preço'));
      await tester.pump();
      expect(find.text('Digite um preço maior que zero, ou deixe em branco para apagar.'), findsOneWidget);
      expect(local.writes, 0);

      await tester.tap(find.text('Apagar preço esperado'));
      await tester.pumpAndSettle();
      final entry = (await tester.runAsync(local.outbox))!.single;
      expect(pathOf(entry), '/cycles/2/expected-price');
      expect(bodyOf(entry), {'expectedSalePricePerBag': null});
    });
  });

  group('Resultado da safra', () {
    Future<SpyBackend> open(
      WidgetTester tester, {
      required SpyHandler handler,
      Cycle? c,
    }) async {
      bigScreen(tester);
      final backend = SpyBackend(handler);
      await tester.pumpWidget(host(CycleResultPage(
        cycle: c ?? cycle(),
        fieldId: 3,
        fieldArea: 150.5,
        cycles: repos.cycles,
        results: CycleResultsRepository(dioOn(backend)),
        costs: OperationCostRepository(local.data),
        fields: repos.fields,
      )));
      return backend;
    }

    testWidgets('mostra um dado por linha, com rótulo, e a fonte da conta', (tester) async {
      final backend = await open(tester, handler: (_) => FakeReply(200, resultJson()));
      await tester.pumpAndSettle();
      expect(backend.requests.single.path, '/cycles/2/result');
      for (final label in [
        'Custo total',
        'Área da conta',
        'Custo por hectare',
        'Produtividade',
        'Custo por saca',
        'Receita bruta',
        'Lucro operacional',
        'Lucratividade',
        'Ponto de equilíbrio',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('R\$ 15.000,00'), findsOneWidget);
      expect(find.text('60,00 sc/ha'), findsOneWidget);
      expect(find.text('400,00%'), findsOneWidget);
      expect(find.text('com o preço da colheita'), findsOneWidget);
      expect(find.text('Conta pela Embrapa (Circular Técnica 102)'), findsOneWidget);
      expect(find.text('Falta para fechar a conta'), findsNothing);
      expect(find.text('Corrigir colheita'), findsOneWidget);
    });

    testWidgets('número sem base mostra traço e a pendência leva à ação', (tester) async {
      await open(tester, handler: (_) => FakeReply(200, resultJson(extra: {
            'totalCost': null,
            'operationsWithoutCost': 2,
            'harvestedBags': null,
            'salePricePerBag': null,
            'productivityBagsPerHectare': null,
            'costPerBag': null,
            'grossRevenue': null,
            'operationalProfit': null,
            'profitabilityPercent': null,
            'breakEvenBagsPerHectare': null,
            'breakEvenPriceSource': null,
          })));
      await tester.pumpAndSettle();
      expect(find.text('Falta para fechar a conta'), findsOneWidget);
      expect(find.text('Informe o custo de 2 operações'), findsOneWidget);
      expect(find.text('Lance a colheita e o preço da saca'), findsOneWidget);
      expect(find.text('Informe o preço esperado da saca'), findsOneWidget);
      expect(find.text('Informar custo'), findsOneWidget);
      expect(find.text('Lançar colheita'), findsOneWidget);
      expect(find.text('Informar preço esperado'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
      expect(find.text('Corrigir colheita'), findsNothing);
    });

    testWidgets('pendência de área leva ao formulário do talhão e refaz a conta ao salvar', (tester) async {
      var calls = 0;
      await open(tester, handler: (_) {
        calls++;
        return FakeReply(200, resultJson(extra: calls == 1 ? {'areaHectares': null, 'costPerHectare': null} : {}));
      });
      await tester.pumpAndSettle();
      expect(find.text('Informe a área do talhão'), findsOneWidget);
      await tester.tap(find.text('Editar talhão'));
      await tester.pumpAndSettle();
      expect(find.text('Salvar talhão'), findsOneWidget);
      await tester.tap(find.text('Salvar talhão'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('Informe a área do talhão'), findsNothing);
    });

    testWidgets('safra encerrada não oferece ação, só diz o que faltou', (tester) async {
      await open(
        tester,
        c: cycle(status: 'COMPLETED'),
        handler: (_) => FakeReply(200, resultJson(extra: {'status': 'COMPLETED', 'harvestedBags': null, 'salePricePerBag': null})),
      );
      await tester.pumpAndSettle();
      expect(find.text('Lance a colheita e o preço da saca'), findsOneWidget);
      expect(find.text('Lançar colheita'), findsNothing);
      expect(find.text('Safra encerrada: não dá mais para alterar o que falta.'), findsOneWidget);
    });

    testWidgets('erro mostra a causa e "Tentar de novo" refaz o pedido', (tester) async {
      var calls = 0;
      await open(tester, handler: (_) => ++calls == 1 ? serverError(500, 'Falhou') : FakeReply(200, resultJson()));
      await tester.pumpAndSettle();
      expect(find.text('Tentar de novo'), findsOneWidget);
      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Custo total'), findsOneWidget);
      expect(calls, 2);
    });

    testWidgets('sem sinal diz isso, em vez de erro genérico', (tester) async {
      await open(tester, handler: (_) => throw StateError('offline'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sem sinal'), findsOneWidget);
    });
  });

  group('Custo das operações', () {
    Map<String, Object?> op(int id, {Object? cost, int cycleId = 2}) => {
          'id': id,
          'fieldId': 3,
          'cycleId': cycleId,
          'type': 'FERTILIZING',
          'status': 'COMPLETED',
          'date': '2026-11-01',
          'time': '08:00:00',
          'area': 10.0,
          'cost': cost,
        };

    testWidgets('lista só o que está sem custo; salvar tira a linha e entra na fila', (tester) async {
      bigScreen(tester);
      await tester.runAsync(() async {
        await seedRow(local, 'operations', op(10), parentEntity: 'fields', parentId: 3);
        await seedRow(local, 'operations', op(11, cost: 5.0), parentEntity: 'fields', parentId: 3);
      });
      await tester.pumpWidget(host(OperationCostListPage(
        cycle: cycle(),
        repository: OperationCostRepository(local.data),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Informar custo das operações'), findsWidgets);
      expect(find.text('Adubação'), findsOneWidget);
      expect(find.text('Salvar custo'), findsOneWidget);

      await tester.tap(find.text('Salvar custo'));
      await tester.pump();
      expect(find.text('Digite o custo em reais.'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '1.533,95');
      await tester.tap(find.text('Salvar custo'));
      await tester.pumpAndSettle();
      expect(find.text('Todas as operações têm custo.'), findsOneWidget);
      final entry = (await tester.runAsync(local.outbox))!.single;
      expect(pathOf(entry), '/operations/10/cost');
      expect(bodyOf(entry), {'cost': 1533.95});
    });

    testWidgets('custo de uma operação: aviso no campo, valor válido grava, apagar manda null', (tester) async {
      bigScreen(tester);
      await tester.runAsync(() => seedRow(local, 'operations', op(10, cost: 50.0), parentEntity: 'fields', parentId: 3));
      await tester.pumpWidget(host(OperationCostFormPage(
        operationId: 10,
        title: 'Adubação',
        currentCost: 50,
        repository: OperationCostRepository(local.data),
      )));
      expect(find.widgetWithText(TextField, '50,00'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '-1');
      await tester.tap(find.text('Salvar custo'));
      await tester.pump();
      expect(find.text('Digite um valor em reais, igual ou maior que zero.'), findsOneWidget);
      expect(local.writes, 0);

      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.text('Salvar custo'));
      await tester.pumpAndSettle();
      expect(bodyOf((await tester.runAsync(local.outbox))!.single), {'cost': null});
    });
  });

  group('Comparar safras', () {
    // A safra 2 (ativa) já vem do setUp.
    Future<void> open(WidgetTester tester, List<Map<String, Object?>> cycles, SpyHandler handler) async {
      await tester.runAsync(() async {
        for (final c in cycles) {
          await seedRow(local, 'cycles', c, parentEntity: 'fields', parentId: 3);
        }
      });
      await pumpPage(
        tester,
        CyclesTab(
          fieldId: 3,
          culture: 'Soja',
          repository: repos.cycles,
          results: CycleResultsRepository(dioOn(SpyBackend(handler))),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('com uma safra só não há o que comparar', (tester) async {
      await open(tester, [], (_) => throw StateError('não devia chamar'));
      expect(find.text('Comparar safras'), findsNothing);
    });

    testWidgets('com duas, mostra uma linha por safra com os números da conta', (tester) async {
      await open(tester, [cycleJson(1, 'COMPLETED', end: '2026-03-15')], (r) {
        expect(r.path, '/fields/3/cycles/results');
        return FakeReply(200, [
          resultJson(),
          resultJson(extra: {'cycleId': 1, 'name': 'Safra Soja 2021', 'productivityBagsPerHectare': null, 'status': 'COMPLETED'}),
        ]);
      });
      expect(find.text('Comparar safras'), findsOneWidget);
      expect(find.text('Safra Soja 2021'), findsWidgets);
      expect(find.text('Produtividade'), findsNWidgets(2));
      expect(find.text('60,00 sc/ha'), findsOneWidget);
    });

    testWidgets('falha no comparativo mostra erro com "Tentar de novo"', (tester) async {
      await open(tester, [cycleJson(1, 'COMPLETED', end: '2026-03-15')], (_) => serverError(500, 'x'));
      expect(find.text('Tentar de novo'), findsOneWidget);
    });
  });
}
