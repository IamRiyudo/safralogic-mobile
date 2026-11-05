/// Tradução de `SaoPauloFertilization.java` (backend).
///
/// SP: Boletim 100 (IAC), 2ª ed., 1996, 19.12 (soja) e 13.7 (milho grão), por
/// faixa de produtividade e pela classe de P resina e de K (as colunas 0-6,
/// 7-15, 16-40 e > 40 mg/dm³ de P e 0-0,7, 0,8-1,5, 1,6-3,0 e > 3,0 mmolc de K
/// são as classes muito baixa a alta; alta e muito alta caem na última coluna).
/// O N do milho fica de fora: as duas cópias do Boletim que se leem divergem.
library;

import '../../core/java_decimal.dart';
import '../../enums/simple_enums.dart';
import '../../model/fertilization_models.dart';
import 'fertilization_support.dart';

const String _book = 'Boletim 100 (IAC), 2ª ed., 1996, ';
const String _soy = '${_book}19.12 Soja';
const String _corn = '${_book}13.7 Milho para grãos';

/// Soja [1,5-1,9 / 2,0-2,4 / 2,5-2,9 / 3,0-3,4 / 3,5-4,0 t/ha][coluna de P]; -1: produtividade improvável.
const List<List<int>> _soyP = [
  [50, 40, 30, 20],
  [60, 50, 40, 20],
  [80, 60, 40, 20],
  [90, 70, 50, 30],
  [-1, 80, 50, 40],
];
const List<List<int>> _soyK = [
  [60, 40, 20, 0],
  [70, 50, 30, 20],
  [70, 50, 50, 20],
  [80, 60, 50, 30],
  [80, 60, 60, 40],
];

/// Milho [2-4 / 4-6 / 6-8 / 8-10 / 10-12 t/ha][coluna]; -1: produtividade improvável com P muito baixo.
const List<List<int>> _cornP = [
  [60, 40, 30, 20],
  [80, 60, 40, 30],
  [90, 70, 50, 30],
  [-1, 90, 60, 40],
  [-1, 100, 70, 50],
];
const List<List<int>> _cornK = [
  [50, 40, 30, 0],
  [50, 50, 40, 20],
  [50, 50, 50, 30],
  [50, 50, 50, 40],
  [50, 50, 50, 50],
];

/// K em cobertura [faixa][0-0,7 / 0,8-1,5 / 1,6-3,0]; acima de 3,0 a tabela não prevê K.
const List<List<int>> _cornKTop = [
  [0, 0, 0],
  [20, 0, 0],
  [60, 20, 0],
  [90, 60, 20],
  [110, 80, 40],
];
const String _improbable =
    'É improvável obter essa produtividade com P muito baixo, qualquer que seja a dose (nota da tabela).';

class SaoPauloFertilization implements RegionalFertilization {
  const SaoPauloFertilization();

  @override
  List<NutrientDose> soybean(FertilizationContext context, List<String> assumptions) {
    final band = Doses.band(context.expectedYield, '1.5', ['1.9', '2.4', '2.9', '3.4', '4.0']);
    if (band < 0) {
      const reason = 'A tabela da soja vai de 1,5 a 4,0 t/ha de produtividade esperada.';
      return [
        NutrientDose.none(Nutrient.p2o5, 'Semeadura', reason),
        NutrientDose.none(Nutrient.k2o, 'Semeadura', reason),
      ];
    }
    return [
      NutrientDose.of(
        Nutrient.n,
        'Semeadura',
        Doses.kg(0),
        _soy,
        'Primavera-verão: a inoculação dispensa N. No outono-inverno, 50 kg/ha de N.',
      ),
      _byColumn(
        Nutrient.p2o5,
        'Semeadura',
        context.phosphorusClass,
        context.phosphorusMissing,
        _soyP[band],
        _soy,
        null,
      ),
      _byColumn(
        Nutrient.k2o,
        'Semeadura',
        context.potassiumClass,
        context.potassiumMissing,
        _soyK[band],
        _soy,
        'Acima de 50 kg/ha de K₂O, metade em cobertura, principalmente em solo arenoso.',
      ),
      NutrientDose.of(
        Nutrient.s,
        'Semeadura',
        context.expectedYield.multiply(Doses.kg(15)),
        _soy,
        '15 kg/ha de S por tonelada de produção esperada.',
      ),
    ];
  }

  @override
  List<NutrientDose> corn(FertilizationContext context, List<String> assumptions) {
    final band = Doses.band(context.expectedYield, '2', ['4', '6', '8', '10', '12']);
    if (band < 0) {
      const reason = 'A tabela do milho vai de 2 a 12 t/ha de produtividade esperada.';
      return [NutrientDose.none(Nutrient.p2o5, 'Plantio', reason), NutrientDose.none(Nutrient.k2o, 'Plantio', reason)];
    }
    final doses = <NutrientDose>[
      NutrientDose.none(
        Nutrient.n,
        'Plantio + cobertura',
        'As duas cópias do Boletim 100 que se leem divergem nas doses de N do milho; sem o impresso para conferir, a calculadora não recomenda N.',
      ),
      _byColumn(
        Nutrient.p2o5,
        'Plantio',
        context.phosphorusClass,
        context.phosphorusMissing,
        _cornP[band],
        _corn,
        null,
      ),
      _byColumn(
        Nutrient.k2o,
        'Plantio',
        context.potassiumClass,
        context.potassiumMissing,
        _cornK[band],
        _corn,
        'Doses acima de 50 kg/ha de K₂O ficam parceladas, com o resto em cobertura.',
      ),
    ];
    final potassium = context.potassiumClass;
    if (potassium == null) {
      doses.add(NutrientDose.none(Nutrient.k2o, 'Cobertura', context.potassiumMissing));
    } else if (_column(potassium) == 3) {
      doses.add(
        NutrientDose.of(
          Nutrient.k2o,
          'Cobertura',
          Doses.kg(0),
          _corn,
          'A tabela de cobertura não prevê K acima de 3,0 mmolc/dm³.',
        ),
      );
    } else {
      doses.add(
        NutrientDose.of(
          Nutrient.k2o,
          'Cobertura',
          Doses.kg(_cornKTop[band][_column(potassium)]),
          _corn,
          'Em solo argiloso, o K em cobertura pode não ser eficiente.',
        ),
      );
    }
    doses.add(
      NutrientDose.of(
        Nutrient.s,
        'Plantio',
        Doses.kg(band <= 1 ? 20 : 40),
        _corn,
        '20 kg/ha de S até 6 t/ha de grãos e 40 kg/ha acima.',
      ),
    );
    return doses;
  }

  static NutrientDose _byColumn(
    Nutrient nutrient,
    String stage,
    int? position,
    String missing,
    List<int> row,
    String source,
    String? note,
  ) {
    if (position == null) return NutrientDose.none(nutrient, stage, missing);
    final dose = row[_column(position)];
    return dose < 0
        ? NutrientDose.none(nutrient, stage, _improbable)
        : NutrientDose.of(nutrient, stage, JavaDecimal.fromInt(dose), source, note);
  }

  /// Classes 1 a 5 (muito baixa a muito alta) nas 4 colunas da tabela: alta e muito alta na última.
  static int _column(int position) => (position < 4 ? position : 4) - 1;
}
