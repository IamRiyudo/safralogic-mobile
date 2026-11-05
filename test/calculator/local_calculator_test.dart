import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/calculator_method.dart';
import 'package:safralogic_mobile/features/calculator/engine/api/wire.dart';
import 'package:safralogic_mobile/features/calculator/engine/rules_version.dart';
import 'package:safralogic_mobile/features/calculator/local_calculator.dart';

import 'support/fixtures.dart';
import 'support/raw_json.dart';

/// A fachada com a mesma entrada e saída do `CalculatorRepository`: o `body` é
/// o que o app monta (números `double`, como o `CalculatorInputs` entrega) e a
/// saída é o que o `jsonDecode` do app leria da resposta do servidor.
void main() {
  const calculator = LocalCalculator();
  final cases = (decodeKeepingNumbers(readFixture('liming.json')) as Map)['cases'] as List;

  /// Converte os números-texto do vetor em `num` quando o `toString` do Dart
  /// devolve o mesmo texto (o que o Jackson leria do `double` que o app manda).
  Object? asApp(Object? node) {
    if (node is String) {
      final number = num.tryParse(node);
      if (number != null && number.toString() == node) return number;
      return node;
    }
    if (node is RawNumber) return numberFromJsonText(node.value.toString());
    if (node is Map) return {for (final e in node.entries) e.key: asApp(e.value)};
    if (node is List) return [for (final i in node) asApp(i)];
    return node;
  }

  Object? wire(Object? node) {
    if (node is RawNumber) return numberFromJsonText(node.value.toString());
    if (node is Map) return {for (final e in node.entries) e.key: wire(e.value)};
    if (node is List) return [for (final i in node) wire(i)];
    return node;
  }

  CalcMethod? methodOf(String endpoint) => switch (endpoint) {
    'liming' => CalcMethod.limingBase,
    'liming-smp' => CalcMethod.limingSmp,
    'liming-aluminum-calcium-magnesium' => CalcMethod.limingMg,
    _ => null,
  };

  test('calculate com o corpo do app (números double) devolve o JSON do servidor', () async {
    var checked = 0;
    final failures = <String>[];
    for (final c in cases.cast<Map<String, Object?>>()) {
      final method = methodOf(c['endpoint'] as String);
      final expected = c['expected'] as Map<String, Object?>;
      if (method == null || expected['status'] != 'ok') continue;
      final request = (asApp(c['request']) as Map).cast<String, dynamic>();
      // Só os pedidos em que o double do app reproduz o texto do vetor (escala igual).
      final sameText = _allNumbersRoundTrip(c['request']);
      if (!sameText) continue;
      final actual = await calculator.calculate(method, request);
      final difference = firstDifference(actual, wire(expected['body']));
      if (difference != null) failures.add('${c['name']}: $difference');
      checked++;
    }
    expect(failures, isEmpty, reason: failures.take(5).join('\n'));
    expect(checked, greaterThan(200));
  });

  test('gesso pelo Boletim 100 usa o caminho próprio, como o repositório', () async {
    final result = await calculator.calculate(CalcMethod.gypsum, {
      'clayContent': 600,
      'clayUnit': 'G_KG',
      'crop': 'COFFEE',
      'subsurfaceAluminumSaturation': 45.0,
    }, boletim100: true);
    expect(result['dosePerHectareKg'], '3600');
    expect(result['recommendation'], 'NOT_RECOMMENDED');
    expect((result['method'] as Map)['code'], 'GYPSUM_BOLETIM_100');
  });

  test('erro de regra e de validação viram DioException 400 com a mensagem, como o servidor', () async {
    await expectLater(
      calculator.calculate(CalcMethod.limingBase, {
        'sample': {'calcium': 0, 'magnesium': 0, 'potassium': 0, 'potentialAcidity': 0, 'unit': 'CMOLC_DM3'},
        'targetBaseSaturation': 70,
        'limestonePrnt': 100,
      }),
      throwsA(
        isA<DioException>()
            .having((e) => e.response?.statusCode, 'status', 400)
            .having(
              (e) => (e.response?.data as Map)['message'],
              'message',
              'CTC total igual a zero: saturação por bases indefinida',
            ),
      ),
    );
    await expectLater(
      calculator.calculate(CalcMethod.limingBase, {'targetBaseSaturation': 70}),
      throwsA(
        isA<DioException>().having(
          (e) => (e.response?.data as Map)['messages'],
          'messages',
          contains('Os dados da análise de solo são obrigatórios'),
        ),
      ),
    );
  });

  test('região, cultura do talhão e listas de culturas voltam nos tipos do repositório', () async {
    final region = await calculator.region('MG');
    expect(region.limingMethods, ['LIMING_BASE_SATURATION', 'LIMING_ALUMINUM_CALCIUM_MAGNESIUM']);
    expect(region.gypsumMethod, 'GYPSUM_CLAY_CONTENT');
    final suggestion = await calculator.cropDefaults('GO', 'Soja');
    expect(suggestion.targetBaseSaturation, 50);
    expect(suggestion.cropLabel, 'Soja');
    final crops = await calculator.limingCrops();
    expect(crops, hasLength(greaterThan(60)));
    expect(crops.first.code, 'UPLAND_RICE');
    final gypsum = await calculator.gypsumCrops();
    expect(gypsum.first.code, 'GENERAL');
    expect(gypsum.first.maxAluminumSaturation, '40');
  });

  test('interpretação e adubação de uma camada pela fachada', () async {
    final layer = {
      'uf': 'GO',
      'depthFromCm': 0,
      'crop': 'Soja',
      'calcium': '1.95',
      'magnesium': '0.74',
      'potassium': '0.2404',
      'potentialAcidity': '5.8',
      'aluminum': '0.31',
      'extended': {
        'clayPercent': '42',
        'phosphorus': '9.5',
        'phosphorusMethod': 'MEHLICH_1',
        'potassiumMethod': 'MEHLICH_1',
      },
    };
    final interpretation = await calculator.interpret(layer);
    expect(interpretation['region'], 'CERRADO');
    expect((interpretation['attributes'] as List).first['attribute'], 'CALCIUM');
    final fertilization = await calculator.fertilization({
      ...layer,
      'fertilization': {'expectedYield': '3'},
    });
    expect(fertilization['crop'], 'SOYBEAN');
    expect((fertilization['doses'] as List), isNotEmpty);
  });

  test('diagnóstico do laudo e CSV pela fachada', () async {
    final plan = await calculator.diagnose({
      'report': {'fieldId': 1},
      'layers': [
        {
          'id': 11,
          'rowIndex': 0,
          'depthFromCm': 0,
          'depthToCm': 20,
          'calcium': '1.95',
          'magnesium': '0.74',
          'potassium': '0.2404',
          'aluminum': '0.31',
          'potentialAcidity': '5.8',
          'clayPercent': '42',
          'consistencyStatus': 'OK',
        },
      ],
      'fields': {
        '1': {'area': '120.5', 'crop': 'Soja', 'uf': 'GO'},
      },
    });
    final methods = (plan['calculations'] as List).map((c) => (c as Map)['method']).toList();
    expect(methods, ['SOIL_FERTILITY_INDICES', 'CATION_BALANCE', 'LIMING_BASE_SATURATION']);
    expect(plan['pending'], isEmpty);
    expect(calculator.csv(const []).length, greaterThan(3));
  });

  test('a versão das regras vem do motor', () {
    expect(calculator.version, rulesVersion);
  });
}

bool _allNumbersRoundTrip(Object? node) {
  if (node is String) {
    final number = num.tryParse(node);
    return number == null || number.toString() == node;
  }
  if (node is Map) return node.values.every(_allNumbersRoundTrip);
  if (node is List) return node.every(_allNumbersRoundTrip);
  return true;
}
