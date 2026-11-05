import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/calculator_method.dart';
import 'package:safralogic_mobile/features/calculator/calculator_repository.dart';

import 'package:safralogic_mobile/core/sync/engine/record_store.dart';

import 'support/fake_backend.dart';
import 'support/laudos_support.dart';

const _limingBody = {
  'sample': {
    'calcium': '2.5',
    'magnesium': '1.2',
    'potassium': '0.30',
    'sodium': null,
    'aluminum': null,
    'potentialAcidity': '6.0',
    'unit': 'CMOLC_DM3',
  },
  'targetBaseSaturation': '60',
  'limestonePrnt': '85',
  'areaHectares': '12.5',
  'application': {'incorporationDepthCm': '20', 'coveredSurfacePercent': '100'},
  'stateUf': 'GO',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Laudos laudos;
  CalculatorRepository repository() => CalculatorRepository(local: laudos.local.data, dio: laudos.dio);

  tearDown(() => laudos.close());

  test('região, culturas e cálculo vêm do aparelho, sem chamar a rede', () async {
    laudos = await Laudos.open();
    final calculator = repository();
    expect((await calculator.region('GO')).limingMethods, isNotEmpty);
    expect(await calculator.limingCrops(), isNotEmpty);
    expect(await calculator.gypsumCrops(), isNotEmpty);
    expect(await calculator.cropDefaults('GO', 'Soja'), isNotNull);
    final result = await calculator.calculate(CalcMethod.limingBase, _limingBody);
    expect(result['dosePerHectareTons'], isNotNull);
    expect(laudos.backend.requests, isEmpty);
  });

  test('entrada que o motor recusa vira erro 400 com a mensagem, como o servidor responderia', () async {
    laudos = await Laudos.open();
    final body = {..._limingBody, 'limestonePrnt': '0'};
    await expectLater(
      repository().calculate(CalcMethod.limingBase, body),
      throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 400)),
    );
  });

  test('salvar grava no histórico do aparelho, com id negativo, e enfileira só a entrada', () async {
    laudos = await Laudos.open();
    final saved = await repository().save(3, CalcMethod.limingBase, _limingBody, clientRequestId: 'chave-1');
    expect(saved.id, isNegative);
    expect(saved.method, 'LIMING_BASE_SATURATION');
    expect(saved.automatic, isFalse);
    expect(saved.formula, isNotNull);

    final entry = (await laudos.local.outbox()).single;
    final request = jsonDecode(entry.payloadJson) as Map<String, dynamic>;
    expect(request['path'], '/fields/3/agro-calculations/liming?clientRequestId=chave-1');
    expect(request['body'], _limingBody);

    final page = await repository().history(3, 0);
    expect(page.items.single.id, saved.id);
    expect(page.totalElements, 1);
  });

  test('com a origem do laudo a rota leva a camada e o documento a descreve', () async {
    laudos = await Laudos.open();
    await laudos.seedAnalysis();
    await laudos.seedLayer(layerOf());
    final saved = await repository().save(3, CalcMethod.limingBase, _limingBody, soilAnalysisLayerId: 10, clientRequestId: 'c');
    final request = jsonDecode((await laudos.local.outbox()).single.payloadJson) as Map<String, dynamic>;
    expect(request['path'], '/fields/3/agro-calculations/liming?clientRequestId=c&soilAnalysisLayerId=10');
    expect((await laudos.local.data.byId('soil-calculations', saved.id))!['reportOrigin'],
        'laudo-lab.pdf, Lab Solo Vivo, camada de 0 a 20 cm');
  });

  test('talhão que ainda não subiu: o caminho leva a referência e o cálculo fica ligado a ele', () async {
    laudos = await Laudos.open();
    final field = await laudos.local.data.create(
      'fields',
      parentId: 1,
      parentPath: 'farms',
      data: {'farmId': 1, 'identification': 'Novo', 'area': 5},
      request: _post(),
    );
    await repository().save(field['id'] as int, CalcMethod.limingBase, _limingBody, clientRequestId: 'c');
    final entries = await laudos.local.outbox();
    final request = jsonDecode(entries.last.payloadJson) as Map<String, dynamic>;
    expect(request['path'], matches(RegExp(r'^/fields/@local:[0-9a-f-]{36}/agro-calculations/liming\?clientRequestId=c$')));
  });

  test('excluir some do histórico na hora e sobe o DELETE; cálculo que nunca subiu sai sem chamar o servidor', () async {
    laudos = await Laudos.open(handler: (_) => FakeReply(204));
    await laudos.seed(
      'soil-calculations',
      {'id': 4, 'fieldId': 3, 'method': 'LIMING_SMP_INDEX', 'result': {}, 'createdAt': '2026-11-05T10:00:00'},
      parentEntity: 'fields',
      parentId: 3,
    );
    await repository().delete(4);
    expect((await repository().history(3, 0)).items, isEmpty);
    await laudos.settle();
    expect(laudos.backend.where('DELETE', '/agro-calculations/4'), hasLength(1));
  });

  test('sem sinal, o PDF vira prévia do aparelho e o CSV sai do histórico local', () async {
    laudos = await Laudos.open();
    final calculator = repository();
    final pending = await calculator.save(3, CalcMethod.limingBase, _limingBody);

    final pdf = await calculator.pdf(pending.id);
    expect(pdf.onDevice, isTrue);
    expect(String.fromCharCodes(pdf.bytes.take(5)), '%PDF-');

    final csv = await calculator.csv(3);
    expect(csv.onDevice, isTrue);
    final text = utf8.decode(csv.bytes.sublist(3));
    expect(csv.bytes.take(3), [0xEF, 0xBB, 0xBF]);
    expect(text, startsWith('"Data";"Cálculo";"Método";"Tipo";"Campo";"Valor";"Unidade"\r\n'));
    expect(text, contains('"Necessidade de calagem pelo método da saturação por bases"'));
    expect(text, contains('"entrada";"Área";"12,5";"ha"'));

    await expectLater(calculator.pdf(9), throwsA(isA<DioException>()));
  });

  test('com sinal, PDF e CSV seguem os do servidor, sem marca de aparelho', () async {
    laudos = await Laudos.open(handler: (_) => FakeReply(200, 'arquivo'));
    await laudos.seed(
      'soil-calculations',
      {'id': 9, 'fieldId': 3, 'method': 'LIMING_SMP_INDEX', 'result': {}, 'createdAt': '2026-11-05T10:00:00'},
      parentEntity: 'fields',
      parentId: 3,
    );
    final calculator = repository();
    expect((await calculator.pdf(9)).onDevice, isFalse);
    expect(laudos.backend.where('GET', '/reports/soil-calculations/9/pdf'), hasLength(1));
  });

  group('recálculo do servidor', () {
    Future<(CalculatorRepository, int)> savedAndConfirmed(Map<String, Object?> serverResult) async {
      laudos = await Laudos.open(handler: (r) => FakeReply(201, {'id': 55, 'fieldId': 3, 'method': 'LIMING_BASE_SATURATION', 'result': serverResult, 'createdAt': '2026-11-05T10:00:00'}));
      final calculator = repository();
      final saved = await calculator.save(3, CalcMethod.limingBase, _limingBody);
      return (calculator, saved.id);
    }

    test('antes de subir não há o que comparar', () async {
      laudos = await Laudos.open();
      final calculator = repository();
      final saved = await calculator.save(3, CalcMethod.limingBase, _limingBody);
      expect(await calculator.recalculation(saved.id, shownValue: '1,00', shownUnit: 't/ha de calcário'), isNull);
      expect(await calculator.isConfirmed(saved.id), isFalse);
    });

    test('valor oficial igual ao mostrado: nenhum aviso', () async {
      final (calculator, id) = await savedAndConfirmed({'dosePerHectareTons': '2.50'});
      await laudos.settle();
      expect(await calculator.isConfirmed(id), isTrue);
      expect(await calculator.recalculation(id, shownValue: '2,50', shownUnit: 't/ha de calcário'), isNull);
    });

    test('valor oficial diferente: devolve era X, ficou Y com o cálculo oficial', () async {
      final (calculator, id) = await savedAndConfirmed({'dosePerHectareTons': '3.00'});
      await laudos.settle();
      final notice = await calculator.recalculation(id, shownValue: '2,50', shownUnit: 't/ha de calcário');
      expect(notice, isNotNull);
      expect(notice!.message, 'Recalculado no servidor: era 2,50 t/ha de calcário, ficou 3,00 t/ha de calcário');
      expect(notice.official.id, 55);
    });
  });
}

SyncRequest _post() => const SyncRequest(method: 'POST', path: '/fields');
