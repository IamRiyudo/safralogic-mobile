/// Tradução de `MinasGeraisFertilization.java` (backend).
///
/// MG: Recomendações para o uso de corretivos e fertilizantes em Minas Gerais,
/// 5ª Aproximação (CFSEMG, 1999), 18.4.15 (soja, Novais) e 18.4.13.1 (milho
/// grão, Alves et al.). As tabelas dão dose para as classes baixa, média e boa;
/// na muito baixa vale o princípio do cap. 5 (1,25 vez a dose da baixa); na
/// muito boa o manual manda só reposição.
library;

import '../../core/java_decimal.dart';
import '../../enums/simple_enums.dart';
import '../../model/fertilization_models.dart';
import 'fertilization_support.dart';

const String _book = '5ª Aproximação (CFSEMG, 1999), ';
const String _soy = '${_book}18.4.15 Soja';
const String _corn = '${_book}18.4.13.1 Milho grão';
const String _veryLow =
    'Classe muito baixa: 1,25 vez a dose da baixa, pelo princípio geral do '
    'cap. 5 (a tabela da cultura vai de baixa a boa).';
const String _veryGood =
    'Classe muito boa: a tabela da cultura não traz dose; o cap. 5 manda só '
    'reposição, a critério do técnico.';

/// [baixa, média, boa], kg/ha.
const List<int> _soyP = [120, 80, 40];
const List<int> _soyK = [120, 80, 40];

/// [produtividade 4-6, 6-8, acima de 8 t/ha][baixa, média, boa].
const List<List<int>> _cornP = [
  [80, 60, 30],
  [100, 80, 50],
  [120, 100, 70],
];
const List<List<int>> _cornK = [
  [50, 40, 20],
  [70, 60, 40],
  [90, 80, 60],
];
const List<int> _cornNTop = [60, 100, 140];

class MinasGeraisFertilization implements RegionalFertilization {
  const MinasGeraisFertilization();

  @override
  List<NutrientDose> soybean(FertilizationContext context, List<String> assumptions) {
    assumptions.add('A tabela da soja é para 2,5 a 3,0 t/ha de produtividade esperada.');
    return [
      NutrientDose.of(
        Nutrient.n,
        'Plantio',
        Doses.kg(0),
        _soy,
        'A adubação nitrogenada deve ser eliminada, desde que se faça uma inoculação adequada.',
      ),
      _byClass(Nutrient.p2o5, context.phosphorusClass, context.phosphorusMissing, _soyP, _soy),
      _byClass(Nutrient.k2o, context.potassiumClass, context.potassiumMissing, _soyK, _soy),
    ];
  }

  @override
  List<NutrientDose> corn(FertilizationContext context, List<String> assumptions) {
    final band = _cornBand(context.expectedYield);
    if (band < 0) {
      const reason = 'A tabela do milho grão começa em 4 t/ha de produtividade esperada.';
      return [
        NutrientDose.none(Nutrient.n, 'Plantio + cobertura', reason),
        NutrientDose.none(Nutrient.p2o5, 'Plantio', reason),
        NutrientDose.none(Nutrient.k2o, 'Plantio', reason),
      ];
    }
    final doses = <NutrientDose>[
      NutrientDose.range(
        Nutrient.n,
        'Plantio',
        Doses.kg(10),
        Doses.kg(20),
        _corn,
        'No plantio direto, aumentar o N de plantio para 30 kg/ha.',
      ),
    ];
    var topDressing = Doses.kg(_cornNTop[band]);
    var note = 'Com 6 a 8 folhas bem desenvolvidas.';
    if (context.previousCrop == PreviousCrop.legume) {
      topDressing = topDressing.subtract(Doses.kg(20));
      note =
          'Descontados 20 kg/ha: leguminosa antecedente (o manual cita milho em sucessão ou rotação com '
          'soja). $note';
    }
    doses.add(NutrientDose.of(Nutrient.n, 'Cobertura', topDressing, _corn, note));
    doses.add(_byClass(Nutrient.p2o5, context.phosphorusClass, context.phosphorusMissing, _cornP[band], _corn));
    doses.add(_byClass(Nutrient.k2o, context.potassiumClass, context.potassiumMissing, _cornK[band], _corn));
    return doses;
  }

  /// Classes 1 a 5 do cap. 5: muito baixa, baixa, média, boa, muito boa.
  static NutrientDose _byClass(
    Nutrient nutrient,
    int? position,
    String missing,
    List<int> lowMediumGood,
    String source,
  ) {
    if (position == null) return NutrientDose.none(nutrient, 'Plantio', missing);
    return switch (position) {
      1 => NutrientDose.of(
        nutrient,
        'Plantio',
        Doses.kg(lowMediumGood[0]).multiply(JavaDecimal.parse('1.25')),
        source,
        _veryLow,
      ),
      5 => NutrientDose.none(nutrient, 'Plantio', _veryGood),
      _ => NutrientDose.of(nutrient, 'Plantio', Doses.kg(lowMediumGood[position - 2]), source, null),
    };
  }

  /// 4-6, 6-8 e acima de 8 t/ha.
  static int _cornBand(JavaDecimal expectedYield) {
    if (expectedYield.compareTo(Doses.kg(4)) < 0) return -1;
    if (expectedYield.compareTo(Doses.kg(6)) <= 0) return 0;
    return expectedYield.compareTo(Doses.kg(8)) <= 0 ? 1 : 2;
  }
}
