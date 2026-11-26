import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/cycles/cycle_models.dart';
import 'package:safralogic_mobile/features/cycles/cycle_pendencies.dart';
import 'package:safralogic_mobile/features/cycles/operation_cost_repository.dart';

import '../support/local_support.dart';
import '../support/register_local.dart';

Map<String, Object?> opJson(int id, {int cycleId = 2, Object? cost, String status = 'PENDING'}) => {
      'id': id,
      'fieldId': 3,
      'cycleId': cycleId,
      'type': 'SPRAYING',
      'status': status,
      'date': '2026-11-01',
      'time': '08:00:00',
      'area': 10.0,
      'cost': cost,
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

  test('Cycle lê a colheita e o preço esperado do servidor', () {
    final c = Cycle.fromJson({
      ...cycleJson(2, 'ACTIVE'),
      'harvestedBags': 500,
      'harvestedAreaHectares': 10.5,
      'salePricePerBag': 70,
      'expectedSalePricePerBag': 120.5,
    });
    expect(c.harvestedBags, 500);
    expect(c.harvestedAreaHectares, 10.5);
    expect(c.salePricePerBag, 70);
    expect(c.expectedSalePricePerBag, 120.5);
    expect(Cycle.fromJson(cycleJson(2, 'ACTIVE')).harvestedBags, isNull);
  });

  test('lançar colheita grava no aparelho e enfileira o PUT /cycles/{id}/harvest', () async {
    await repos.cycles.recordHarvest(2, bags: 500, areaHectares: 10.5, salePricePerBag: 70);

    final cycle = (await repos.cycles.ofField(3)).single;
    expect(cycle.harvestedBags, 500);
    expect(cycle.harvestedAreaHectares, 10.5);
    expect(cycle.salePricePerBag, 70);

    final entry = (await local.outbox()).single;
    expect(entry.kind, 'harvest');
    expect(methodOf(entry), 'PUT');
    expect(pathOf(entry), '/cycles/2/harvest');
    expect(bodyOf(entry), {'harvestedBags': 500, 'harvestedAreaHectares': 10.5, 'salePricePerBag': 70});
  });

  test('colheita sem área nem preço manda só as sacas (o servidor usa a área do talhão)', () async {
    await repos.cycles.recordHarvest(2, bags: 500);
    expect(bodyOf((await local.outbox()).single), {'harvestedBags': 500});
  });

  test('preço esperado: grava e apaga com null (PATCH /cycles/{id}/expected-price)', () async {
    await repos.cycles.changeExpectedPrice(2, 120.5);
    expect((await repos.cycles.ofField(3)).single.expectedSalePricePerBag, 120.5);
    var entry = (await local.outbox()).single;
    expect(entry.kind, 'expectedPrice');
    expect(methodOf(entry), 'PATCH');
    expect(pathOf(entry), '/cycles/2/expected-price');
    expect(bodyOf(entry), {'expectedSalePricePerBag': 120.5});

    await repos.cycles.changeExpectedPrice(2, null);
    expect((await repos.cycles.ofField(3)).single.expectedSalePricePerBag, isNull);
    entry = (await local.outbox()).last;
    expect(bodyOf(entry), {'expectedSalePricePerBag': null});
  });

  test('custo: lista só operações da safra sem custo e grava PATCH /operations/{id}/cost', () async {
    await seedRow(local, 'operations', opJson(10), parentEntity: 'fields', parentId: 3);
    await seedRow(local, 'operations', opJson(11, cost: 150.5), parentEntity: 'fields', parentId: 3);
    await seedRow(local, 'operations', opJson(12, cycleId: 9), parentEntity: 'fields', parentId: 3);
    // O servidor às vezes manda o cycleId como texto; a safra é a mesma.
    await seedRow(local, 'operations', {...opJson(13), 'cycleId': '2'}, parentEntity: 'fields', parentId: 3);
    final repo = OperationCostRepository(local.data);

    final pending = await repo.withoutCost(fieldId: 3, cycleId: 2);
    expect(pending.map((o) => o['id']).toSet(), {10, 13});

    await repo.update(10, 99.9);
    expect((await repo.withoutCost(fieldId: 3, cycleId: 2)).map((o) => o['id']), [13]);
    final entry = (await local.outbox()).single;
    expect(entry.kind, 'cost');
    expect(methodOf(entry), 'PATCH');
    expect(pathOf(entry), '/operations/10/cost');
    expect(bodyOf(entry), {'cost': 99.9});

    await repo.update(10, null);
    expect(bodyOf((await local.outbox()).last), {'cost': null});
    expect((await repo.withoutCost(fieldId: 3, cycleId: 2)).map((o) => o['id']).toSet(), {10, 13});
  });

  group('pendências do resultado (SeasonResult.calculate)', () {
    CycleResult result(Map<String, Object?> extra) => CycleResult.fromJson({
          'cycleId': 2,
          'name': 'Safra Soja 2026/27',
          'culture': 'Soja',
          'startDate': '2026-10-01',
          'status': 'ACTIVE',
          'operationsWithoutCost': 0,
          'areaHectares': 10.0,
          ...extra,
        });

    test('tudo preenchido: nada falta', () {
      expect(
        pendenciesOf(result({'totalCost': 100, 'harvestedBags': 500, 'salePricePerBag': 70})),
        isEmpty,
      );
    });
    test('custo parcial conta como pendência, no singular e no plural', () {
      final one = pendenciesOf(result({'operationsWithoutCost': 1, 'totalCost': 10, 'harvestedBags': 5, 'salePricePerBag': 1}));
      expect(one.single.kind, PendencyKind.cost);
      expect(one.single.title, 'Informe o custo de 1 operação');
      expect(one.single.effect, contains('parcial'));
      final many = pendenciesOf(result({'operationsWithoutCost': 3, 'harvestedBags': 5, 'salePricePerBag': 1}));
      expect(many.single.title, 'Informe o custo de 3 operações');
      expect(many.single.effect, contains('Sem ele não há custo total'));
    });
    test('sem sacas e sem preço é uma pendência só; em andamento pede também o preço esperado', () {
      final list = pendenciesOf(result({'totalCost': 10}));
      expect(list.map((p) => p.kind), [PendencyKind.harvest, PendencyKind.expectedPrice]);
      expect(list.first.title, 'Lance a colheita e o preço da saca');
    });
    test('safra encerrada não pede preço esperado', () {
      final list = pendenciesOf(result({'totalCost': 10, 'status': 'COMPLETED'}));
      expect(list.map((p) => p.kind), [PendencyKind.harvest]);
    });
    test('sacas sem preço pede o preço; preço sem sacas pede as sacas', () {
      expect(pendenciesOf(result({'totalCost': 1, 'harvestedBags': 5})).single.title, 'Informe o preço da saca');
      expect(pendenciesOf(result({'totalCost': 1, 'salePricePerBag': 5})).single.title, 'Lance as sacas colhidas');
    });
    test('área ausente pede a área do talhão', () {
      final list = pendenciesOf(result({'totalCost': 1, 'harvestedBags': 5, 'salePricePerBag': 1, 'areaHectares': null}));
      expect(list.single.kind, PendencyKind.area);
    });
  });
}
