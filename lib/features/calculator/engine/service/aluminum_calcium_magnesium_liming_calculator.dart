/// Tradução de `AluminumCalciumMagnesiumLimingCalculator.java` (backend).
///
/// Necessidade de calagem pela neutralização do Al3+ e elevação de Ca2+ + Mg2+,
/// método de Minas Gerais: ALVAREZ V., V. H.; RIBEIRO, A. C. Calagem. In:
/// RIBEIRO, A. C.; GUIMARÃES, P. T. G.; ALVAREZ V., V. H. (Ed.). Recomendações
/// para o uso de corretivos e fertilizantes em Minas Gerais: 5ª Aproximação.
/// Viçosa, MG: CFSEMG, 1999. Cap. 8, item 8.2.1, Quadro 8.1 (mt e X por
/// cultura) e quadros de Y (p. 47):
///
/// NC = Y x [Al - (mt x t / 100)] + [X - (Ca + Mg)], cada parcela no mínimo zero.
///
/// A conta roda em precisão plena (DECIMAL64): a interpolação do Y e o PRNT são
/// as únicas divisões; só o resultado é arredondado (NBR 5891).
library;

import '../core/java_decimal.dart';
import '../enums/agronomic_method.dart';
import '../enums/liming_crop.dart';
import '../enums/simple_enums.dart';
import '../model/agronomic_format.dart';
import '../model/agronomic_rounding.dart';
import '../model/correction_costs.dart';
import '../model/domain_requests.dart';
import '../model/inputs.dart';
import '../model/results.dart';
import '../model/soil_sample.dart';

final JavaDecimal _oneHundred = JavaDecimal.parse('100');
final JavaDecimal _maxRemainingPhosphorus = JavaDecimal.parse('60');
final JavaDecimal _maxRequiredCalciumMagnesium = JavaDecimal.parse('5');
const int _doseScale = 2;
const int _factorScale = 4;
const String _reference = '5ª Aproximação (CFSEMG, 1999), cap. 8';
const String _tons = 't/ha';

/// Quadros de Y do manual (cap. 8, p. 47), como pares (limite, Y) das faixas.
/// Dentro da faixa, interpolação linear: é o que o exemplo resolvido do manual
/// faz (p. 51: P-rem 9,4 → Y 2,96; argila 60 → Y 3,0).
final List<List<JavaDecimal>> _remainingPhosphorusTable = _pairs([
  ['0', '4.0'],
  ['4', '3.5'],
  ['10', '2.9'],
  ['19', '2.0'],
  ['30', '1.2'],
  ['44', '0.5'],
  ['60', '0.0'],
]);
final List<List<JavaDecimal>> _clayTable = _pairs([
  ['0', '0.0'],
  ['15', '1.0'],
  ['35', '2.0'],
  ['60', '3.0'],
  ['100', '4.0'],
]);

List<List<JavaDecimal>> _pairs(List<List<String>> raw) => [
  for (final p in raw) [JavaDecimal.parse(p[0]), JavaDecimal.parse(p[1])],
];

class AluminumCalciumMagnesiumLimingCalculator {
  const AluminumCalciumMagnesiumLimingCalculator();

  AluminumCalciumMagnesiumLiming calculate(AluminumCalciumMagnesiumLimingDomainRequest request) {
    final sample = _requireSampleWithAluminum(request.sample);
    final crop = request.crop;
    // Valor digitado vence o da cultura: o manual admite que faltam calibrações (p. 45).
    final informedMt =
        request.maxAluminumSaturation ?? (crop == null ? null : JavaDecimal.fromInt(crop.maxAluminumSaturation));
    final mt = informedMt == null
        ? JavaDecimal.zero
        : _requireWithin(
            informedMt,
            JavaDecimal.zero,
            _oneHundred,
            'Saturação por Al tolerada (mt) fora da faixa de 0 a 100%',
          );
    final x = _requireRequiredCalciumMagnesium(request.requiredCalciumMagnesium ?? crop?.requiredCalciumMagnesium);
    final prnt = _requirePrnt(request.limestonePrnt);
    final y = _bufferCapacity(request.remainingPhosphorus, request.clayPercent);
    final aluminum = sample.unit.toCmolcPerDm3(sample.aluminum)!;
    final calciumMagnesium = sample.unit
        .toCmolcPerDm3(sample.calcium)!
        .add(sample.unit.toCmolcPerDm3(sample.magnesium)!);
    final effectiveCec = sample.effectiveCec()!;
    final toleratedAluminum = mt.multiply(effectiveCec).divide(_oneHundred);
    final acidityCorrection = y.value.multiply(aluminum.subtract(toleratedAluminum)).max(JavaDecimal.zero);
    final deficiencyCorrection = x.subtract(calciumMagnesium).max(JavaDecimal.zero);
    final requirement = acidityCorrection.add(deficiencyCorrection);
    final correctionFactor = _oneHundred.divideDecimal64(prnt);
    final doseNumerator = requirement.multiply(_oneHundred);
    final referenceDose = doseNumerator.divideDecimal64(prnt);
    final application = request.application ?? LimeApplication.standard();
    // Uma divisão só até a dose: sem dízima no meio, o empate exato fica exato.
    final exactDose = application.apply(doseNumerator, prnt);
    final dose = exactDose.setScale(_doseScale, AgronomicRounding.mode);
    final total = request.areaHectares == null
        ? null
        : dose.multiply(request.areaHectares!).setScale(_doseScale, AgronomicRounding.mode);

    final steps = <CalculationStep>[
      ...SoilSampleSteps.conversion(sample),
      y.step,
      SoilSampleSteps.sumOfBases(sample),
      ...SoilSampleSteps.effectiveCec(sample),
      CalculationStep(
        'Correção da acidez (CA)',
        'CA = Y × [Al − (mt × t / 100)], no mínimo 0',
        '${AgronomicFormat.operand(y.value)} × [${AgronomicFormat.operand(aluminum)} − '
            '(${AgronomicFormat.operand(mt)} × ${AgronomicFormat.operand(effectiveCec)} / 100)] = '
            '${_zeroFloor(y.value.multiply(aluminum.subtract(toleratedAluminum)), 'Al já dentro do tolerado')}',
        AgronomicRounding.round(acidityCorrection, _doseScale),
        _tons,
        _reference,
      ),
      CalculationStep(
        'Correção da deficiência de Ca e Mg (CD)',
        'CD = X − (Ca + Mg), no mínimo 0',
        '${AgronomicFormat.operand(x)} − ${AgronomicFormat.operand(calciumMagnesium)} = '
            '${_zeroFloor(x.subtract(calciumMagnesium), 'Ca+Mg já atende a cultura')}',
        AgronomicRounding.round(deficiencyCorrection, _doseScale),
        _tons,
        _reference,
      ),
      CalculationStep(
        'Necessidade de calagem (NC)',
        'NC = CA + CD (PRNT 100%)',
        '${AgronomicFormat.operand(acidityCorrection)} + ${AgronomicFormat.operand(deficiencyCorrection)} = '
            '${AgronomicFormat.rounded(requirement, _doseScale)}',
        AgronomicRounding.round(requirement, _doseScale),
        _tons,
        _reference,
      ),
      CalculationStep(
        'Fator do PRNT (f)',
        'f = 100 / PRNT',
        '100 / ${AgronomicFormat.operand(prnt)} = ${AgronomicFormat.operand(correctionFactor)}',
        AgronomicRounding.round(correctionFactor, _factorScale),
        null,
        _reference,
      ),
      CalculationStep(
        'Dose para o PRNT informado',
        'dose = NC × f',
        '${AgronomicFormat.operand(requirement)} × ${AgronomicFormat.operand(correctionFactor)} = '
            '${AgronomicFormat.rounded(referenceDose, _doseScale)}',
        AgronomicRounding.round(referenceDose, _doseScale),
        _tons,
        _reference,
      ),
      ...LimingSteps.adjustment(referenceDose, application, exactDose),
      ...LimingSteps.areaTotal(dose, request.areaHectares),
    ];
    final priced = CorrectionCosts.lime(request.price, prnt, dose, total);
    steps.addAll(priced.steps);
    return AluminumCalciumMagnesiumLiming(
      AgronomicRounding.roundNonNull(y.value, _doseScale),
      y.source,
      AgronomicRounding.roundNonNull(effectiveCec, _doseScale),
      mt,
      x,
      AgronomicRounding.roundNonNull(acidityCorrection, _doseScale),
      AgronomicRounding.roundNonNull(deficiencyCorrection, _doseScale),
      AgronomicRounding.roundNonNull(requirement, _doseScale),
      prnt,
      AgronomicRounding.roundNonNull(correctionFactor, _doseScale),
      AgronomicRounding.roundNonNull(referenceDose, _doseScale),
      application,
      dose,
      total,
      crop,
      _cropWarnings(crop, dose),
      priced.cost,
      List.unmodifiable(steps),
      AgronomicMethod.limingAluminumCalciumMagnesium,
    );
  }

  /// Observação do Quadro 8.1 e, se a dose passar do limite por aplicação, o aviso de parcelar.
  static List<String> _cropWarnings(LimingCrop? crop, JavaDecimal dose) {
    if (crop == null) return const [];
    final warnings = <String>[];
    final limit = crop.maxDosePerApplicationTons;
    if (limit != null && dose.compareTo(limit) > 0) {
      warnings.add(
        'O Quadro 8.1 indica não aplicar mais de ${AgronomicFormat.operand(limit)} t/ha de calcário por '
        'aplicação em ${crop.label.toLowerCase()}; a dose calculada (${AgronomicFormat.operand(dose)} t/ha) '
        'passa disso — parcele.',
      );
    }
    if (crop.note != null) warnings.add('${crop.note} (Quadro 8.1).');
    return List.unmodifiable(warnings);
  }

  /// Y pelo P-remanescente quando o laudo traz (o manual o prefere); senão, pela argila.
  static _BufferCapacity _bufferCapacity(JavaDecimal? remainingPhosphorus, JavaDecimal? clayPercent) {
    if (remainingPhosphorus != null) {
      final p = _requireWithin(
        remainingPhosphorus,
        JavaDecimal.zero,
        _maxRemainingPhosphorus,
        'P-remanescente fora do quadro de Y (0 a 60 mg/L)',
      );
      return _interpolated(_remainingPhosphorusTable, p, BufferCapacitySource.remainingPhosphorus, 'P-rem', ' mg/L');
    }
    if (clayPercent != null) {
      final a = _requireWithin(clayPercent, JavaDecimal.zero, _oneHundred, 'Argila fora da faixa de 0 a 100%');
      return _interpolated(_clayTable, a, BufferCapacitySource.clay, 'argila', '%');
    }
    throw const AgroCalculationBusinessException(
      AgroCalculationErrorCode.missingValue,
      'Informe o P-remanescente ou a argila para estimar o Y',
    );
  }

  /// Interpolação linear na faixa do quadro que contém o valor; a fita mostra a faixa usada.
  static _BufferCapacity _interpolated(
    List<List<JavaDecimal>> table,
    JavaDecimal value,
    BufferCapacitySource source,
    String name,
    String unit,
  ) {
    var band = 0;
    while (band < table.length - 2 && value.compareTo(table[band + 1][0]) > 0) {
      band++;
    }
    final x0 = table[band][0];
    final x1 = table[band + 1][0];
    final y0 = table[band][1];
    final y1 = table[band + 1][1];
    final y = y0.add(value.subtract(x0).multiply(y1.subtract(y0)).divideDecimal64(x1.subtract(x0)));
    final op = AgronomicFormat.operand;
    final substitution =
        '$name ${op(value)}$unit na faixa ${op(x0)} a ${op(x1)}$unit (Y ${op(y0)} a ${op(y1)}): '
        '${op(y0)} + (${op(value)} − ${op(x0)}) × (${op(y1)} − ${op(y0)}) / (${op(x1)} − ${op(x0)}) = '
        '${AgronomicFormat.rounded(y, _doseScale)}';
    return _BufferCapacity(
      y,
      source,
      CalculationStep(
        'Capacidade-tampão da acidez (Y)',
        'Y interpolado no quadro de Y por $name do manual',
        substitution,
        AgronomicRounding.round(y, _doseScale),
        null,
        '$_reference, p. 47',
      ),
    );
  }

  /// Mostra a conta como ela dá e, se negativa, que a parcela vale zero.
  static String _zeroFloor(JavaDecimal exact, String reason) =>
      exact.signum < 0 ? '${AgronomicFormat.operand(exact)} → 0 ($reason)' : AgronomicFormat.rounded(exact, _doseScale);

  static SoilSample _requireSampleWithAluminum(SoilSample sample) {
    if (sample.aluminum == null) {
      throw const AgroCalculationBusinessException(
        AgroCalculationErrorCode.missingValue,
        'O método exige o alumínio trocável (Al) separado no laudo',
      );
    }
    return sample;
  }

  static JavaDecimal _requireRequiredCalciumMagnesium(JavaDecimal? x) {
    if (x == null) {
      throw const AgroCalculationBusinessException(
        AgroCalculationErrorCode.missingValue,
        'Informe o X (Ca+Mg exigido pela cultura)',
      );
    }
    if (x.signum <= 0 || x.compareTo(_maxRequiredCalciumMagnesium) > 0) {
      throw AgroCalculationBusinessException(
        AgroCalculationErrorCode.outOfRange,
        'X (Ca+Mg exigido) fora da faixa de 0 a 5 cmolc/dm³: $x',
      );
    }
    return x;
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

  static JavaDecimal _requireWithin(JavaDecimal value, JavaDecimal min, JavaDecimal max, String message) {
    if (value.compareTo(min) < 0 || value.compareTo(max) > 0) {
      throw AgroCalculationBusinessException(AgroCalculationErrorCode.outOfRange, '$message: $value');
    }
    return value;
  }
}

class _BufferCapacity {
  const _BufferCapacity(this.value, this.source, this.step);

  final JavaDecimal value;
  final BufferCapacitySource source;
  final CalculationStep step;
}
