/// Tradução de `SoilRegion.java` (backend): região agronômica da propriedade,
/// derivada da UF. O método de calagem NÃO é o mesmo no país inteiro: RS e SC
/// usam o índice SMP (Manual de Calagem e Adubação RS/SC); o Cerrado e SP, a
/// saturação por bases; MG (5ª Aproximação, CFSEMG, 1999) aceita dois métodos.
library;

import 'agronomic_method.dart';

const String _baseSaturationRegion = 'Nesta região a indicação usual de calcário é pela saturação por bases.';

/// Aviso de cada método de gesso quando usado fora da região onde foi calibrado.
final Map<AgronomicMethod, String> _gypsumWarnings = {
  AgronomicMethod.gypsumClayContent:
      'A dose de gesso segue calibração para os solos do Cerrado '
      '(Circular Técnica 32, Embrapa Cerrados) e pode não valer nesta região.',
  AgronomicMethod.gypsumBoletim100:
      'A dose de gesso segue o Boletim 100 (IAC), calibrado para os solos de São Paulo, '
      'e pode não valer nesta região.',
};

enum SoilRegion {
  /// RS e SC: rede ROLAS, Manual de Calagem e Adubação RS/SC.
  south(
    'SOUTH',
    AgronomicMethod.limingSmpIndex,
    [AgronomicMethod.limingSmpIndex],
    'No RS e em SC a indicação oficial de calcário é pelo índice SMP '
        '(Manual de Calagem e Adubação RS/SC).',
    null,
  ),

  /// Cerrado: saturação por bases, manuais da Embrapa Cerrados.
  cerrado(
    'CERRADO',
    AgronomicMethod.limingBaseSaturation,
    [AgronomicMethod.limingBaseSaturation],
    _baseSaturationRegion,
    AgronomicMethod.gypsumClayContent,
  ),

  /// MG: a 5ª Aproximação indica dois métodos; nenhum dos dois leva aviso.
  minasGerais(
    'MINAS_GERAIS',
    AgronomicMethod.limingBaseSaturation,
    [AgronomicMethod.limingBaseSaturation, AgronomicMethod.limingAluminumCalciumMagnesium],
    'Em Minas Gerais a 5ª Aproximação indica calcário pela saturação por bases ou pela '
        'neutralização do Al e elevação de Ca+Mg.',
    AgronomicMethod.gypsumClayContent,
  ),

  /// SP: Boletim 100 (IAC). Gesso com outro critério e outra dose (6 x argila em g/kg).
  saoPaulo(
    'SAO_PAULO',
    AgronomicMethod.limingBaseSaturation,
    [AgronomicMethod.limingBaseSaturation],
    _baseSaturationRegion,
    AgronomicMethod.gypsumBoletim100,
  ),

  /// UF ausente ou fora das listas: não dá para afirmar nada.
  undefined('UNDEFINED', null, [], null, null);

  const SoilRegion(this.code, this.limingMethod, this.acceptedLimingMethods, this.mismatchWarning, this.gypsumMethod);

  final String code;

  /// O método padrão da região: o que a calculadora sugere primeiro.
  final AgronomicMethod? limingMethod;

  /// Todos os métodos de calagem que o manual da região indica.
  final List<AgronomicMethod> acceptedLimingMethods;
  final String? mismatchWarning;

  /// O método de gesso calibrado para a região; nulo quando nenhum dos disponíveis é.
  final AgronomicMethod? gypsumMethod;

  static const Set<String> _southUfs = {'RS', 'SC'};
  static const Set<String> _cerradoUfs = {'GO', 'DF', 'MT', 'MS', 'TO', 'BA', 'MA', 'PI'};

  static SoilRegion ofUf(String? uf) {
    if (uf == null || uf.trim().isEmpty) return undefined;
    final normalizedUf = uf.trim().toUpperCase();
    if (_southUfs.contains(normalizedUf)) return south;
    if (normalizedUf == 'SP') return saoPaulo;
    if (normalizedUf == 'MG') return minasGerais;
    return _cerradoUfs.contains(normalizedUf) ? cerrado : undefined;
  }

  /// Aviso a exibir junto do resultado, ou nulo quando o método aplicado é um
  /// dos da região. Nunca inventa aviso para região desconhecida.
  String? methodWarning(AgronomicMethod? appliedMethod) {
    if (this == undefined || appliedMethod == null) return null;
    final gypsumWarning = _gypsumWarnings[appliedMethod];
    if (gypsumWarning != null) return appliedMethod == gypsumMethod ? null : gypsumWarning;
    return acceptedLimingMethods.contains(appliedMethod) ? null : mismatchWarning;
  }

  static SoilRegion fromCode(String code) => values.firstWhere((r) => r.code == code);
}
