/// Tradução de `CationBalanceClass.java` e `CationBalanceRange.java`.
///
/// Fonte: LOPES & GUILHERME, Interpretação de análise de solo: conceitos e
/// aplicações (Boletim Técnico 2, ANDA, ed. rev. 2004): Tabela 5A do anexo
/// (relações, adaptada de Sousa & Lobato, 2002) e balanço teórico ideal
/// (participações na CTC a pH 7,0).
library;

import '../core/java_decimal.dart';

/// `CationBalanceClass`: posição em relação à faixa adequada da fonte.
enum CationBalanceClass {
  belowRange('BELOW_RANGE', 'Abaixo da faixa adequada'),
  adequate('ADEQUATE', 'Dentro da faixa adequada'),
  aboveRange('ABOVE_RANGE', 'Acima da faixa adequada');

  const CationBalanceClass(this.code, this.description);

  final String code;
  final String description;
}

const String _table5a = 'ANDA, Boletim Técnico 2 (2004), Tabela 5A';
const String _idealBalance = 'ANDA, Boletim Técnico 2 (2004), balanço teórico ideal';

/// `CationBalanceRange`: faixa adequada de cada indicador, limites inclusivos.
enum CationBalanceRange {
  calciumMagnesiumRatio('2', '10', _table5a),
  calciumPotassiumRatio('15', '25', _table5a),
  magnesiumPotassiumRatio('5', '15', _table5a),
  calciumPlusMagnesiumPotassiumRatio('20', '30', _table5a),
  calciumSaturation('60', '70', _idealBalance),
  magnesiumSaturation('10', '20', _idealBalance),
  potassiumSaturation('2', '5', _idealBalance),

  /// Mesma participação do K pela Tabela 5A (Cerrado): Médio 1 a 2, Adequado 2 a 3, Alto > 3.
  potassiumSaturationCerrado('2', '3', _table5a);

  const CationBalanceRange(this._lowerBound, this._upperBound, this.reference);

  final String _lowerBound;
  final String _upperBound;

  /// Ponteiro curto da fonte da faixa, exibido junto da classificação e na fita.
  final String reference;

  JavaDecimal get lowerBound => JavaDecimal.parse(_lowerBound);
  JavaDecimal get upperBound => JavaDecimal.parse(_upperBound);

  CationBalanceClass classify(JavaDecimal value) {
    if (value.compareTo(lowerBound) < 0) return CationBalanceClass.belowRange;
    if (value.compareTo(upperBound) > 0) return CationBalanceClass.aboveRange;
    return CationBalanceClass.adequate;
  }
}
