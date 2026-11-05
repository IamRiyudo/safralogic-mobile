/// Tradução de `Boletim100GypsumCalculator.java` (backend).
///
/// Gesso agrícola pelo Boletim 100: RAIJ, B. van; CANTARELLA, H.; QUAGGIO, J. A.;
/// FURLANI, A. M. C. (Ed.). Recomendações de adubação e calagem para o Estado de
/// São Paulo. 2. ed. rev. atual. Campinas: Instituto Agronômico/Fundação IAC,
/// 1996 (Boletim Técnico, 100), item 6.4: "NG = 6 x argila; onde, NG é a
/// necessidade de gesso em kg/ha, e o teor de argila é dado em g/kg", indicada
/// com Ca2+ abaixo de 4 mmolc/dm3 e/ou saturação de alumínio acima de 40% na
/// camada de 20-40 cm (50% para café e alfafa). A dose sai mesmo sem indicação.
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

final JavaDecimal _clayFactor = JavaDecimal.parse('6');
final JavaDecimal _minCalciumMmolc = JavaDecimal.parse('4');
const int _doseScale = 0;
const String _source = 'Boletim 100 (IAC, 1996), item 6.4';
const String _undeterminedReason =
    'Sem dados da camada subsuperficial. Amostre 20-40 cm e informe saturação por alumínio ou cálcio.';

class Boletim100GypsumCalculator {
  const Boletim100GypsumCalculator();

  GypsumRequirement calculate(Boletim100GypsumDomainRequest request) {
    final clayGramsPerKg = _clayGramsPerKilogram(request);
    final crop = request.crop ?? Boletim100GypsumCrop.general;
    final criterion = SubsoilGypsumCriterion(
      crop.maxAluminumSaturation,
      _minCalciumMmolc,
      CationUnit.mmolcDm3,
      _undeterminedReason,
    );
    final exactDose = _clayFactor.multiply(clayGramsPerKg);
    final dosePerHectare = AgronomicRounding.roundNonNull(exactDose, _doseScale);
    final totalKg = request.areaHectares == null
        ? null
        : AgronomicRounding.roundNonNull(dosePerHectare.multiply(request.areaHectares!), _doseScale);
    final indication = criterion.evaluate(
      request.subsurfaceAluminumSaturation,
      request.subsurfaceCalcium,
      request.calciumUnit,
    );
    final priced = CorrectionCosts.gypsum(request.price, dosePerHectare, totalKg);
    final steps = <CalculationStep>[
      ..._steps(request, clayGramsPerKg, criterion, indication, exactDose, dosePerHectare),
      ...priced.steps,
    ];
    return GypsumRequirement(
      dosePerHectare,
      totalKg,
      indication.recommendation,
      indication.reason,
      priced.cost,
      List.unmodifiable(steps),
      AgronomicMethod.gypsumBoletim100,
    );
  }

  /// Fita na ordem do Boletim 100: argila em g/kg (se veio em %), indicação, NG e total.
  static List<CalculationStep> _steps(
    Boletim100GypsumDomainRequest request,
    JavaDecimal clayGramsPerKg,
    SubsoilGypsumCriterion criterion,
    Indication indication,
    JavaDecimal exactDose,
    JavaDecimal dosePerHectare,
  ) {
    final steps = <CalculationStep>[];
    if (request.clayUnit != ClayUnit.gKg) {
      steps.add(
        CalculationStep(
          'Argila em g/kg',
          'argila (g/kg) = argila (%) × 10',
          '${AgronomicFormat.operand(request.clayContent)} × 10 = ${AgronomicFormat.operand(clayGramsPerKg)}',
          clayGramsPerKg,
          'g/kg',
          null,
        ),
      );
    }
    steps.add(CalculationStep('Indicação do gesso', criterion.formula, indication.stepText, null, null, _source));
    steps.add(
      CalculationStep(
        'Necessidade de gesso (NG)',
        'NG = 6 × argila (g/kg)',
        '6 × ${AgronomicFormat.operand(clayGramsPerKg)} = ${AgronomicFormat.rounded(exactDose, _doseScale)}',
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
          'Total = NG × área',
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

  static JavaDecimal _clayGramsPerKilogram(Boletim100GypsumDomainRequest request) {
    if (request.clayContent.signum < 0) {
      throw AgroCalculationBusinessException(
        AgroCalculationErrorCode.negativeValue,
        'Teor de argila negativo não é válido: ${request.clayContent}',
      );
    }
    return request.clayUnit.toGramsPerKilogram(request.clayContent)!;
  }
}
