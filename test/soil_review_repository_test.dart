import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/soil/review/review_models.dart';
import 'package:safralogic_mobile/features/soil/review/review_repository.dart';

import 'support/laudos_support.dart';

Map<String, dynamic> _payload(Object entry) => jsonDecode((entry as dynamic).payloadJson as String) as Map<String, dynamic>;

void main() {
  late Laudos laudos;

  setUp(() async {
    laudos = await Laudos.open();
    await laudos.seedAnalysis();
    await laudos.seedLayer(layerOf());
    await laudos.seedLayer(layerOf(id: 11, rowIndex: 1, from: 20, to: 40));
  });
  tearDown(() => laudos.close());

  test('laudo e camadas vêm do banco, na ordem do laudo, sem rede', () async {
    final analysis = await laudos.review.analysis(5);
    expect(analysis.fileName, 'laudo-lab.pdf');
    expect(analysis.status, 'EXTRACTED');
    final layers = await laudos.review.layers(5);
    expect(layers.map((l) => l.id), [10, 11]);
    expect(laudos.backend.requests, isEmpty);
  });

  group('correção de camada', () {
    test('grava no aparelho convertendo para a unidade canônica e guarda o original', () async {
      final layer = await laudos.review.review(
        5,
        10,
        values: {ReviewField.calcium: '30'},
        units: {ReviewField.calcium: ReviewUnit.mmolc},
      );
      expect(layer.values[ReviewField.calcium], 3.0);
      expect(layer.readings[ReviewField.calcium], const ValueInUnit(30, ReviewUnit.mmolc));
      expect(layer.edited[ReviewField.calcium]!.originalValue, 2.5);
      expect(layer.edited[ReviewField.calcium]!.originalReadingValue, 25);
      expect(layer.edited[ReviewField.calcium]!.originalReadingUnit, ReviewUnit.mmolc);

      // A lista relê do banco já com a correção.
      final reread = (await laudos.review.layers(5)).first;
      expect(reread.values[ReviewField.calcium], 3.0);

      final entry = (await laudos.local.outbox()).single;
      final request = _payload(entry);
      expect(request['method'], 'PATCH');
      expect(request['path'], '/soil-analyses/5/layers/10');
      expect(request['body'], {
        'values': {'CALCIUM': '30'},
        'units': {'CALCIUM': 'MMOLC_DM3'},
      });
    });

    test('mg/dm³ de potássio usa o peso equivalente do backend', () async {
      final layer = await laudos.review.review(
        5,
        10,
        values: {ReviewField.potassium: '78.2'},
        units: {ReviewField.potassium: ReviewUnit.mgDm3},
      );
      expect(layer.values[ReviewField.potassium], 0.2); // 78,2 / 391,0
    });

    test('duas correções seguidas viram um pedido só, que leva as duas', () async {
      await laudos.review.review(5, 10, values: {ReviewField.calcium: '30'}, units: {ReviewField.calcium: ReviewUnit.mmolc});
      await laudos.review.review(5, 10, values: {ReviewField.magnesium: '1.5'}, units: {});
      final entry = (await laudos.local.outbox()).single;
      expect(_payload(entry)['body'], {
        'values': {'CALCIUM': '30', 'MAGNESIUM': '1.5'},
        'units': {'CALCIUM': 'MMOLC_DM3'},
      });
    });

    test('voltar ao valor lido desfaz a edição, mas o pedido ainda desfaz no servidor', () async {
      await laudos.review.review(5, 10, values: {ReviewField.calcium: '30'}, units: {ReviewField.calcium: ReviewUnit.mmolc});
      final back = await laudos.review.review(
        5,
        10,
        values: {ReviewField.calcium: '25'},
        units: {ReviewField.calcium: ReviewUnit.mmolc},
      );
      expect(back.edited, isEmpty);
      expect(back.values[ReviewField.calcium], 2.5);
      expect(_payload((await laudos.local.outbox()).single)['body']['values'], {'CALCIUM': '25'});
    });

    test('apagar o teor grava nulo', () async {
      final layer = await laudos.review.review(5, 10, values: {ReviewField.phWater: null}, units: {});
      expect(layer.values.containsKey(ReviewField.phWater), isFalse);
      expect(layer.edited[ReviewField.phWater]!.originalValue, 5.4);
    });

    test('confirmar sem correção enfileira o PATCH vazio', () async {
      await laudos.review.review(5, 10, values: {}, units: {});
      expect(_payload((await laudos.local.outbox()).single)['body'], {'values': {}, 'units': {}});
    });

    test('recusa o que a coluna não guarda, com a mensagem do servidor', () async {
      Future<String> message(Map<ReviewField, String?> values, [Map<ReviewField, ReviewUnit> units = const {}]) async {
        try {
          await laudos.review.review(5, 10, values: values, units: units);
        } on DioException catch (e) {
          return (e.response!.data as Map)['messages'].first as String;
        }
        return 'aceitou';
      }

      expect(await message({ReviewField.calcium: '-1'}), 'O valor de Cálcio não pode ser negativo.');
      expect(await message({ReviewField.phWater: '5.456'}), 'Informe pH em água com no máximo 2 casas decimais.');
      expect(await message({ReviewField.phWater: '123'}), 'O valor de pH em água é grande demais para um laudo.');
      expect(await message({ReviewField.potentialAcidity: '5'}, {ReviewField.potentialAcidity: ReviewUnit.mgDm3}),
          'A unidade mg/dm³ não vale para Acidez potencial.');
      expect(await message({}, {ReviewField.calcium: ReviewUnit.cmolc}), 'Unidade informada para um campo que não foi enviado.');
      expect(await laudos.local.outbox(), isEmpty);
    });
  });

  group('ligar a amostra a um talhão', () {
    test('grava a ligação e a profundidade e sobe com PUT', () async {
      await laudos.seedLayer({...layerOf(id: 12, rowIndex: 2), 'depthFromCm': null, 'depthToCm': null});
      await laudos.seed('fields', {'id': 4, 'farmId': 1, 'identification': 'Talhão 4'}, parentEntity: 'farms', parentId: 1);
      final linked = await laudos.review.link(5, 12, fieldId: 4, depthFromCm: 0, depthToCm: 20);
      expect(linked.fieldId, 4);
      expect(linked.depthFromLink, isTrue);
      expect(linked.depthFromCm, 0);
      final request = _payload((await laudos.local.outbox()).single);
      expect(request['method'], 'PUT');
      expect(request['path'], '/soil-analyses/5/layers/12/field');
      expect(request['body'], {'fieldId': 4, 'depthFromCm': 0, 'depthToCm': 20});
    });

    test('desligar leva junto a profundidade que só existia por causa da ligação', () async {
      await laudos.seedLayer({...layerOf(id: 12, rowIndex: 2), 'fieldId': 4, 'depthFromLink': true});
      final unlinked = await laudos.review.link(5, 12);
      expect(unlinked.fieldId, isNull);
      expect(unlinked.depthFromCm, isNull);
    });

    test('talhão de outra fazenda e profundidade já impressa são recusados', () async {
      await laudos.seed('farms', {'id': 2, 'producerId': 1, 'name': 'Outra', 'state': 'SP'}, parentEntity: 'producers', parentId: 1);
      await laudos.seed('fields', {'id': 9, 'farmId': 2, 'identification': 'De fora'}, parentEntity: 'farms', parentId: 2);
      await expectLater(laudos.review.link(5, 10, fieldId: 9), throwsA(isA<DioException>()));
      await laudos.seed('fields', {'id': 4, 'farmId': 1, 'identification': 'T4'}, parentEntity: 'farms', parentId: 1);
      await expectLater(laudos.review.link(5, 10, fieldId: 4, depthFromCm: 0, depthToCm: 20), throwsA(isA<DioException>()));
      expect(await laudos.local.outbox(), isEmpty);
    });
  });

  group('classes e adubação, no aparelho', () {
    test('interpretação sai do manual da região da fazenda, sem rede', () async {
      final result = await laudos.review.interpretation(5, 10);
      expect(result.manual, isNotNull);
      expect(result.attributes.map((a) => a.attribute), containsAll(['CALCIUM', 'MAGNESIUM', 'POTASSIUM']));
      expect(result.attributes.firstWhere((a) => a.attribute == 'CALCIUM').available, isTrue);
      expect(laudos.backend.requests, isEmpty);
    });

    test('adubação da soja devolve doses; produtividade fora de 0,1 a 30 é recusada', () async {
      final fertilization = await laudos.review.fertilization(5, 10, const FertilizationRequest(expectedYield: 3.5));
      expect(fertilization.doses, isNotEmpty);
      expect(fertilization.cropLabel, 'Soja');
      for (final bad in [0.0, 0.09, 30.1, -1.0]) {
        await expectLater(
          laudos.review.fertilization(5, 10, FertilizationRequest(expectedYield: bad)),
          throwsA(isA<DioException>()),
          reason: '$bad t/ha',
        );
      }
      await laudos.review.fertilization(5, 10, const FertilizationRequest(expectedYield: 0.1));
      await laudos.review.fertilization(5, 10, const FertilizationRequest(expectedYield: 30));
    });

    test('histórico de no máximo 3 cultivos, de 0 a 400 sacas e de 1 a 3 anos', () {
      CropHistoryItem item({double sacks = 60, int years = 1}) =>
          CropHistoryItem(type: 'LEGUME', sacksPerHectare: sacks, yearsAgo: years);
      expect(FertilizationRequest.violation(3.5, [item(), item(years: 2), item(years: 3)]), isNull);
      expect(FertilizationRequest.violation(3.5, List.filled(4, item())), contains('no máximo 3'));
      expect(FertilizationRequest.violation(3.5, [item(sacks: 401)]), contains('0 e 400'));
      expect(FertilizationRequest.violation(3.5, [item(years: 4)]), contains('1, 2 ou 3'));
      expect(FertilizationRequest.violation(null), isNotNull);
    });
  });
}
