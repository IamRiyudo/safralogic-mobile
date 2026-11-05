/// Tradução de `CationUnit.java`, `ClayUnit.java`, `CropCycleType.java` e
/// `InterpretationUnit.java` (backend).
///
/// Fontes agronômicas citadas pelo Java: Circular Técnica 32 (Sousa, Lobato &
/// Rein, Embrapa Cerrados, 2005) para o fator do gesso por ciclo; laudos IAC/SP
/// em mmolc/dm3 e MG/Cerrado em cmolc/dm3 para a unidade dos cátions.
library;

import '../core/java_decimal.dart';

/// `CationUnit`: unidade em que o laboratório expressa os cátions trocáveis.
/// Todo o cálculo roda em cmolc/dm3.
enum CationUnit {
  cmolcDm3('CMOLC_DM3', '1', 'cmolc/dm³'),
  mmolcDm3('MMOLC_DM3', '0.1', 'mmolc/dm³');

  const CationUnit(this.code, this._factor, this.symbol);

  final String code;
  final String _factor;

  /// Como a unidade aparece para o agrônomo (fita e justificativas).
  final String symbol;

  JavaDecimal get factorToCmolcPerDm3 => JavaDecimal.parse(_factor);

  JavaDecimal? toCmolcPerDm3(JavaDecimal? value) => value?.multiply(factorToCmolcPerDm3);

  /// Volta de cmolc/dm3 para esta unidade: o limite de um manual se lê na unidade dele.
  JavaDecimal? fromCmolcPerDm3(JavaDecimal? value) => value?.divide(factorToCmolcPerDm3);

  static CationUnit fromCode(String code) => values.firstWhere((u) => u.code == code);
}

/// `ClayUnit`: unidade do teor de argila no laudo.
enum ClayUnit {
  percent('PERCENT', '1'),
  gKg('G_KG', '0.1');

  const ClayUnit(this.code, this._factor);

  final String code;
  final String _factor;

  JavaDecimal get factorToPercent => JavaDecimal.parse(_factor);

  JavaDecimal? toPercent(JavaDecimal? value) => value?.multiply(factorToPercent);

  /// O Boletim 100 escreve a dose de gesso sobre a argila em g/kg.
  JavaDecimal? toGramsPerKilogram(JavaDecimal? value) =>
      value == null ? null : toPercent(value)!.multiply(JavaDecimal.ten);

  static ClayUnit fromCode(String code) => values.firstWhere((u) => u.code == code);
}

/// `CropCycleType`: multiplicador da dose de gesso por ciclo da cultura.
enum CropCycleType {
  annual('ANNUAL', '50'),
  perennial('PERENNIAL', '75');

  const CropCycleType(this.code, this._factor);

  final String code;
  final String _factor;

  JavaDecimal get gypsumClayFactor => JavaDecimal.parse(_factor);

  static CropCycleType fromCode(String code) => values.firstWhere((c) => c.code == code);
}

/// `InterpretationUnit`: a unidade em que a tabela do manual escreve os limites.
enum InterpretationUnit {
  cmolcDm3('CMOLC_DM3', 'cmolc/dm³'),
  mmolcDm3('MMOLC_DM3', 'mmolc/dm³'),
  mgDm3('MG_DM3', 'mg/dm³'),
  percent('PERCENT', '%'),
  gDm3('G_DM3', 'g/dm³'),
  gKg('G_KG', 'g/kg'),
  dagKg('DAG_KG', 'dag/kg');

  const InterpretationUnit(this.code, this.symbol);

  final String code;
  final String symbol;

  static InterpretationUnit fromCode(String code) => values.firstWhere((u) => u.code == code);
}
