/// Tradução de `SouthFertilization.java` (backend).
///
/// RS e SC: Manual de Calagem e Adubação RS/SC (CQFS-RS/SC, 2016), 6.1.18
/// (soja) e 6.1.14 (milho). P e K por classe (muito baixo a muito alto) e por
/// cultivo depois da análise (a correção gradual da Tabela 6.1.4 já está dentro
/// das tabelas), mais o acréscimo por tonelada acima do rendimento de
/// referência. N do milho pela MO e pela cultura antecedente.
library;

import '../../core/java_decimal.dart';
import '../../enums/simple_enums.dart';
import '../../model/fertilization_models.dart';
import 'fertilization_support.dart';

const String _book = 'Manual de Calagem e Adubação RS/SC (CQFS-RS/SC, 2016), ';
const String _soy = '${_book}6.1.18 Soja';
const String _corn = '${_book}6.1.14 Milho';
const String _sowing = 'Semeadura';

/// [classe 1 a 5][1º, 2º cultivo], kg/ha; na classe muito alto, 2º cultivo é "até".
const List<List<int>> _soyP = [
  [155, 95],
  [95, 75],
  [85, 45],
  [45, 45],
  [0, 45],
];
const List<List<int>> _soyK = [
  [155, 115],
  [115, 95],
  [105, 75],
  [75, 75],
  [0, 75],
];
const List<List<int>> _cornP = [
  [200, 140],
  [140, 120],
  [130, 90],
  [90, 90],
  [0, 90],
];
const List<List<int>> _cornK = [
  [140, 100],
  [100, 80],
  [90, 60],
  [60, 60],
  [0, 60],
];

/// N do milho [MO até 2,5 / 2,6 a 5,0 / acima de 5,0 %][leguminosa, consorciação ou pousio, gramínea].
const List<List<int>> _cornN = [
  [70, 80, 90],
  [50, 60, 70],
  [40, 40, 50],
];
const int _veryHigh = 5;

class SouthFertilization implements RegionalFertilization {
  const SouthFertilization();

  @override
  List<NutrientDose> soybean(FertilizationContext context, List<String> assumptions) {
    final order = _order(context, assumptions);
    return [
      NutrientDose.of(
        Nutrient.n,
        _sowing,
        Doses.kg(0),
        _soy,
        'Não se recomenda N: a inoculação supre pela fixação biológica.',
      ),
      _byClass(
        Nutrient.p2o5,
        context.phosphorusClass,
        context.phosphorusMissing,
        _soyP,
        order,
        Doses.tonsAbove(context.expectedYield, '3').multiply(Doses.kg(15)),
        _soy,
      ),
      _byClass(
        Nutrient.k2o,
        context.potassiumClass,
        context.potassiumMissing,
        _soyK,
        order,
        Doses.tonsAbove(context.expectedYield, '3').multiply(Doses.kg(25)),
        _soy,
      ),
    ];
  }

  @override
  List<NutrientDose> corn(FertilizationContext context, List<String> assumptions) {
    final order = _order(context, assumptions);
    final tonsAbove = Doses.tonsAbove(context.expectedYield, '6');
    return [
      _cornNitrogen(context, tonsAbove),
      _byClass(
        Nutrient.p2o5,
        context.phosphorusClass,
        context.phosphorusMissing,
        _cornP,
        order,
        tonsAbove.multiply(Doses.kg(15)),
        _corn,
      ),
      _byClass(
        Nutrient.k2o,
        context.potassiumClass,
        context.potassiumMissing,
        _cornK,
        order,
        tonsAbove.multiply(Doses.kg(10)),
        _corn,
      ),
    ];
  }

  static NutrientDose _cornNitrogen(FertilizationContext context, JavaDecimal tonsAbove) {
    const stage = 'Semeadura + cobertura';
    if (context.organicMatterPercent == null) {
      return NutrientDose.none(Nutrient.n, stage, 'O N do milho depende da MO do solo, e o laudo não a traz.');
    }
    if (context.previousCrop == null) {
      return NutrientDose.none(
        Nutrient.n,
        stage,
        'O N do milho depende da cultura antecedente: informe se foi leguminosa, consorciação ou pousio, '
        'ou gramínea.',
      );
    }
    final organicMatter = context.organicMatterPercent!;
    final row = organicMatter.compareTo(JavaDecimal.parse('2.5')) <= 0
        ? 0
        : organicMatter.compareTo(JavaDecimal.parse('5.0')) <= 0
        ? 1
        : 2;
    final column = switch (context.previousCrop!) {
      PreviousCrop.legume => 0,
      PreviousCrop.mixedOrFallow => 1,
      PreviousCrop.grass => 2,
    };
    final base = Doses.kg(_cornN[row][column]);
    final extra = tonsAbove.multiply(Doses.kg(15));
    final note =
        'Tabela do N pela MO (${Doses.decimal(organicMatter)} %) e pela cultura antecedente; '
        'acima de 6 t/ha, +15 kg de N por tonelada. No plantio direto, 20 a 40 kg na semeadura '
        'sobre gramínea e 10 a 20 sobre leguminosa; o resto em cobertura (V4 a V6).';
    return row == 2
        ? NutrientDose.range(
            Nutrient.n,
            stage,
            Doses.kg(0),
            base.add(extra),
            _corn,
            'Até o valor: MO acima de 5 %. $note',
          )
        : NutrientDose.of(Nutrient.n, stage, base.add(extra), _corn, note);
  }

  /// Muito alto: 0 no 1º cultivo e "até a manutenção" no 2º; nas demais, a tabela mais o acréscimo.
  static NutrientDose _byClass(
    Nutrient nutrient,
    int? position,
    String missing,
    List<List<int>> table,
    int order,
    JavaDecimal extra,
    String source,
  ) {
    if (position == null) return NutrientDose.none(nutrient, _sowing, missing);
    final base = Doses.kg(table[position - 1][order]);
    if (position == _veryHigh) {
      return order == 0
          ? NutrientDose.of(nutrient, _sowing, Doses.kg(0), source, 'Teor muito alto: não aplicar no 1º cultivo.')
          : NutrientDose.range(
              nutrient,
              _sowing,
              Doses.kg(0),
              base,
              source,
              'Teor muito alto: de nada até a manutenção, a critério do técnico (Tabela 6.1.4).',
            );
    }
    final note = extra.signum > 0
        ? 'Inclui o acréscimo por tonelada acima do rendimento de referência (+${Doses.decimal(extra)} kg/ha).'
        : null;
    return NutrientDose.of(nutrient, _sowing, base.add(extra), source, note);
  }

  static int _order(FertilizationContext context, List<String> assumptions) {
    if (context.croppingOrder == null) {
      assumptions.add(
        'Considera o 1º cultivo depois da análise de solo; no 2º as doses de P e K mudam '
        '(Tabela 6.1.4).',
      );
      return 0;
    }
    return context.croppingOrder == CroppingOrder.first ? 0 : 1;
  }
}
