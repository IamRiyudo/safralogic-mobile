/// Tradução dos enums pequenos do domínio (backend): `AgroCalculationErrorCode`,
/// `BufferCapacitySource`, `CroppingOrder`, `GypsumRecommendation`,
/// `InterpretationStatus`, `InterpretedAttribute`, `Nutrient`, `PreviousCrop`,
/// `ReportedExtractor`, `TargetPh` e `Boletim100GypsumCrop`.
///
/// Fontes citadas pelo Java: Manual de calagem e adubação RS/SC (SBCS, 11. ed.,
/// 2016, Tabela 5.1) para o pH de referência; Boletim 100 (Raij et al., IAC,
/// 2. ed., 1996, item 6.4) para o limite de alumínio do gesso.
library;

import '../core/java_decimal.dart';

/// `AgroCalculationErrorCode`.
enum AgroCalculationErrorCode {
  zeroTotalCec('AGRO_CALCULATION_ZERO_TOTAL_CEC', 'agro-calculation.zero-total-cec'),
  negativeValue('AGRO_CALCULATION_NEGATIVE_VALUE', 'agro-calculation.negative-value'),
  missingValue('AGRO_CALCULATION_MISSING_VALUE', 'agro-calculation.missing-value'),
  outOfRange('AGRO_CALCULATION_OUT_OF_RANGE', 'agro-calculation.out-of-range');

  const AgroCalculationErrorCode(this.code, this.messageKey);

  final String code;
  final String messageKey;
}

/// `AgroCalculationBusinessException`: erro de regra de negócio do cálculo.
class AgroCalculationBusinessException implements Exception {
  const AgroCalculationBusinessException(this.errorCode, this.message);

  final AgroCalculationErrorCode errorCode;
  final String message;

  @override
  String toString() => 'AgroCalculationBusinessException(${errorCode.code}): $message';
}

/// `BufferCapacitySource`: de onde saiu o Y da calagem de Minas Gerais.
enum BufferCapacitySource {
  remainingPhosphorus('REMAINING_PHOSPHORUS'),
  clay('CLAY');

  const BufferCapacitySource(this.code);

  final String code;
}

/// `CroppingOrder`: qual cultivo depois da análise de solo (RS/SC).
enum CroppingOrder {
  first('FIRST'),
  second('SECOND');

  const CroppingOrder(this.code);

  final String code;

  static CroppingOrder fromCode(String code) => values.firstWhere((c) => c.code == code);
}

/// `GypsumRecommendation`: UNDETERMINED nunca vira "não precisa de gesso".
enum GypsumRecommendation {
  recommended('RECOMMENDED'),
  notRecommended('NOT_RECOMMENDED'),
  undetermined('UNDETERMINED');

  const GypsumRecommendation(this.code);

  final String code;
}

/// `InterpretationStatus`.
enum InterpretationStatus {
  available('AVAILABLE'),
  notAvailable('NOT_AVAILABLE');

  const InterpretationStatus(this.code);

  final String code;
}

/// `InterpretedAttribute`: atributos do laudo que recebem classe de interpretação.
enum InterpretedAttribute {
  calcium('CALCIUM', 'Cálcio (Ca)'),
  magnesium('MAGNESIUM', 'Magnésio (Mg)'),
  potassium('POTASSIUM', 'Potássio (K)'),
  baseSaturation('BASE_SATURATION', 'Saturação por bases (V%)'),
  aluminumSaturation('ALUMINUM_SATURATION', 'Saturação por alumínio (m%)'),
  phosphorus('PHOSPHORUS', 'Fósforo (P)'),
  organicMatter('ORGANIC_MATTER', 'Matéria orgânica (MO)'),
  sulfur('SULFUR', 'Enxofre (S)'),
  boron('BORON', 'Boro (B)'),
  copper('COPPER', 'Cobre (Cu)'),
  iron('IRON', 'Ferro (Fe)'),
  manganese('MANGANESE', 'Manganês (Mn)'),
  zinc('ZINC', 'Zinco (Zn)');

  const InterpretedAttribute(this.code, this.label);

  final String code;
  final String label;

  static InterpretedAttribute fromCode(String code) => values.firstWhere((a) => a.code == code);
}

/// `Nutrient`: nutriente de uma dose de adubação.
enum Nutrient {
  n('N', 'N'),
  p2o5('P2O5', 'P₂O₅'),
  k2o('K2O', 'K₂O'),
  s('S', 'S');

  const Nutrient(this.code, this.label);

  final String code;
  final String label;
}

/// `PreviousCrop`: cultura antecedente para o N do milho.
enum PreviousCrop {
  legume('LEGUME'),
  mixedOrFallow('MIXED_OR_FALLOW'),
  grass('GRASS');

  const PreviousCrop(this.code);

  final String code;

  static PreviousCrop fromCode(String code) => values.firstWhere((c) => c.code == code);
}

/// `ReportedExtractor`: extrator do P ou do K como o laudo diz.
enum ReportedExtractor {
  resin('RESIN'),
  mehlich1('MEHLICH_1'),
  mehlich3('MEHLICH_3'),
  bray1('BRAY_1'),
  other('OTHER'),
  unknown('UNKNOWN');

  const ReportedExtractor(this.code);

  final String code;

  static ReportedExtractor fromCode(String code) => values.firstWhere((e) => e.code == code);
}

/// `TargetPh`: pH em água que se quer atingir (Tabela 5.1 da 11. ed., 2016).
enum TargetPh {
  ph55('PH_5_5', '5,5', 0),
  ph60('PH_6_0', '6,0', 1),
  ph65('PH_6_5', '6,5', 2);

  const TargetPh(this.code, this.label, this.column);

  final String code;
  final String label;

  /// Coluna correspondente na Tabela 5.2.
  final int column;

  static TargetPh fromCode(String code) => values.firstWhere((p) => p.code == code);
}

/// `Boletim100GypsumCrop`: culturas com limite próprio de saturação por
/// alumínio para o gesso no Boletim 100 (Raij et al., IAC, 2. ed., 1996).
enum Boletim100GypsumCrop {
  general('GENERAL', 'Demais culturas (critério geral)', '40'),
  sugarcane('SUGARCANE', 'Cana-de-açúcar', '40'),
  coffee('COFFEE', 'Café', '50'),
  alfalfaGroupILegumes('ALFALFA_GROUP_I_LEGUMES', 'Alfafa e leguminosas forrageiras do Grupo I', '50');

  const Boletim100GypsumCrop(this.code, this.label, this._maxAluminumSaturation);

  final String code;
  final String label;
  final String _maxAluminumSaturation;

  /// Saturação por Al da camada de 20-40 cm acima da qual o gesso é indicado, %.
  JavaDecimal get maxAluminumSaturation => JavaDecimal.parse(_maxAluminumSaturation);

  static Boletim100GypsumCrop fromCode(String code) => values.firstWhere((c) => c.code == code);
}
