/// Tradução de `SmpLimingCalculator.java` (backend).
///
/// Calagem pelo índice SMP, método oficial do RS e de SC. Fonte: COMISSÃO DE
/// QUÍMICA E FERTILIDADE DO SOLO - RS/SC, Manual de calagem e adubação para os
/// Estados do Rio Grande do Sul e de Santa Catarina, 11. ed., Porto Alegre:
/// SBCS - Núcleo Regional Sul, 2016: Tabela 5.2 (dose por índice SMP e pH em
/// água), Tabela 5.3 (plantio direto), item 5.2.1 (solos pouco tamponados) e
/// cap. 3 (proporção da profundidade).
library;

import '../core/java_decimal.dart';
import '../enums/agronomic_method.dart';
import '../enums/simple_enums.dart';
import '../enums/units.dart';
import '../model/agronomic_format.dart';
import '../model/agronomic_rounding.dart';
import '../model/correction_costs.dart';
import '../model/domain_requests.dart';
import '../model/inputs.dart';
import '../model/results.dart';

/// Tabela 5.2 do manual: índice SMP -> dose (t/ha, PRNT 100%) para pH 5,5 / 6,0 / 6,5.
const Map<String, List<String>> _smpTable = {
  "4.4": ["15.0", "21.0", "29.0"],
  "4.5": ["12.5", "17.3", "24.0"],
  "4.6": ["10.9", "15.1", "20.0"],
  "4.7": ["9.6", "13.3", "17.5"],
  "4.8": ["8.5", "11.9", "15.7"],
  "4.9": ["7.7", "10.7", "14.2"],
  "5.0": ["6.6", "9.9", "13.3"],
  "5.1": ["6.0", "9.1", "12.3"],
  "5.2": ["5.3", "8.3", "11.3"],
  "5.3": ["4.8", "7.5", "10.4"],
  "5.4": ["4.2", "6.8", "9.5"],
  "5.5": ["3.7", "6.1", "8.6"],
  "5.6": ["3.2", "5.4", "7.8"],
  "5.7": ["2.8", "4.8", "7.0"],
  "5.8": ["2.3", "4.2", "6.3"],
  "5.9": ["2.0", "3.7", "5.6"],
  "6.0": ["1.6", "3.2", "4.9"],
  "6.1": ["1.3", "2.7", "4.3"],
  "6.2": ["1.0", "2.2", "3.7"],
  "6.3": ["0.8", "1.8", "3.1"],
  "6.4": ["0.6", "1.4", "2.6"],
  "6.5": ["0.4", "1.1", "2.1"],
  "6.6": ["0.2", "0.8", "1.6"],
  "6.7": ["0", "0.5", "1.2"],
  "6.8": ["0", "0.3", "0.8"],
  "6.9": ["0", "0.2", "0.5"],
  "7.0": ["0", "0", "0.2"],
  "7.1": ["0", "0", "0"],
};

final JavaDecimal _smpMin = JavaDecimal.parse('4.4');
final JavaDecimal _smpMax = JavaDecimal.parse('7.1');

/// Manual 2016, p. 71: solos com baixo poder tampão, "geralmente com índice SMP
/// maior que 6,3", podem ter a dose subestimada pela tabela.
final JavaDecimal _lowBufferSmpThreshold = JavaDecimal.parse('6.3');
const String _lowBufferWarning =
    'Índice SMP acima de 6,3: se o solo for arenoso ou pobre em matéria orgânica, a '
    'tabela pode subestimar a dose. Nesses solos o manual indica calcular pela '
    'matéria orgânica e pelo Al trocável.';

/// Manual 2016, item 5.2.1 (p. 72): NC (t/ha, PRNT 100%, 0-20 cm) = a + b x MO (%)
/// + c x Al (cmolc/dm3), um trio por pH de referência.
const Map<TargetPh, List<String>> _lowBufferEquations = {
  TargetPh.ph55: ['-0.653', '0.480', '1.937'],
  TargetPh.ph60: ['-0.516', '0.805', '2.435'],
  TargetPh.ph65: ['-0.122', '1.193', '2.713'],
};
const String _lowBufferReference = 'Manual RS/SC, 2016, item 5.2.1';

/// Tabela 5.3 do manual: no plantio direto consolidado, sem restrição na camada
/// de 10-20 cm, a dose é 1/4 da indicada pelo SMP para pH 6,0, em superfície e
/// limitada a 5 t/ha (PRNT 100%).
const String _noTillWarning =
    'Profundidade menor que 20 cm: no plantio direto consolidado, sem restrição na '
    'camada de 10-20 cm, o manual RS/SC indica ¼ da dose do SMP para pH em água 6,0, '
    'aplicada em superfície e limitada a 5 t/ha (PRNT 100%), e não a proporção da '
    'profundidade (Tabela 5.3). Não aplicar quando V for 65% ou mais e a saturação '
    'por Al menor que 10%.';

final JavaDecimal _oneHundred = JavaDecimal.parse('100');
const int _factorScale = 4;
const int _tableScale = 1;
const String _tableReference = 'Tabela 5.2 (Manual RS/SC, 2016)';
const String _manualReference = 'Manual RS/SC, 2016';
const int _scale = 2;
const JavaRoundingMode _mode = AgronomicRounding.mode;

class SmpLimingCalculator {
  const SmpLimingCalculator();

  SmpLiming calculate(SmpLimingDomainRequest request) {
    final smp = request.smpIndex;
    final target = request.targetPh;
    final prnt = request.limestonePrnt;
    if (prnt.signum <= 0) {
      throw const AgroCalculationBusinessException(
        AgroCalculationErrorCode.outOfRange,
        'O PRNT do calcário deve ser maior que zero',
      );
    }
    final tabulatedDose = _tabulatedDose(smp, target);
    // A dose é tabela x 100 / PRNT em uma divisão só (NBR 5891: o empate não se desloca).
    final correctionFactor = _oneHundred.divideDecimal64(prnt);
    final doseNumerator = tabulatedDose.multiply(_oneHundred);
    final referenceDose = doseNumerator.divideDecimal64(prnt);
    final application = request.application ?? LimeApplication.standard();
    final exactDose = application.apply(doseNumerator, prnt);
    final dose = exactDose.setScale(_scale, _mode);
    final total = request.areaHectares == null ? null : dose.multiply(request.areaHectares!).setScale(_scale, _mode);
    final steps = <CalculationStep>[
      ..._steps(
        smp,
        target,
        tabulatedDose,
        prnt,
        correctionFactor,
        referenceDose,
        application,
        exactDose,
        dose,
        request.areaHectares,
      ),
    ];
    // O custo é o da dose da tabela e vem logo depois dela; a da equação segue no fim da fita.
    final priced = CorrectionCosts.lime(request.price, prnt, dose, total);
    steps.addAll(priced.steps);
    final lowBuffer = _lowBuffer(request, smp, target, prnt, correctionFactor, application, steps);
    return SmpLiming(
      smp,
      target,
      tabulatedDose,
      prnt,
      correctionFactor.setScale(_scale, _mode),
      referenceDose.setScale(_scale, _mode),
      application,
      dose,
      total,
      _lowBufferWarningFor(smp),
      _noTillWarningFor(application),
      lowBuffer,
      priced.cost,
      List.unmodifiable(steps),
      AgronomicMethod.limingSmpIndex,
    );
  }

  /// A dose pelas equações de MO e Al, só onde o manual as liga aos solos pouco
  /// tamponados (SMP acima de 6,3) e com os dois dados informados. Sai ao lado da
  /// tabela, não no lugar dela. Os passos entram no fim da fita.
  static LowBufferLiming? _lowBuffer(
    SmpLimingDomainRequest request,
    JavaDecimal smp,
    TargetPh target,
    JavaDecimal prnt,
    JavaDecimal correctionFactor,
    LimeApplication application,
    List<CalculationStep> steps,
  ) {
    final organicMatter = request.organicMatterPercent;
    final unit = request.aluminumUnit ?? CationUnit.cmolcDm3;
    final aluminum = unit.toCmolcPerDm3(request.aluminum);
    _requireNotNegative(organicMatter, 'A matéria orgânica não pode ser negativa: ');
    _requireNotNegative(aluminum, 'O Al trocável não pode ser negativo: ');
    if (smp.compareTo(_lowBufferSmpThreshold) <= 0 || organicMatter == null || aluminum == null) {
      return null;
    }
    final coefficients = _lowBufferEquations[target]!;
    final intercept = JavaDecimal.parse(coefficients[0]);
    final organicMatterCoefficient = JavaDecimal.parse(coefficients[1]);
    final aluminumCoefficient = JavaDecimal.parse(coefficients[2]);
    final exactRequirement = intercept
        .add(organicMatterCoefficient.multiply(organicMatter))
        .add(aluminumCoefficient.multiply(aluminum));
    // Calcário negativo não existe: o solo já está no pH de referência.
    final requirement = exactRequirement.max(JavaDecimal.zero);
    final doseNumerator = requirement.multiply(_oneHundred);
    final referenceDose = doseNumerator.divideDecimal64(prnt);
    final exactDose = application.apply(doseNumerator, prnt);
    final dose = exactDose.setScale(_scale, _mode);
    final total = request.areaHectares == null ? null : dose.multiply(request.areaHectares!).setScale(_scale, _mode);
    final equationSubstitution =
        '${AgronomicFormat.operand(intercept)} + ${AgronomicFormat.operand(organicMatterCoefficient)}'
        ' × ${AgronomicFormat.operand(organicMatter)} + ${AgronomicFormat.operand(aluminumCoefficient)} × ${AgronomicFormat.operand(aluminum)}'
        ' = ${exactRequirement.signum < 0 ? '${AgronomicFormat.operand(exactRequirement)} → negativo vale 0' : AgronomicFormat.rounded(exactRequirement, _scale)}';
    steps.add(
      CalculationStep(
        'NC pela MO e pelo Al, em solo pouco tamponado',
        'NC = ${AgronomicFormat.operand(intercept)} + ${AgronomicFormat.operand(organicMatterCoefficient)} × MO + '
            '${AgronomicFormat.operand(aluminumCoefficient)} × Al (pH ${target.label})',
        equationSubstitution,
        requirement.setScale(_scale, _mode),
        't/ha (PRNT 100%)',
        _lowBufferReference,
      ),
    );
    steps.add(
      CalculationStep(
        'Dose pela MO e pelo Al para o PRNT',
        'NC × f',
        '${AgronomicFormat.operand(requirement)} × ${AgronomicFormat.operand(correctionFactor)} = '
            '${AgronomicFormat.rounded(referenceDose, _scale)}',
        referenceDose.setScale(_scale, _mode),
        't/ha',
        _lowBufferReference,
      ),
    );
    steps.addAll(
      LimingSteps.adjustment(referenceDose, application, exactDose, label: 'Quantidade pela MO e pelo Al a aplicar'),
    );
    steps.addAll(LimingSteps.areaTotal(dose, request.areaHectares, label: 'Total pela MO e pelo Al'));
    return LowBufferLiming(
      organicMatter,
      aluminum,
      requirement.setScale(_scale, _mode),
      referenceDose.setScale(_scale, _mode),
      dose,
      total,
    );
  }

  static void _requireNotNegative(JavaDecimal? value, String message) {
    if (value != null && value.signum < 0) {
      throw AgroCalculationBusinessException(AgroCalculationErrorCode.negativeValue, '$message$value');
    }
  }

  /// Fita do SMP. O primeiro passo mostra a linha da Tabela 5.2 usada, inclusive
  /// os extremos (≤ 4,4 e acima de 7,1).
  static List<CalculationStep> _steps(
    JavaDecimal smp,
    TargetPh target,
    JavaDecimal tabulatedDose,
    JavaDecimal prnt,
    JavaDecimal correctionFactor,
    JavaDecimal referenceDose,
    LimeApplication application,
    JavaDecimal exactDose,
    JavaDecimal dose,
    JavaDecimal? areaHectares,
  ) {
    return [
      CalculationStep(
        'Dose da Tabela 5.2',
        'dose tabelada (índice SMP, pH em água desejado)',
        _tableSubstitution(smp, target, tabulatedDose),
        tabulatedDose,
        't/ha (PRNT 100%)',
        _tableReference,
      ),
      CalculationStep(
        'Fator do PRNT (f)',
        'f = 100 / PRNT',
        '100 / ${AgronomicFormat.operand(prnt)} = ${AgronomicFormat.operand(correctionFactor)}',
        AgronomicRounding.round(correctionFactor, _factorScale),
        null,
        _manualReference,
      ),
      CalculationStep(
        'Dose para o PRNT informado',
        'NC = dose tabelada × f',
        '${AgronomicFormat.result(tabulatedDose, _tableScale)} × ${AgronomicFormat.operand(correctionFactor)} = '
            '${AgronomicFormat.rounded(referenceDose, _scale)}',
        AgronomicRounding.round(referenceDose, _scale),
        't/ha',
        _manualReference,
      ),
      ...LimingSteps.adjustment(referenceDose, application, exactDose),
      ...LimingSteps.areaTotal(dose, areaHectares),
    ];
  }

  static String _tableSubstitution(JavaDecimal smp, TargetPh target, JavaDecimal tabulatedDose) {
    final stripped = smp.stripTrailingZeros().scale;
    final printedSmp = AgronomicFormat.result(smp, stripped > 1 ? stripped : 1);
    final row = _tableRow(smp);
    if (row == null) {
      return 'SMP $printedSmp acima da última linha (${AgronomicFormat.result(_smpMax, 1)}): sem calcário';
    }
    final rowLabel = row.compareTo(_smpMin) == 0
        ? '≤ ${AgronomicFormat.result(_smpMin, 1)}'
        : AgronomicFormat.result(row, 1);
    return 'SMP $printedSmp → linha $rowLabel; pH em água ${target.label} → '
        '${AgronomicFormat.result(tabulatedDose, _tableScale)}';
  }

  static String? _noTillWarningFor(LimeApplication application) =>
      application.shallowerThanReference ? _noTillWarning : null;

  static String? _lowBufferWarningFor(JavaDecimal smp) =>
      smp.compareTo(_lowBufferSmpThreshold) > 0 ? _lowBufferWarning : null;

  /// Linha da Tabela 5.2 para o índice: a décima mais próxima (NBR 5891). A
  /// primeira linha é "≤ 4,4"; acima da última (7,1, já zero) a linha é nula.
  static JavaDecimal? _tableRow(JavaDecimal smp) {
    if (smp.compareTo(_smpMax) > 0) return null;
    return smp.max(_smpMin).setScale(1, _mode);
  }

  static JavaDecimal _tabulatedDose(JavaDecimal smp, TargetPh target) {
    final tableRow = _tableRow(smp);
    if (tableRow == null) return JavaDecimal.zero;
    final row = _smpTable[tableRow.toPlainString()];
    if (row == null) {
      throw AgroCalculationBusinessException(AgroCalculationErrorCode.outOfRange, 'Índice SMP fora da tabela: $smp');
    }
    return JavaDecimal.parse(row[target.column]);
  }
}
