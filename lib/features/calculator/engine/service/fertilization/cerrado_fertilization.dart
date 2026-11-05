/// Tradução de `CerradoFertilization.java` (backend).
///
/// Cerrado: Sousa & Lobato (eds.), Cerrado: correção do solo e adubação, 2ª ed.
/// (Embrapa, 2004). P: corretiva total pela Tabela 8 (sequeiro) nas classes muito
/// baixa a média, e manutenção proporcional ao exemplo do livro (60 kg de P₂O₅
/// para 3 t de soja; 90 kg para 9 t de milho, p. 160); Tabela 11 no teor alto.
/// K: corretiva total pela Tabela 5 e manutenção pelos exemplos da p. 181 (60 kg
/// de K₂O para 3 t de soja; 48 kg para 8 t de milho); 50 % da manutenção no teor
/// alto. N do milho: Dose = (RNC − SNS) × 1,33 (p. 142).
library;

import '../../core/java_decimal.dart';
import '../../enums/simple_enums.dart';
import '../../model/fertilization_models.dart';
import 'fertilization_support.dart';

const String _book = 'Sousa & Lobato (2004), Cerrado: correção do solo e adubação, ';
const String _phosphorusSource = '${_book}cap. Adubação com fósforo';
const String _potassiumSource = '${_book}cap. Adubação potássica, Tabela 5';
const String _nitrogenSource = '${_book}cap. Adubação com nitrogênio';
const String _rainfed =
    'Considera sistema de sequeiro: a Tabela 8 tem outra coluna para o '
    'irrigado, e o talhão não diz se é irrigado.';

/// Tabela 8, sequeiro [argila até 15, 16-35, 36-60, acima de 60 %][muito baixa, baixa, média].
const List<List<int>> _correctivePhosphorus = [
  [60, 30, 15],
  [100, 50, 25],
  [200, 100, 50],
  [280, 140, 70],
];
const int _pHigh = 5;

/// Tabela 5, corretiva total [CTC menor que 4, CTC igual ou maior que 4][baixo, médio].
const List<List<int>> _correctivePotassium = [
  [50, 25],
  [100, 50],
];
const int _kAdequate = 3;
const int _kHigh = 4;
final JavaDecimal _nitrogenEfficiency = JavaDecimal.parse('1.33');

class CerradoFertilization implements RegionalFertilization {
  const CerradoFertilization();

  @override
  List<NutrientDose> soybean(FertilizationContext context, List<String> assumptions) => [
    NutrientDose.of(
      Nutrient.n,
      'Semeadura',
      Doses.kg(0),
      _nitrogenSource,
      'Soja: N pela inoculação (fixação biológica), sem adubo nitrogenado.',
    ),
    ..._phosphorus(context, assumptions, Doses.kg(20), '60 kg de P₂O₅ para 3 t/ha de soja'),
    ..._potassium(context, Doses.kg(20), '60 kg de K₂O para 3 t/ha de soja'),
  ];

  @override
  List<NutrientDose> corn(FertilizationContext context, List<String> assumptions) => [
    _nitrogen(context, assumptions),
    ..._phosphorus(context, assumptions, Doses.kg(10), '90 kg de P₂O₅ para 9 t/ha de milho'),
    ..._potassium(context, Doses.kg(6), '48 kg de K₂O para 8 t/ha de milho'),
  ];

  static List<NutrientDose> _phosphorus(
    FertilizationContext context,
    List<String> assumptions,
    JavaDecimal perTon,
    String example,
  ) {
    final position = context.phosphorusClass;
    if (position == null) {
      return [NutrientDose.none(Nutrient.p2o5, 'Manutenção (sulco)', context.phosphorusMissing)];
    }
    if (position == _pHigh) {
      return [
        NutrientDose.range(
          Nutrient.p2o5,
          'Manutenção (sulco)',
          Doses.kg(30),
          Doses.kg(50),
          '$_phosphorusSource, Tabela 11',
          'Teor alto: 30 a 50 kg/ha no sequeiro; com limitação financeira, pode-se deixar de adubar por um tempo.',
        ),
      ];
    }
    final doses = <NutrientDose>[];
    if (position <= 3) {
      assumptions.add(_rainfed);
      final clay = context.clayPercent;
      doses.add(
        clay == null
            ? NutrientDose.none(
                Nutrient.p2o5,
                'Corretiva (a lanço, incorporada)',
                'A corretiva da Tabela 8 depende da argila, e o laudo não a traz.',
              )
            : NutrientDose.of(
                Nutrient.p2o5,
                'Corretiva (a lanço, incorporada)',
                Doses.kg(_correctivePhosphorus[_clayRow(clay)][position - 1]),
                '$_phosphorusSource, Tabela 8',
                'Correção total; a Tabela 10 dá a opção gradual em 5 anos.',
              ),
      );
    }
    doses.add(
      NutrientDose.of(
        Nutrient.p2o5,
        'Manutenção (sulco)',
        context.expectedYield.multiply(perTon),
        '$_phosphorusSource, Tabela 11',
        'Proporcional ao exemplo do livro ($example, p. 160).',
      ),
    );
    return doses;
  }

  static List<NutrientDose> _potassium(FertilizationContext context, JavaDecimal perTon, String example) {
    final position = context.potassiumClass;
    if (position == null) {
      return [NutrientDose.none(Nutrient.k2o, 'Manutenção', context.potassiumMissing)];
    }
    final maintenance = context.expectedYield.multiply(perTon);
    final note =
        'Proporcional ao exemplo do livro ($example, p. 181); acima de 100 kg/ha, parcelar '
        'ou aplicar a lanço.';
    if (position == _kHigh) {
      return [
        NutrientDose.of(
          Nutrient.k2o,
          'Manutenção',
          maintenance.divide(JavaDecimal.two),
          _potassiumSource,
          'Teor alto: 50 % da manutenção (nota 2 da Tabela 5). $note',
        ),
      ];
    }
    final doses = <NutrientDose>[];
    if (position < _kAdequate) {
      doses.add(
        context.totalCec == null
            ? NutrientDose.none(
                Nutrient.k2o,
                'Corretiva (a lanço)',
                'A corretiva da Tabela 5 depende da CTC a pH 7, e falta teor para calculá-la.',
              )
            : NutrientDose.of(
                Nutrient.k2o,
                'Corretiva (a lanço)',
                Doses.kg(
                  _correctivePotassium[context.totalCec!.compareTo(JavaDecimal.parse('4')) < 0 ? 0 : 1][position - 1],
                ),
                _potassiumSource,
                'Correção total; a Tabela 5 dá a opção gradual.',
              ),
      );
    }
    doses.add(NutrientDose.of(Nutrient.k2o, 'Manutenção', maintenance, _potassiumSource, note));
    return doses;
  }

  /// Dose = (RNC − SNS) × 1,33: RNC = 20 kg de N por tonelada de milho; SNS = 30 kg por 1 % de
  /// MO mais o histórico (sacos × 0,45, 0,22 ou 0,11 para leguminosa há 1, 2 ou 3 anos; × 0,1
  /// para gramínea). Arredondada como o exemplo do livro (79,8 → 80).
  static NutrientDose _nitrogen(FertilizationContext context, List<String> assumptions) {
    const stage = '1/5 a 1/3 no plantio, o resto em cobertura';
    if (context.organicMatterPercent == null) {
      return NutrientDose.none(Nutrient.n, stage, 'O N do milho sai da MO do solo, e o laudo não a traz.');
    }
    final required = context.expectedYield.multiply(Doses.kg(20));
    var supplied = context.organicMatterPercent!.multiply(Doses.kg(30));
    if (context.cropHistory.isEmpty) {
      assumptions.add(
        'Sem o histórico dos 3 últimos cultivos, o N suprido pelo solo sai só da MO; o livro soma '
        'a contribuição das culturas anteriores.',
      );
    }
    for (final entry in context.cropHistory) {
      if (entry.type == PreviousCrop.mixedOrFallow) {
        assumptions.add(
          'Consorciação ou pousio no histórico não soma N: o livro só dá coeficiente para '
          'leguminosa e gramínea.',
        );
        continue;
      }
      supplied = supplied.add(entry.sacksPerHectare.multiply(_historyFactor(entry)));
    }
    final dose = required
        .subtract(supplied)
        .multiply(_nitrogenEfficiency)
        .max(JavaDecimal.zero)
        .setScale(0, JavaRoundingMode.halfUp);
    return NutrientDose.of(
      Nutrient.n,
      stage,
      dose,
      '$_nitrogenSource, p. 142-143',
      'RNC ${Doses.decimal(required)} − SNS ${Doses.decimal(supplied)}, × 1,33 (eficiência de 75 %).',
    );
  }

  static JavaDecimal _historyFactor(CropHistoryEntry entry) {
    if (entry.type == PreviousCrop.legume) {
      return switch (entry.yearsAgo) {
        1 => JavaDecimal.parse('0.45'),
        2 => JavaDecimal.parse('0.22'),
        _ => JavaDecimal.parse('0.11'),
      };
    }
    // Gramínea: 0,1 em qualquer dos 3 anos.
    return JavaDecimal.parse('0.1');
  }

  static int _clayRow(JavaDecimal clay) {
    if (clay.compareTo(JavaDecimal.parse('15')) <= 0) return 0;
    if (clay.compareTo(JavaDecimal.parse('35')) <= 0) return 1;
    return clay.compareTo(JavaDecimal.parse('60')) <= 0 ? 2 : 3;
  }
}
