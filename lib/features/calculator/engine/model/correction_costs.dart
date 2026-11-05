/// Tradução de `CorrectionCosts.java`, `LimingSteps.java` e
/// `SubsoilGypsumCriterion.java` (backend).
///
/// - `CorrectionCosts`: custo da correção (R$/ha e R$ total) a partir do preço
///   do corretivo informado; o preço nunca tem valor padrão. Calcário: custo da
///   tonelada efetiva = preço posto x 100 / PRNT. Gesso: dose (kg/ha) / 1.000 x
///   preço posto.
/// - `LimingSteps`: passos de ajuste da dose por profundidade/superfície
///   (QC = NC x SC/100 x PF/20; Embrapa, 2021, cap. 9, p. 170; 5ª Aproximação,
///   CFSEMG, 1999, cap. 8) e do total para a área.
/// - `SubsoilGypsumCriterion`: critério de indicação do gesso na camada de
///   20-40 cm (Circular Técnica 32, Embrapa Cerrados, 2005; Boletim 100, IAC,
///   2. ed., 1996, item 6.4).
library;

import '../core/java_decimal.dart';
import '../enums/simple_enums.dart';
import '../enums/units.dart';
import 'agronomic_format.dart';
import 'agronomic_rounding.dart';
import 'inputs.dart';
import 'results.dart';

const int _moneyScale = 2;
const int _limeScale = 2;
final JavaDecimal _oneHundred = JavaDecimal.parse('100');
final JavaDecimal _kgPerTon = JavaDecimal.parse('1000');

/// `CorrectionCosts.Priced`.
class Priced {
  const Priced(this.cost, this.steps);

  final CorrectionCost? cost;
  final List<CalculationStep> steps;
}

abstract final class CorrectionCosts {
  static const Priced _none = Priced(null, []);

  static Priced lime(ProductPrice? price, JavaDecimal prnt, JavaDecimal dosePerHectareTons, JavaDecimal? totalTons) {
    if (price == null) return _none;
    final delivered = price.deliveredPerTon;
    final steps = <CalculationStep>[..._deliveredStep(price)];
    final exactEffective = delivered.multiply(_oneHundred).divideDecimal64(prnt);
    steps.add(
      CalculationStep(
        'Custo da tonelada efetiva',
        'preço posto × 100 / PRNT',
        '${AgronomicFormat.operand(delivered)} × 100 / ${AgronomicFormat.operand(prnt)} = '
            '${AgronomicFormat.rounded(exactEffective, _moneyScale)}',
        _money(exactEffective),
        'R\$/t',
        null,
      ),
    );
    final exactPerHectare = dosePerHectareTons.multiply(delivered);
    steps.add(
      CalculationStep(
        'Custo por hectare',
        'dose aplicada × preço posto',
        '${AgronomicFormat.result(dosePerHectareTons, _limeScale)} × ${AgronomicFormat.operand(delivered)} = '
            '${AgronomicFormat.rounded(exactPerHectare, _moneyScale)}',
        _money(exactPerHectare),
        'R\$/ha',
        null,
      ),
    );
    JavaDecimal? totalCost;
    if (totalTons != null) {
      final exactTotal = totalTons.multiply(delivered);
      totalCost = _money(exactTotal);
      steps.add(
        CalculationStep(
          'Custo do talhão',
          'total × preço posto',
          '${AgronomicFormat.result(totalTons, _limeScale)} × ${AgronomicFormat.operand(delivered)} = '
              '${AgronomicFormat.rounded(exactTotal, _moneyScale)}',
          totalCost,
          'R\$',
          null,
        ),
      );
    }
    return Priced(
      CorrectionCost(
        price.pricePerTon,
        price.freightPerTon,
        _money(delivered),
        _money(exactEffective),
        _money(exactPerHectare),
        totalCost,
      ),
      List.unmodifiable(steps),
    );
  }

  static Priced gypsum(ProductPrice? price, JavaDecimal dosePerHectareKg, JavaDecimal? totalKg) {
    if (price == null) return _none;
    final delivered = price.deliveredPerTon;
    final steps = <CalculationStep>[..._deliveredStep(price)];
    final exactPerHectare = dosePerHectareKg.multiply(delivered).divide(_kgPerTon);
    steps.add(
      CalculationStep(
        'Custo por hectare',
        'dose aplicada (kg/ha) ÷ 1.000 × preço posto',
        '${AgronomicFormat.operand(dosePerHectareKg)} ÷ 1.000 × ${AgronomicFormat.operand(delivered)} = '
            '${AgronomicFormat.rounded(exactPerHectare, _moneyScale)}',
        _money(exactPerHectare),
        'R\$/ha',
        null,
      ),
    );
    JavaDecimal? totalCost;
    if (totalKg != null) {
      final exactTotal = totalKg.multiply(delivered).divide(_kgPerTon);
      totalCost = _money(exactTotal);
      steps.add(
        CalculationStep(
          'Custo do talhão',
          'total (kg) ÷ 1.000 × preço posto',
          '${AgronomicFormat.operand(totalKg)} ÷ 1.000 × ${AgronomicFormat.operand(delivered)} = '
              '${AgronomicFormat.rounded(exactTotal, _moneyScale)}',
          totalCost,
          'R\$',
          null,
        ),
      );
    }
    return Priced(
      CorrectionCost(
        price.pricePerTon,
        price.freightPerTon,
        _money(delivered),
        null,
        _money(exactPerHectare),
        totalCost,
      ),
      List.unmodifiable(steps),
    );
  }

  static List<CalculationStep> _deliveredStep(ProductPrice price) {
    if (price.freightPerTon == null) return const [];
    final delivered = price.deliveredPerTon;
    return [
      CalculationStep(
        'Preço posto na propriedade',
        'preço + frete',
        '${AgronomicFormat.operand(price.pricePerTon)} + ${AgronomicFormat.operand(price.freightPerTon!)} = '
            '${AgronomicFormat.rounded(delivered, _moneyScale)}',
        _money(delivered),
        'R\$/t',
        null,
      ),
    ];
  }

  static JavaDecimal _money(JavaDecimal value) => AgronomicRounding.roundNonNull(value, _moneyScale);
}

const int _doseScale = 2;

abstract final class LimingSteps {
  static List<CalculationStep> adjustment(
    JavaDecimal referenceDose,
    LimeApplication application,
    JavaDecimal exactDose, {
    String label = 'Quantidade a aplicar (QC)',
  }) {
    if (application.matchesReference) return const [];
    return [
      CalculationStep(
        label,
        'QC = NC × SC/100 × PF/20',
        '${AgronomicFormat.operand(referenceDose)} × ${AgronomicFormat.operand(application.coveredSurfacePercent)}/100 × '
            '${AgronomicFormat.operand(application.incorporationDepthCm)}/20 = '
            '${AgronomicFormat.rounded(exactDose, _doseScale)}',
        AgronomicRounding.round(exactDose, _doseScale),
        't/ha',
        LimeApplication.sourceReference,
      ),
    ];
  }

  static List<CalculationStep> areaTotal(
    JavaDecimal dosePerHectare,
    JavaDecimal? areaHectares, {
    String label = 'Total para a área',
  }) {
    if (areaHectares == null) return const [];
    final exactTotal = dosePerHectare.multiply(areaHectares);
    return [
      CalculationStep(
        label,
        'Total = dose aplicada × área',
        '${AgronomicFormat.result(dosePerHectare, _doseScale)} × ${AgronomicFormat.operand(areaHectares)} = '
            '${AgronomicFormat.rounded(exactTotal, _doseScale)}',
        AgronomicRounding.round(exactTotal, _doseScale),
        't',
        null,
      ),
    ];
  }
}

/// `SubsoilGypsumCriterion.Indication`.
class Indication {
  const Indication(this.recommendation, this.reason, this.stepText);

  final GypsumRecommendation recommendation;
  final String reason;
  final String stepText;
}

/// `SubsoilGypsumCriterion`.
class SubsoilGypsumCriterion {
  const SubsoilGypsumCriterion(this.maxAluminumSaturation, this.minCalcium, this.calciumUnit, this.undeterminedReason);

  final JavaDecimal maxAluminumSaturation;
  final JavaDecimal minCalcium;
  final CationUnit calciumUnit;
  final String undeterminedReason;

  String get formula =>
      'm% > ${AgronomicFormat.operand(maxAluminumSaturation)} ou Ca < $_calciumLimit na camada de 20-40 cm';

  Indication evaluate(JavaDecimal? aluminumSaturation, JavaDecimal? calcium, CationUnit? informedUnit) {
    final unit = informedUnit ?? CationUnit.cmolcDm3;
    final calciumInManualUnit = calciumUnit.fromCmolcPerDm3(unit.toCmolcPerDm3(calcium));
    if (aluminumSaturation == null && calciumInManualUnit == null) {
      return Indication(
        GypsumRecommendation.undetermined,
        undeterminedReason,
        'sem m% nem Ca da camada de 20-40 cm: indicação indeterminada',
      );
    }
    if (aluminumSaturation != null && aluminumSaturation.compareTo(maxAluminumSaturation) > 0) {
      return Indication(
        GypsumRecommendation.recommended,
        'Saturação por alumínio de ${AgronomicFormat.operand(aluminumSaturation)}'
            '% na subsuperfície, acima do limite de ${AgronomicFormat.operand(maxAluminumSaturation)}%.',
        'm% ${AgronomicFormat.operand(aluminumSaturation)} > ${AgronomicFormat.operand(maxAluminumSaturation)}: indicado',
      );
    }
    if (calciumInManualUnit != null && calciumInManualUnit.compareTo(minCalcium) < 0) {
      return Indication(
        GypsumRecommendation.recommended,
        'Cálcio de ${AgronomicFormat.operand(calciumInManualUnit)} ${calciumUnit.symbol}'
            ' na subsuperfície, abaixo do limite de $_calciumLimit.',
        'Ca ${AgronomicFormat.operand(calciumInManualUnit)} < $_calciumLimit: indicado',
      );
    }
    final healthy = <String>[
      if (aluminumSaturation != null)
        'm% ${AgronomicFormat.operand(aluminumSaturation)} ≤ ${AgronomicFormat.operand(maxAluminumSaturation)}',
      if (calciumInManualUnit != null) 'Ca ${AgronomicFormat.operand(calciumInManualUnit)} ≥ $_calciumLimit',
    ];
    return Indication(
      GypsumRecommendation.notRecommended,
      'Subsuperfície sem impedimento químico: alumínio até ${AgronomicFormat.operand(maxAluminumSaturation)}'
          '% e cálcio a partir de $_calciumLimit.',
      '${healthy.join(' e ')}: não indicado',
    );
  }

  String get _calciumLimit => '${AgronomicFormat.operand(minCalcium)} ${calciumUnit.symbol}';
}
