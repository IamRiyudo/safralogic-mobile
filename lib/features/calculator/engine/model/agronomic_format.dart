/// Tradução de `AgronomicFormat.java` (backend): formatação única dos números
/// da fita de cálculo, em pt-BR.
///
/// Operandos saem com até 4 casas (sem zeros à direita); resultados saem na
/// escala exibida no visor, arredondados pela NBR 5891 (`AgronomicRounding`).
/// O `DecimalFormat("#,##0")` com símbolos pt-BR vira `_format`: separador de
/// milhar ".", decimal ",", HALF_EVEN sobre o valor exato.
library;

import '../core/java_decimal.dart';
import 'agronomic_rounding.dart';

abstract final class AgronomicFormat {
  static const int _operandMaxScale = 4;
  static const int _preciseMaxScale = 10;
  static final JavaDecimal _half = JavaDecimal.parse('0.5');

  static String operand(JavaDecimal value) {
    final rounded = AgronomicRounding.roundNonNull(value, _operandMaxScale).stripTrailingZeros();
    return _format(rounded, rounded.scale > 0 ? rounded.scale : 0);
  }

  static String result(JavaDecimal value, int scale) => _format(AgronomicRounding.roundNonNull(value, scale), scale);

  /// Resultado de um passo da fita. Sem arredondamento, só o número; com
  /// arredondamento, o valor exato e a seta para o arredondado ("3,5294 → 3,53").
  static String rounded(JavaDecimal exact, int scale) {
    final roundedValue = AgronomicRounding.roundNonNull(exact, scale);
    final roundedText = _format(roundedValue, scale);
    if (exact.compareTo(roundedValue) == 0) return roundedText;
    return '${_precise(exact, scale)} → $roundedText';
  }

  static String _precise(JavaDecimal exact, int scale) {
    final trueTie = _isTie(exact, scale);
    for (var digits = _operandMaxScale; digits <= _preciseMaxScale; digits++) {
      final shown = AgronomicRounding.roundNonNull(exact, digits).stripTrailingZeros();
      if (trueTie || !_isTie(shown, scale)) {
        return _format(shown, shown.scale > scale + 1 ? shown.scale : scale + 1);
      }
    }
    return _format(AgronomicRounding.roundNonNull(exact, _preciseMaxScale), _preciseMaxScale);
  }

  /// O valor deslocado para a casa do arredondamento termina exatamente em ,5?
  static bool _isTie(JavaDecimal value, int scale) {
    final shifted = value.movePointRight(scale).abs();
    final integerPart = JavaDecimal(shifted.toBigInt(), 0);
    return shifted.subtract(integerPart).compareTo(_half) == 0;
  }

  static String _format(JavaDecimal value, int scale) {
    final negative = value.signum < 0;
    final rounded = value.abs().setScale(scale, AgronomicRounding.mode);
    var digits = rounded.unscaled.toString();
    if (digits.length <= scale) digits = digits.padLeft(scale + 1, '0');
    final integerDigits = digits.substring(0, digits.length - scale);
    final fraction = digits.substring(digits.length - scale);
    final grouped = StringBuffer();
    for (var i = 0; i < integerDigits.length; i++) {
      if (i > 0 && (integerDigits.length - i) % 3 == 0) grouped.write('.');
      grouped.write(integerDigits[i]);
    }
    return '${negative ? '-' : ''}$grouped${scale > 0 ? ',$fraction' : ''}';
  }
}
