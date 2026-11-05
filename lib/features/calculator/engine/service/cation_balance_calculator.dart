/// Tradução de `CationBalanceCalculator.java` (backend).
///
/// Relações entre bases e participação de cada cátion na CTC a pH 7,0, conforme
/// LOPES & GUILHERME, Interpretação de análise de solo: conceitos e aplicações
/// (Boletim Técnico 2, ANDA, ed. rev. 2004). Uma casa na saída (NBR 5891); a
/// classe é derivada do valor já arredondado. Divisor zero não é erro: a
/// relação simplesmente não existe e vem com o motivo.
library;

import '../core/java_decimal.dart';
import '../enums/agronomic_method.dart';
import '../enums/cation_balance.dart';
import '../enums/simple_enums.dart';
import '../model/agronomic_format.dart';
import '../model/agronomic_rounding.dart';
import '../model/results.dart';
import '../model/soil_sample.dart';

final JavaDecimal _oneHundred = JavaDecimal.parse('100');
const int _scale = 1;

String _reasonZeroMagnesium(String ratio) => 'Magnésio igual a zero na amostra: relação $ratio indefinida.';
String _reasonZeroPotassium(String ratio) => 'Potássio igual a zero na amostra: relação $ratio indefinida.';

class CationBalanceCalculator {
  const CationBalanceCalculator();

  CationBalance calculate(SoilSample sample) {
    final calcium = sample.unit.toCmolcPerDm3(sample.calcium)!;
    final magnesium = sample.unit.toCmolcPerDm3(sample.magnesium)!;
    final potassium = sample.unit.toCmolcPerDm3(sample.potassium)!;
    final totalCec = _requireNonZeroTotalCec(sample);
    return CationBalance(
      _ratio(calcium, magnesium, CationBalanceRange.calciumMagnesiumRatio, _reasonZeroMagnesium('Ca/Mg')),
      _ratio(calcium, potassium, CationBalanceRange.calciumPotassiumRatio, _reasonZeroPotassium('Ca/K')),
      _ratio(magnesium, potassium, CationBalanceRange.magnesiumPotassiumRatio, _reasonZeroPotassium('Mg/K')),
      _ratio(
        calcium.add(magnesium),
        potassium,
        CationBalanceRange.calciumPlusMagnesiumPotassiumRatio,
        _reasonZeroPotassium('(Ca+Mg)/K'),
      ),
      _saturation(calcium, totalCec, CationBalanceRange.calciumSaturation),
      _saturation(magnesium, totalCec, CationBalanceRange.magnesiumSaturation),
      _saturation(potassium, totalCec, CationBalanceRange.potassiumSaturation),
      _saturation(potassium, totalCec, CationBalanceRange.potassiumSaturationCerrado),
      _steps(sample, calcium, magnesium, potassium, totalCec),
      AgronomicMethod.cationBalance,
    );
  }

  /// Fita do balanço: SB e T (mesmos passos dos índices), as quatro relações da
  /// Tabela 5A e as participações do balanço teórico ideal (ANDA, 2004).
  static List<CalculationStep> _steps(
    SoilSample sample,
    JavaDecimal calcium,
    JavaDecimal magnesium,
    JavaDecimal potassium,
    JavaDecimal totalCec,
  ) {
    return List.unmodifiable([
      ...SoilSampleSteps.conversion(sample),
      SoilSampleSteps.sumOfBases(sample),
      SoilSampleSteps.totalCec(sample),
      _ratioStep(
        'Ca/Mg',
        AgronomicFormat.operand(calcium),
        calcium,
        magnesium,
        'Mg',
        CationBalanceRange.calciumMagnesiumRatio,
      ),
      _ratioStep(
        'Ca/K',
        AgronomicFormat.operand(calcium),
        calcium,
        potassium,
        'K',
        CationBalanceRange.calciumPotassiumRatio,
      ),
      _ratioStep(
        'Mg/K',
        AgronomicFormat.operand(magnesium),
        magnesium,
        potassium,
        'K',
        CationBalanceRange.magnesiumPotassiumRatio,
      ),
      _ratioStep(
        '(Ca+Mg)/K',
        '(${AgronomicFormat.operand(calcium)} + ${AgronomicFormat.operand(magnesium)})',
        calcium.add(magnesium),
        potassium,
        'K',
        CationBalanceRange.calciumPlusMagnesiumPotassiumRatio,
      ),
      _participationStep('Ca', calcium, totalCec, CationBalanceRange.calciumSaturation),
      _participationStep('Mg', magnesium, totalCec, CationBalanceRange.magnesiumSaturation),
      _participationStep('K', potassium, totalCec, CationBalanceRange.potassiumSaturation),
    ]);
  }

  static CalculationStep _ratioStep(
    String ratio,
    String numeratorText,
    JavaDecimal numerator,
    JavaDecimal divisor,
    String divisorSymbol,
    CationBalanceRange range,
  ) {
    final label = 'Relação $ratio';
    if (divisor.signum == 0) {
      return CalculationStep(
        label,
        ratio,
        '$divisorSymbol = 0: relação $ratio indefinida',
        null,
        null,
        range.reference,
      );
    }
    final exact = numerator.divideDecimal64(divisor);
    return CalculationStep(
      label,
      ratio,
      '$numeratorText / ${AgronomicFormat.operand(divisor)} = ${AgronomicFormat.rounded(exact, _scale)}',
      _round(exact),
      null,
      range.reference,
    );
  }

  static CalculationStep _participationStep(
    String cation,
    JavaDecimal value,
    JavaDecimal totalCec,
    CationBalanceRange range,
  ) {
    final exact = value.multiply(_oneHundred).divideDecimal64(totalCec);
    return CalculationStep(
      'Participação do $cation na CTC',
      '$cation% = 100 × $cation / T',
      '100 × ${AgronomicFormat.operand(value)} / ${AgronomicFormat.operand(totalCec)} = '
          '${AgronomicFormat.rounded(exact, _scale)}',
      _round(exact),
      '%',
      range.reference,
    );
  }

  static CationBalanceIndicator _ratio(
    JavaDecimal numerator,
    JavaDecimal divisor,
    CationBalanceRange range,
    String zeroDivisorReason,
  ) {
    if (divisor.signum == 0) return CationBalanceIndicator.undefined(range, zeroDivisorReason);
    return CationBalanceIndicator.of(_round(numerator.divideDecimal64(divisor)), range);
  }

  static CationBalanceIndicator _saturation(JavaDecimal cation, JavaDecimal totalCec, CationBalanceRange range) =>
      CationBalanceIndicator.of(_round(cation.multiply(_oneHundred).divideDecimal64(totalCec)), range);

  /// T = 0 é amostra sem nenhum teor: mesma falha que os índices do complexo sortivo.
  static JavaDecimal _requireNonZeroTotalCec(SoilSample sample) {
    final totalCec = sample.totalCec();
    if (totalCec.signum == 0) {
      throw const AgroCalculationBusinessException(
        AgroCalculationErrorCode.zeroTotalCec,
        'CTC total igual a zero: participação dos cátions indefinida',
      );
    }
    return totalCec;
  }

  static JavaDecimal _round(JavaDecimal value) => AgronomicRounding.roundNonNull(value, _scale);
}
