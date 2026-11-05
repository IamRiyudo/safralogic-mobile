/// Tradução de `LimingRequirementCalculator.java` (backend).
///
/// Necessidade de calagem pelo método da saturação por bases:
/// NC (t/ha) = T x (V2 - V1) / 100 x f, com f = 100 / PRNT.
/// Fonte: SOUSA & LOBATO, Correção do solo e adubação da cultura da soja
/// (Circular Técnica 33, EMBRAPA-CPAC, 1996). A NC vale para 0-20 cm em área
/// total; a quantidade a aplicar se ajusta pela profundidade e pela superfície
/// (`LimeApplication`, 5ª Aproximação, CFSEMG, 1999).
///
/// O fator de correção entra na conta em precisão plena e só é arredondado para
/// exibição.
library;

import '../core/java_decimal.dart';
import '../enums/agronomic_method.dart';
import '../enums/simple_enums.dart';
import '../model/agronomic_format.dart';
import '../model/agronomic_rounding.dart';
import '../model/correction_costs.dart';
import '../model/domain_requests.dart';
import '../model/inputs.dart';
import '../model/results.dart';
import '../model/soil_sample.dart';

final JavaDecimal _oneHundred = JavaDecimal.parse('100');
const int _doseScale = 2;
const int _percentageScale = 1;
const int _factorScale = 4;
const String _methodReference = 'Circular Técnica 33 (Embrapa Cerrados)';

class LimingRequirementCalculator {
  const LimingRequirementCalculator();

  LimingRequirement calculate(LimingRequirementDomainRequest request) {
    final sample = request.sample;
    final target = _requireTargetBaseSaturation(request.targetBaseSaturation);
    final correctionFactor = _oneHundred.divideDecimal64(_requirePrnt(request.limestonePrnt));
    final currentBaseSaturation = sample.baseSaturation();
    final totalCec = sample.totalCec();
    final application = request.application ?? LimeApplication.standard();
    final prnt = request.limestonePrnt;
    final doseNumerator = _doseNumerator(totalCec, sample.sumOfBases(), target);
    final referenceDose = doseNumerator.divideDecimal64(prnt);
    // Uma divisão só até a dose: sem dízima no meio, o empate exato fica exato.
    final exactDose = application.apply(doseNumerator, prnt);
    final dosePerHectare = exactDose.setScale(_doseScale, AgronomicRounding.mode);
    final totalTons = _total(dosePerHectare, request.areaHectares);
    final priced = CorrectionCosts.lime(request.price, prnt, dosePerHectare, totalTons);
    final steps = <CalculationStep>[
      ..._steps(
        sample,
        target,
        prnt,
        correctionFactor,
        referenceDose,
        application,
        exactDose,
        dosePerHectare,
        request.areaHectares,
      ),
      ...priced.steps,
    ];
    return LimingRequirement(
      currentBaseSaturation.setScale(_percentageScale, AgronomicRounding.mode),
      target.setScale(_percentageScale, AgronomicRounding.mode),
      totalCec.setScale(_doseScale, AgronomicRounding.mode),
      correctionFactor.setScale(_doseScale, AgronomicRounding.mode),
      referenceDose.setScale(_doseScale, AgronomicRounding.mode),
      application,
      dosePerHectare,
      totalTons,
      priced.cost,
      List.unmodifiable(steps),
      AgronomicMethod.limingBaseSaturation,
    );
  }

  /// Fita de cálculo, na ordem da conta. O passo do ajuste só aparece quando a
  /// aplicação não é a de referência.
  static List<CalculationStep> _steps(
    SoilSample sample,
    JavaDecimal target,
    JavaDecimal prnt,
    JavaDecimal correctionFactor,
    JavaDecimal referenceDose,
    LimeApplication application,
    JavaDecimal exactDose,
    JavaDecimal dosePerHectare,
    JavaDecimal? areaHectares,
  ) {
    final totalCec = sample.totalCec();
    final current = sample.baseSaturation();
    return List.unmodifiable([
      ...SoilSampleSteps.conversion(sample),
      SoilSampleSteps.totalCec(sample),
      SoilSampleSteps.baseSaturation(sample, 'Saturação por bases atual (V1)', 'V1'),
      CalculationStep(
        'Fator do PRNT (f)',
        'f = 100 / PRNT',
        '100 / ${AgronomicFormat.operand(prnt)} = ${AgronomicFormat.operand(correctionFactor)}',
        AgronomicRounding.round(correctionFactor, _factorScale),
        null,
        _methodReference,
      ),
      CalculationStep(
        'Necessidade de calagem (NC)',
        'NC = T × (V2 − V1) / 100 × f',
        referenceDose.signum == 0
            ? 'V1 (${AgronomicFormat.operand(current)}) já alcança V2 (${AgronomicFormat.operand(target)}): sem calagem'
            : '${AgronomicFormat.operand(totalCec)} × (${AgronomicFormat.operand(target)} − '
                  '${AgronomicFormat.operand(current)}) / 100 × ${AgronomicFormat.operand(correctionFactor)} = '
                  '${AgronomicFormat.rounded(referenceDose, _doseScale)}',
        AgronomicRounding.round(referenceDose, _doseScale),
        't/ha',
        _methodReference,
      ),
      ...LimingSteps.adjustment(referenceDose, application, exactDose),
      ...LimingSteps.areaTotal(dosePerHectare, areaHectares),
    ]);
  }

  /// Numerador exato da NC: T x (V2 − V1)/100 x 100/PRNT é (T x V2 − 100 x SB)/PRNT.
  /// Saturação atual já no alvo não vira dose negativa.
  static JavaDecimal _doseNumerator(JavaDecimal totalCec, JavaDecimal sumOfBases, JavaDecimal target) {
    final numerator = totalCec.multiply(target).subtract(_oneHundred.multiply(sumOfBases));
    return numerator.signum <= 0 ? JavaDecimal.zero : numerator;
  }

  /// O total parte da dose já arredondada, que é a que vai ser comprada e aplicada.
  static JavaDecimal? _total(JavaDecimal dosePerHectare, JavaDecimal? areaHectares) =>
      areaHectares == null ? null : dosePerHectare.multiply(areaHectares).setScale(_doseScale, AgronomicRounding.mode);

  static JavaDecimal _requireTargetBaseSaturation(JavaDecimal target) {
    if (target.signum < 0 || target.compareTo(_oneHundred) > 0) {
      throw AgroCalculationBusinessException(
        AgroCalculationErrorCode.negativeValue,
        'Saturação por bases desejada fora da faixa de 0 a 100: $target',
      );
    }
    return target;
  }

  static JavaDecimal _requirePrnt(JavaDecimal prnt) {
    if (prnt.signum <= 0) {
      throw AgroCalculationBusinessException(
        AgroCalculationErrorCode.negativeValue,
        'PRNT do calcário deve ser maior que zero: $prnt',
      );
    }
    return prnt;
  }
}
