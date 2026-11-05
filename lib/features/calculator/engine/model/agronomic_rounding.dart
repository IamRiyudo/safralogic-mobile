/// Tradução de `AgronomicRounding.java` (backend): regra única de
/// arredondamento dos resultados agronômicos, ABNT NBR 5891 (regras de
/// arredondamento na numeração decimal). Abaixo de 5 mantém, acima sobe, e 5
/// seguido só de zeros vai para o algarismo par (4,850 → 4,8; 4,750 → 4,8): o
/// HALF_EVEN do Java. Arredonda-se só na saída; as contas correm em precisão plena.
library;

import '../core/java_decimal.dart';

abstract final class AgronomicRounding {
  static const JavaRoundingMode mode = JavaRoundingMode.halfEven;

  static JavaDecimal? round(JavaDecimal? value, int scale) => value?.setScale(scale, mode);

  /// Variante para valor que nunca é nulo (evita o `!` em cada passo).
  static JavaDecimal roundNonNull(JavaDecimal value, int scale) => value.setScale(scale, mode);
}
