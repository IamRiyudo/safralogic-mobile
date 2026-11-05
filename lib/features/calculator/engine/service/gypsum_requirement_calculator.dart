/// Tradução de `GypsumRequirementCalculator.java` (backend).
///
/// Dose de gesso agrícola em função do teor de argila e critério de indicação
/// pela camada subsuperficial. Fonte: SOUSA, D. M. G. de; LOBATO, E.; REIN, T. A.
/// Uso de gesso agrícola nos solos do Cerrado. Planaltina: Embrapa Cerrados,
/// 2005 (Circular Técnica, 32): "se a saturação de alumínio for maior que 20% ou
/// o teor de cálcio for menor que 0,5 cmolc/dm³" e "D.G. (kg/ha) = 50 x Argila
/// (%)" (anuais) ou 75 (perenes).
///
/// A dose é sempre devolvida, mesmo sem indicação.
library;

import '../core/java_decimal.dart';
import '../enums/agronomic_method.dart';
import '../enums/simple_enums.dart';
import '../enums/units.dart';
import '../model/agronomic_format.dart';
import '../model/agronomic_rounding.dart';
import '../model/correction_costs.dart';
import '../model/domain_requests.dart';
import '../model/results.dart';

/// "se a saturação de alumínio for maior que 20% ou o teor de cálcio for menor que 0,5 cmolc/dm³".
final SubsoilGypsumCriterion _criterion = SubsoilGypsumCriterion(
  JavaDecimal.parse('20'),
  JavaDecimal.parse('0.5'),
  CationUnit.cmolcDm3,
  'Sem dados da camada subsuperficial. Amostre 20-40 cm e 40-60 cm (mais 60-80 cm em '
  'culturas perenes) e informe saturação por alumínio ou cálcio.',
);

const int _doseScale = 0;
const int _clayScale = 1;
const String _source = 'Circular Técnica 32 (Embrapa Cerrados)';

class GypsumRequirementCalculator {
  const GypsumRequirementCalculator();

  GypsumRequirement calculate(GypsumRequirementDomainRequest request) {
    final clayPercent = _clayPercent(request);
    final cropCycleType = request.cropCycleType;
    final exactDose = cropCycleType.gypsumClayFactor.multiply(clayPercent);
    final dosePerHectare = exactDose.setScale(_doseScale, AgronomicRounding.mode);
    final totalKg = _total(dosePerHectare, request.areaHectares);
    final indication = _criterion.evaluate(
      request.subsurfaceAluminumSaturation,
      request.subsurfaceCalcium,
      request.calciumUnit,
    );
    final priced = CorrectionCosts.gypsum(request.price, dosePerHectare, totalKg);
    final steps = <CalculationStep>[
      ..._steps(request, clayPercent, cropCycleType, indication, exactDose, dosePerHectare),
      ...priced.steps,
    ];
    return GypsumRequirement(
      dosePerHectare,
      totalKg,
      indication.recommendation,
      indication.reason,
      priced.cost,
      List.unmodifiable(steps),
      AgronomicMethod.gypsumClayContent,
    );
  }

  /// Fita na ordem da CT 32: argila em % (se veio em g/kg), indicação, dose e total.
  static List<CalculationStep> _steps(
    GypsumRequirementDomainRequest request,
    JavaDecimal clayPercent,
    CropCycleType cropCycleType,
    Indication indication,
    JavaDecimal exactDose,
    JavaDecimal dosePerHectare,
  ) {
    final steps = <CalculationStep>[];
    if (request.clayUnit == ClayUnit.gKg) {
      steps.add(
        CalculationStep(
          'Argila em %',
          'argila (%) = argila (g/kg) ÷ 10',
          '${AgronomicFormat.operand(request.clayContent)} ÷ 10 = ${AgronomicFormat.result(clayPercent, _clayScale)}',
          AgronomicRounding.round(clayPercent, _clayScale),
          '%',
          null,
        ),
      );
    }
    steps.add(CalculationStep('Indicação do gesso', _criterion.formula, indication.stepText, null, null, _source));
    final factor = cropCycleType.gypsumClayFactor;
    steps.add(
      CalculationStep(
        'Dose de gesso (DG)',
        'DG = ${AgronomicFormat.operand(factor)} × argila (%)',
        '${AgronomicFormat.operand(factor)} × ${AgronomicFormat.operand(clayPercent)} = '
            '${AgronomicFormat.rounded(exactDose, _doseScale)}',
        dosePerHectare,
        'kg/ha',
        _source,
      ),
    );
    if (request.areaHectares != null) {
      final exactTotal = dosePerHectare.multiply(request.areaHectares!);
      steps.add(
        CalculationStep(
          'Total para a área',
          'Total = DG × área',
          '${AgronomicFormat.result(dosePerHectare, _doseScale)} × ${AgronomicFormat.operand(request.areaHectares!)} = '
              '${AgronomicFormat.rounded(exactTotal, _doseScale)}',
          AgronomicRounding.round(exactTotal, _doseScale),
          'kg',
          null,
        ),
      );
    }
    return List.unmodifiable(steps);
  }

  static JavaDecimal _clayPercent(GypsumRequirementDomainRequest request) {
    if (request.clayContent.signum < 0) {
      throw AgroCalculationBusinessException(
        AgroCalculationErrorCode.negativeValue,
        'Teor de argila negativo não é válido: ${request.clayContent}',
      );
    }
    return request.clayUnit.toPercent(request.clayContent)!;
  }

  static JavaDecimal? _total(JavaDecimal dosePerHectare, JavaDecimal? areaHectares) =>
      areaHectares == null ? null : dosePerHectare.multiply(areaHectares).setScale(_doseScale, AgronomicRounding.mode);
}
