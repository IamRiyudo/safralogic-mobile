import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/calculator_inputs.dart';
import 'package:safralogic_mobile/features/calculator/calculator_method.dart';

// Os casos são os de `entradas.test.ts` do safralogic-frontend
// (src/features/talhoes/calculadora/instrumento/entradas.test.ts); os valores
// esperados são os mesmos que o web monta para o backend.

Map<String, String> _lab() => {
      ...initialValues(area: 12.5),
      'calcium': '2,5',
      'magnesium': '1,2',
      'potassium': '0,30',
      'potentialAcidity': '6,0',
    };

const _sample = {
  'calcium': 2.5,
  'magnesium': 1.2,
  'potassium': 0.3,
  'sodium': null,
  'aluminum': null,
  'potentialAcidity': 6.0,
  'unit': 'CMOLC_DM3',
};

void main() {
  group('initialValues', () {
    test('preenche a área com vírgula e a aplicação de referência', () {
      final v = initialValues(area: 12.5);
      expect(v['areaHectares'], '12,5');
      expect(v['incorporationDepthCm'], '20');
      expect(v['coveredSurfacePercent'], '100');
    });

    test('não inventa PRNT, V2, teores, SMP nem argila', () {
      final v = initialValues();
      for (final k in ['areaHectares', 'limestonePrnt', 'targetBaseSaturation', 'calcium', 'smpIndex', 'clayContent']) {
        expect(v[k], '', reason: k);
      }
    });

    test('o manual do gesso abre no da região; sem região, a CT 32', () {
      expect(initialValues(gypsumMethodOfRegion: 'GYPSUM_BOLETIM_100')['gypsumMethod'], 'GYPSUM_BOLETIM_100');
      expect(initialValues()['gypsumMethod'], 'GYPSUM_CLAY_CONTENT');
      expect(initialValues()['gypsumCrop'], '');
    });

    test('a cultura do talhão preenche pH, V2, ciclo e a linha do Quadro 8.1', () {
      final v = initialValues(
        crop: const CropSuggestion(
          targetPh: 'PH_6_0',
          targetBaseSaturation: 60,
          limingCrop: 'soja',
          maxAluminumSaturation: 15,
          requiredCalciumMagnesium: 2.4,
          cropCycleType: 'ANNUAL',
        ),
      );
      expect(v['targetPh'], 'PH_6_0');
      expect(v['targetBaseSaturation'], '60');
      expect(v['requiredCalciumMagnesium'], '2,4');
      expect(v['cropCycleType'], 'ANNUAL');
      expect(v['limingCrop'], 'soja');
    });
  });

  group('amostra (índices e balanço)', () {
    test('sem teores, lista o que falta e não monta entrada', () {
      final a = assemble(CalcMethod.indices, initialValues());
      expect(a.body, isNull);
      expect(a.pending, ['calcium', 'magnesium', 'potassium', 'potentialAcidity']);
      expect(a.errors, isEmpty);
    });

    test('lê a vírgula do laudo e manda os números ao backend', () {
      expect(assemble(CalcMethod.indices, _lab()).body, _sample);
      expect(assemble(CalcMethod.balance, _lab()).body, _sample);
    });

    test('alumínio em branco vai como null, não como zero', () {
      expect(assemble(CalcMethod.indices, {..._lab(), 'aluminum': ''}).body!['aluminum'], isNull);
      expect(assemble(CalcMethod.indices, {..._lab(), 'aluminum': '0'}).body!['aluminum'], 0);
    });

    test('número mal digitado vira erro no campo e bloqueia o cálculo', () {
      final a = assemble(CalcMethod.indices, {..._lab(), 'calcium': '2,5,1'});
      expect(a.body, isNull);
      expect(a.errors['calcium'], 'Use só números, com vírgula nos decimais');
    });

    test('teor negativo usa a mensagem da validação', () {
      final a = assemble(CalcMethod.indices, {..._lab(), 'potassium': '-0,1'});
      expect(a.body, isNull);
      expect(a.errors['potassium'], 'O potássio não pode ser negativo');
    });

    test('aceita ponto como separador decimal, mas não os dois juntos', () {
      expect(assemble(CalcMethod.indices, {..._lab(), 'calcium': '2.5'}).body!['calcium'], 2.5);
      expect(assemble(CalcMethod.indices, {..._lab(), 'calcium': '1.200,5'}).errors, contains('calcium'));
    });
  });

  group('calagem por saturação por bases', () {
    Map<String, String> calc() => {..._lab(), 'targetBaseSaturation': '60', 'limestonePrnt': '85'};

    test('PRNT em branco é pendência: nunca há PRNT padrão', () {
      final a = assemble(CalcMethod.limingBase, {...calc(), 'limestonePrnt': ''}, uf: 'GO');
      expect(a.body, isNull);
      expect(a.pending, ['limestonePrnt']);
    });

    test('leva o preço e o frete quando informados; sem preço, sem objeto', () {
      expect(
        assemble(CalcMethod.limingBase, {...calc(), 'limestonePrice': '180', 'limestoneFreight': '20'}, uf: 'GO')
            .body!['price'],
        {'pricePerTon': 180.0, 'freightPerTon': 20.0},
      );
      expect(assemble(CalcMethod.limingBase, calc(), uf: 'GO').body!.containsKey('price'), isFalse);
    });

    test('frete sem preço é erro no preço', () {
      final a = assemble(CalcMethod.limingBase, {...calc(), 'limestoneFreight': '20'}, uf: 'GO');
      expect(a.body, isNull);
      expect(a.errors['limestonePrice'], 'Informe o preço junto com o frete');
    });

    test('PRNT zero e PRNT acima de 200 são erros com a mensagem do backend', () {
      expect(assemble(CalcMethod.limingBase, {...calc(), 'limestonePrnt': '0'}, uf: 'GO').errors['limestonePrnt'],
          'O PRNT deve ser maior que zero');
      expect(assemble(CalcMethod.limingBase, {...calc(), 'limestonePrnt': '201'}, uf: 'GO').errors['limestonePrnt'],
          'O PRNT deve ser no máximo 200');
    });

    test('profundidade fora de 5 a 40 cm é erro; apagada é pendência', () {
      expect(assemble(CalcMethod.limingBase, {...calc(), 'incorporationDepthCm': '45'}, uf: 'GO').errors['incorporationDepthCm'],
          'A profundidade de incorporação deve estar entre 5 e 40 cm');
      expect(assemble(CalcMethod.limingBase, {...calc(), 'incorporationDepthCm': ''}, uf: 'GO').pending,
          ['incorporationDepthCm']);
    });

    test('monta a entrada com a aplicação, a área do talhão e a UF', () {
      expect(assemble(CalcMethod.limingBase, {...calc(), 'incorporationDepthCm': '30'}, uf: 'GO').body, {
        'sample': _sample,
        'targetBaseSaturation': 60.0,
        'limestonePrnt': 85.0,
        'areaHectares': 12.5,
        'application': {'incorporationDepthCm': 30.0, 'coveredSurfacePercent': 100.0},
        'stateUf': 'GO',
      });
    });

    test('área em branco vai como null e não bloqueia; sem UF não há stateUf', () {
      final body = assemble(CalcMethod.limingBase, {...calc(), 'areaHectares': ''}).body!;
      expect(body['areaHectares'], isNull);
      expect(body.containsKey('stateUf'), isFalse);
    });
  });

  group('calagem pelo índice SMP', () {
    Map<String, String> smp() => {
          ...initialValues(area: 10),
          'smpIndex': '5,7',
          'limestonePrnt': '80',
          'targetPh': 'PH_6_0',
        };

    test('índice SMP fora da faixa possível é erro', () {
      expect(assemble(CalcMethod.limingSmp, {...smp(), 'smpIndex': '2,5'}, uf: 'RS').errors['smpIndex'],
          'Índice SMP fora da faixa possível (3,0 a 8,0)');
    });

    test('só pede SMP, PRNT e o pH; não os teores', () {
      final a = assemble(CalcMethod.limingSmp, {...smp(), 'smpIndex': '', 'limestonePrnt': '', 'targetPh': ''}, uf: 'RS');
      expect(a.pending, ['smpIndex', 'targetPh', 'limestonePrnt']);
    });

    test('monta o pedido com o pH desejado e a aplicação', () {
      expect(assemble(CalcMethod.limingSmp, {...smp(), 'targetPh': 'PH_6_5'}, uf: 'RS').body, {
        'smpIndex': 5.7,
        'targetPh': 'PH_6_5',
        'limestonePrnt': 80.0,
        'areaHectares': 10.0,
        'application': {'incorporationDepthCm': 20.0, 'coveredSurfacePercent': 100.0},
        'stateUf': 'RS',
        'organicMatterPercent': null,
        'aluminum': null,
        'aluminumUnit': 'CMOLC_DM3',
      });
    });

    test('leva a MO e o Al na unidade dos teores; MO acima de 100% é erro', () {
      final body = assemble(CalcMethod.limingSmp,
              {...smp(), 'organicMatter': '1,5', 'aluminum': '4', 'unit': 'MMOLC_DM3'}, uf: 'RS')
          .body!;
      expect(body['organicMatterPercent'], 1.5);
      expect(body['aluminum'], 4.0);
      expect(body['aluminumUnit'], 'MMOLC_DM3');
      expect(assemble(CalcMethod.limingSmp, {...smp(), 'organicMatter': '120'}, uf: 'RS').errors['organicMatter'],
          'A matéria orgânica vai de 0 a 100%');
    });
  });

  group('calagem pelo Al e Ca+Mg (5ª Aproximação)', () {
    Map<String, String> mg() => {
          ..._lab(),
          'aluminum': '0,8',
          'remainingPhosphorus': '9,4',
          'maxAluminumSaturation': '15',
          'requiredCalciumMagnesium': '2,4',
          'limestonePrnt': '85',
          'limingCrop': 'soja',
        };

    test('monta o pedido com o Y pelo P-rem e a cultura', () {
      final body = assemble(CalcMethod.limingMg, mg(), uf: 'MG').body!;
      expect(body['remainingPhosphorus'], 9.4);
      expect(body['clayContent'], isNull);
      expect(body['clayUnit'], 'PERCENT');
      expect(body['maxAluminumSaturation'], 15.0);
      expect(body['requiredCalciumMagnesium'], 2.4);
      expect(body['crop'], 'soja');
      expect(body['stateUf'], 'MG');
    });

    test('exige o Al e o Y: sem P-rem nem argila, o P-rem fica pendente', () {
      final a = assemble(CalcMethod.limingMg, {...mg(), 'aluminum': '', 'remainingPhosphorus': ''});
      expect(a.pending, containsAll(['aluminum', 'remainingPhosphorus']));
      expect(assemble(CalcMethod.limingMg, {...mg(), 'remainingPhosphorus': '', 'limingClayContent': '35'}).ready, isTrue);
    });

    test('X acima de 5 e P-rem acima de 60 são erros', () {
      expect(assemble(CalcMethod.limingMg, {...mg(), 'requiredCalciumMagnesium': '6'}).errors['requiredCalciumMagnesium'],
          'O X vai até 5 cmolc/dm³');
      expect(assemble(CalcMethod.limingMg, {...mg(), 'remainingPhosphorus': '61'}).errors['remainingPhosphorus'],
          'O P-remanescente vai de 0 a 60 mg/L');
    });
  });

  group('gesso', () {
    test('CT 32: argila em branco é pendência', () {
      expect(assemble(CalcMethod.gypsum, {...initialValues(), 'cropCycleType': 'ANNUAL'}, uf: 'GO').pending,
          ['clayContent']);
    });

    test('CT 32: subsuperfície em branco vai como null (indicação indefinida)', () {
      expect(
        assemble(CalcMethod.gypsum, {...initialValues(area: 8), 'clayContent': '35', 'cropCycleType': 'ANNUAL'}, uf: 'GO')
            .body,
        {
          'clayContent': 35.0,
          'clayUnit': 'PERCENT',
          'cropCycleType': 'ANNUAL',
          'subsurfaceAluminumSaturation': null,
          'subsurfaceCalcium': null,
          'calciumUnit': 'CMOLC_DM3',
          'areaHectares': 8.0,
          'stateUf': 'GO',
        },
      );
    });

    test('CT 32 sem o ciclo escolhido pede o ciclo', () {
      expect(assemble(CalcMethod.gypsum, {...initialValues(), 'clayContent': '35'}).pending, ['cropCycleType']);
    });

    test('Boletim 100: sem ciclo, com a cultura (em branco segue null)', () {
      expect(
        assemble(CalcMethod.gypsum,
                {...initialValues(area: 8), 'gypsumMethod': 'GYPSUM_BOLETIM_100', 'clayContent': '600', 'clayUnit': 'G_KG'},
                uf: 'SP')
            .body,
        {
          'clayContent': 600.0,
          'clayUnit': 'G_KG',
          'crop': null,
          'subsurfaceAluminumSaturation': null,
          'subsurfaceCalcium': null,
          'calciumUnit': 'CMOLC_DM3',
          'areaHectares': 8.0,
          'stateUf': 'SP',
        },
      );
    });

    test('o preço vai nos dois manuais; preço zero é erro', () {
      final v = {..._labGypsum(), 'gypsumPrice': '150'};
      expect(assemble(CalcMethod.gypsum, v, uf: 'GO').body!['price'], {'pricePerTon': 150.0, 'freightPerTon': null});
      expect(assemble(CalcMethod.gypsum, {...v, 'gypsumMethod': 'GYPSUM_BOLETIM_100'}, uf: 'SP').body!['price'],
          {'pricePerTon': 150.0, 'freightPerTon': null});
      expect(assemble(CalcMethod.gypsum, {...v, 'gypsumPrice': '0'}).errors['gypsumPrice'],
          'O preço deve ser maior que zero');
    });
  });

  test('CalcMethod aponta os endpoints do backend', () {
    expect(CalcMethod.limingMg.calculatePath(), '/agro-calculations/liming-aluminum-calcium-magnesium');
    expect(CalcMethod.gypsum.calculatePath(boletim100: true), '/agro-calculations/gypsum-boletim-100');
    expect(CalcMethod.limingSmp.savePath(7), '/fields/7/agro-calculations/liming-smp');
    expect(CalcMethod.gypsum.savePath(7, boletim100: true), '/fields/7/agro-calculations/gypsum-boletim-100');
  });
}

Map<String, String> _labGypsum() => {...initialValues(area: 8), 'clayContent': '35', 'cropCycleType': 'ANNUAL'};
