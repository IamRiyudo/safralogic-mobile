/// Tradução de `AluminumSaturationClass.java` e `SodiumSaturationClass.java`.
///
/// m%: Tabela 4 do Boletim de Pesquisa e Desenvolvimento 8 (Embrapa, 2010),
/// adaptada de Osaki (1991). PST: Guia Prático para Interpretação de Resultados
/// de Análises de Solo (Embrapa, Documentos 206, 2015), Tabelas 2 e 4.
library;

import '../core/java_decimal.dart';

final JavaDecimal _veryLowCeiling = JavaDecimal.parse('5');
final JavaDecimal _lowCeiling = JavaDecimal.parse('10');
final JavaDecimal _mediumCeiling = JavaDecimal.parse('20');
final JavaDecimal _highCeiling = JavaDecimal.parse('45');
final JavaDecimal _attentionFloor = JavaDecimal.parse('6');
final JavaDecimal _sodicFloor = JavaDecimal.parse('15');

/// `AluminumSaturationClass`: faixas 5-10, 10,1-20 e 20,1-45, pelo teto de cada uma.
enum AluminumSaturationClass {
  veryLow('VERY_LOW', 'Muito baixo (não prejudicial)'),
  low('LOW', 'Baixo (pouco prejudicial)'),
  medium('MEDIUM', 'Médio (medianamente prejudicial)'),
  high('HIGH', 'Alto (prejudicial)'),
  veryHigh('VERY_HIGH', 'Muito alto (altamente prejudicial)');

  const AluminumSaturationClass(this.code, this.description);

  final String code;
  final String description;

  static AluminumSaturationClass? of(JavaDecimal? aluminumSaturation) {
    if (aluminumSaturation == null) return null;
    if (aluminumSaturation.compareTo(_veryLowCeiling) < 0) return veryLow;
    if (aluminumSaturation.compareTo(_lowCeiling) <= 0) return low;
    if (aluminumSaturation.compareTo(_mediumCeiling) <= 0) return medium;
    if (aluminumSaturation.compareTo(_highCeiling) <= 0) return high;
    return veryHigh;
  }
}

/// `SodiumSaturationClass`: SODIC é alerta, não diagnóstico.
enum SodiumSaturationClass {
  normal('NORMAL', 'Normal (sem indício de sodicidade)'),
  attention('ATTENTION', 'Atenção: sódio elevado, acompanhar a área'),
  sodic('SODIC', 'Sodicidade provável: confirmar com condutividade elétrica e pH do extrato de saturação');

  const SodiumSaturationClass(this.code, this.description);

  final String code;
  final String description;

  static SodiumSaturationClass? of(JavaDecimal? sodiumSaturation) {
    if (sodiumSaturation == null) return null;
    if (sodiumSaturation.compareTo(_attentionFloor) < 0) return normal;
    return sodiumSaturation.compareTo(_sodicFloor) < 0 ? attention : sodic;
  }
}
