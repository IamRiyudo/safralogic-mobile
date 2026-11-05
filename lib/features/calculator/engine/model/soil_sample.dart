/// Tradução de `SoilSample.java` e `SoilSampleSteps.java` (backend).
///
/// Teores trocáveis de uma amostra de solo, normalizados para cmolc/dm3, e os
/// passos da fita dos índices do complexo sortivo. Fonte citada pelo Java:
/// EMBRAPA SOLOS, Manual de Métodos de Análise de Solo, 3. ed., 2017, itens
/// 6.2 a 6.5 e 7.2; Doc. 206 (Embrapa, 2015) para a PST.
library;

import '../core/java_decimal.dart';
import '../enums/simple_enums.dart';
import '../enums/units.dart';
import 'agronomic_format.dart';
import 'agronomic_rounding.dart';
import 'results.dart';

final JavaDecimal _oneHundred = JavaDecimal.parse('100');

/// `SoilSample`: valida na construção; os índices saem em precisão plena.
class SoilSample {
  factory SoilSample(
    JavaDecimal? calcium,
    JavaDecimal? magnesium,
    JavaDecimal? potassium,
    JavaDecimal? sodium,
    JavaDecimal? aluminum,
    JavaDecimal? potentialAcidity,
    CationUnit? unit,
  ) {
    _requirePresentAndNotNegative(calcium, 'calcium');
    _requirePresentAndNotNegative(magnesium, 'magnesium');
    _requirePresentAndNotNegative(potassium, 'potassium');
    _requirePresentAndNotNegative(potentialAcidity, 'potentialAcidity');
    _requireNotNegativeWhenPresent(sodium, 'sodium');
    _requireNotNegativeWhenPresent(aluminum, 'aluminum');
    return SoilSample._(
      calcium!,
      magnesium!,
      potassium!,
      sodium,
      aluminum,
      potentialAcidity!,
      unit ?? CationUnit.cmolcDm3,
    );
  }

  const SoilSample._(
    this.calcium,
    this.magnesium,
    this.potassium,
    this.sodium,
    this.aluminum,
    this.potentialAcidity,
    this.unit,
  );

  final JavaDecimal calcium;
  final JavaDecimal magnesium;
  final JavaDecimal potassium;
  final JavaDecimal? sodium;
  final JavaDecimal? aluminum;
  final JavaDecimal potentialAcidity;
  final CationUnit unit;

  JavaDecimal sumOfBases() {
    final base = _inCmolc(calcium).add(_inCmolc(magnesium)).add(_inCmolc(potassium));
    return base.add(sodium == null ? JavaDecimal.zero : _inCmolc(sodium!));
  }

  /// CTC efetiva (t) - nula quando o laudo não separa o Al trocável.
  JavaDecimal? effectiveCec() => aluminum == null ? null : sumOfBases().add(_inCmolc(aluminum!));

  /// Acidez potencial (H+Al) em cmolc/dm3, a unidade das contas.
  JavaDecimal potentialAcidityInCmolc() => _inCmolc(potentialAcidity);

  /// CTC total a pH 7,0 (T).
  JavaDecimal totalCec() => sumOfBases().add(potentialAcidityInCmolc());

  JavaDecimal baseSaturation() {
    final total = totalCec();
    if (total.signum == 0) {
      throw const AgroCalculationBusinessException(
        AgroCalculationErrorCode.zeroTotalCec,
        'CTC total igual a zero: saturação por bases indefinida',
      );
    }
    return sumOfBases().multiply(_oneHundred).divideDecimal64(total);
  }

  JavaDecimal? aluminumSaturation() {
    final effective = effectiveCec();
    if (effective == null || effective.signum == 0) return null;
    return _inCmolc(aluminum!).multiply(_oneHundred).divideDecimal64(effective);
  }

  /// PST - percentagem de sódio trocável, sobre a CTC potencial. Nula sem sódio no laudo.
  JavaDecimal? sodiumSaturation() {
    if (sodium == null) return null;
    final total = totalCec();
    if (total.signum == 0) return null;
    return _inCmolc(sodium!).multiply(_oneHundred).divideDecimal64(total);
  }

  JavaDecimal _inCmolc(JavaDecimal value) => unit.toCmolcPerDm3(value)!;

  static void _requirePresentAndNotNegative(JavaDecimal? value, String field) {
    if (value == null) {
      throw AgroCalculationBusinessException(AgroCalculationErrorCode.missingValue, 'Teor obrigatório ausente: $field');
    }
    _requireNotNegativeWhenPresent(value, field);
  }

  static void _requireNotNegativeWhenPresent(JavaDecimal? value, String field) {
    if (value != null && value.signum < 0) {
      throw AgroCalculationBusinessException(
        AgroCalculationErrorCode.negativeValue,
        'Teor negativo não é válido em análise de solo: $field',
      );
    }
  }
}

const int _cationScale = 2;
const int _percentageScale = 1;
const String _cmolc = 'cmolc/dm³';

/// `SoilSampleSteps`: passos da fita dos índices do complexo sortivo.
abstract final class SoilSampleSteps {
  static List<CalculationStep> conversion(SoilSample sample) {
    if (sample.unit == CationUnit.cmolcDm3) return const [];
    final converted = <String>[
      _converted('Ca', sample.calcium, sample),
      _converted('Mg', sample.magnesium, sample),
      _converted('K', sample.potassium, sample),
      if (sample.sodium != null) _converted('Na', sample.sodium!, sample),
      if (sample.aluminum != null) _converted('Al', sample.aluminum!, sample),
      _converted('H+Al', sample.potentialAcidity, sample),
    ];
    return [
      CalculationStep('Teores em cmolc/dm³', 'cmolc/dm³ = mmolc/dm³ ÷ 10', converted.join('; '), null, _cmolc, null),
    ];
  }

  static CalculationStep sumOfBases(SoilSample sample) {
    final unit = sample.unit;
    final bases = <JavaDecimal>[
      unit.toCmolcPerDm3(sample.calcium)!,
      unit.toCmolcPerDm3(sample.magnesium)!,
      unit.toCmolcPerDm3(sample.potassium)!,
    ];
    var formula = 'SB = Ca + Mg + K';
    if (sample.sodium != null) {
      bases.add(unit.toCmolcPerDm3(sample.sodium)!);
      formula += ' + Na';
    }
    final sum = bases.map(AgronomicFormat.operand).join(' + ');
    return CalculationStep(
      'Soma de bases (SB)',
      formula,
      '$sum = ${AgronomicFormat.rounded(sample.sumOfBases(), _cationScale)}',
      AgronomicRounding.round(sample.sumOfBases(), _cationScale),
      _cmolc,
      'Embrapa (2017), item 6.2',
    );
  }

  static List<CalculationStep> effectiveCec(SoilSample sample) {
    if (sample.aluminum == null) return const [];
    return [
      CalculationStep(
        'CTC efetiva (t)',
        't = SB + Al',
        '${AgronomicFormat.operand(sample.sumOfBases())} + '
            '${AgronomicFormat.operand(sample.unit.toCmolcPerDm3(sample.aluminum)!)}'
            ' = ${AgronomicFormat.rounded(sample.effectiveCec()!, _cationScale)}',
        AgronomicRounding.round(sample.effectiveCec(), _cationScale),
        _cmolc,
        'Embrapa (2017), item 6.3',
      ),
    ];
  }

  static CalculationStep totalCec(SoilSample sample) => CalculationStep(
    'CTC a pH 7,0 (T)',
    'T = SB + (H+Al)',
    '${AgronomicFormat.operand(sample.sumOfBases())} + ${AgronomicFormat.operand(sample.potentialAcidityInCmolc())}'
        ' = ${AgronomicFormat.rounded(sample.totalCec(), _cationScale)}',
    AgronomicRounding.round(sample.totalCec(), _cationScale),
    _cmolc,
    'Embrapa (2017), item 6.4',
  );

  static CalculationStep baseSaturation(SoilSample sample, String label, String symbol) => CalculationStep(
    label,
    '$symbol = 100 × SB / T',
    '100 × ${AgronomicFormat.operand(sample.sumOfBases())} / ${AgronomicFormat.operand(sample.totalCec())}'
        ' = ${AgronomicFormat.rounded(sample.baseSaturation(), _percentageScale)}',
    AgronomicRounding.round(sample.baseSaturation(), _percentageScale),
    '%',
    'Embrapa (2017), item 6.5',
  );

  static List<CalculationStep> aluminumSaturation(SoilSample sample) {
    final saturation = sample.aluminumSaturation();
    if (saturation == null) return const [];
    return [
      CalculationStep(
        'Saturação por alumínio (m%)',
        'm% = 100 × Al / t',
        '100 × ${AgronomicFormat.operand(sample.unit.toCmolcPerDm3(sample.aluminum)!)} / '
            '${AgronomicFormat.operand(sample.effectiveCec()!)} = '
            '${AgronomicFormat.rounded(saturation, _percentageScale)}',
        AgronomicRounding.round(saturation, _percentageScale),
        '%',
        'Embrapa (2017), item 7.2',
      ),
    ];
  }

  static List<CalculationStep> sodiumSaturation(SoilSample sample) {
    final saturation = sample.sodiumSaturation();
    if (saturation == null) return const [];
    return [
      CalculationStep(
        'Saturação por sódio (PST)',
        'PST = 100 × Na / T',
        '100 × ${AgronomicFormat.operand(sample.unit.toCmolcPerDm3(sample.sodium)!)} / '
            '${AgronomicFormat.operand(sample.totalCec())} = '
            '${AgronomicFormat.rounded(saturation, _percentageScale)}',
        AgronomicRounding.round(saturation, _percentageScale),
        '%',
        'Doc. 206 (Embrapa, 2015)',
      ),
    ];
  }

  static String _converted(String symbol, JavaDecimal value, SoilSample sample) =>
      '$symbol ${AgronomicFormat.operand(value)} → ${AgronomicFormat.operand(sample.unit.toCmolcPerDm3(value)!)}';
}
