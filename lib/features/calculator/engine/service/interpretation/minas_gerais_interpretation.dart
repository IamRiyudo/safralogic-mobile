/// Tradução de `MinasGeraisInterpretation.java` (backend).
///
/// Minas Gerais: ALVAREZ V. et al., cap. 5 de Recomendações para o uso de
/// corretivos e fertilizantes em Minas Gerais, 5ª Aproximação (Ribeiro,
/// Guimarães & Alvarez V., eds.; CFSEMG, 1999). Quadro 5.2 para Ca, Mg, V% e m%
/// (nota 11: no m%, "alto" e "muito alto" no lugar de "bom" e "muito bom");
/// Quadro 5.3 para o K e o P; Quadro 5.5 para os micronutrientes.
library;

import '../../core/java_decimal.dart';
import '../../enums/simple_enums.dart';
import '../../enums/units.dart';
import '../../model/interpretation_models.dart';
import 'interpretation_support.dart';

const String _manual =
    'Recomendações para o uso de corretivos e fertilizantes em Minas Gerais, 5ª Aproximação (Ribeiro, Guimarães & Alvarez V., eds.; CFSEMG, 1999)';
const String _book = 'Alvarez V. et al. (1999), 5ª Aproximação (CFSEMG), ';
const String _table52 = '${_book}Quadro 5.2';

final InterpretationTable _calcium = InterpretationTable.of(_table52, InterpretationUnit.cmolcDm3, [
  upTo('Muito baixo', '0.40'),
  upTo('Baixo', '1.20'),
  upTo('Médio', '2.40'),
  upTo('Bom', '4.00'),
  above('Muito bom'),
]);
final InterpretationTable _magnesium = InterpretationTable.of(_table52, InterpretationUnit.cmolcDm3, [
  upTo('Muito baixo', '0.15'),
  upTo('Baixo', '0.45'),
  upTo('Médio', '0.90'),
  upTo('Bom', '1.50'),
  above('Muito bom'),
]);
final InterpretationTable _aluminumSaturation = InterpretationTable.of(_table52, InterpretationUnit.percent, [
  upTo('Muito baixo', '15.0'),
  upTo('Baixo', '30.0'),
  upTo('Médio', '50.0'),
  upTo('Alto', '75.0'),
  above('Muito alto'),
]);
final InterpretationTable _baseSaturation = InterpretationTable.of(_table52, InterpretationUnit.percent, [
  upTo('Muito baixo', '20.0'),
  upTo('Baixo', '40.0'),
  upTo('Médio', '60.0'),
  upTo('Bom', '80.0'),
  above('Muito bom'),
]);
final InterpretationTable _potassium = InterpretationTable.of('${_book}Quadro 5.3', InterpretationUnit.mgDm3, [
  upTo('Muito baixo', '15'),
  upTo('Baixo', '40'),
  upTo('Médio', '70'),
  upTo('Bom', '120'),
  above('Muito bom'),
]);

const String _shortCycle =
    'O Quadro 5.3 vale para a fertilidade média e culturas de ciclo '
    'curto; na implantação e em perenes o manual pede outros níveis (cap. 5).';
const String _micronutrientExtractors =
    'Considera Zn, Mn, Fe e Cu por Mehlich-1 e B por água '
    'quente, os extratores do Quadro 5.5: o laudo não informa o extrator.';

final JavaDecimal _clay60 = JavaDecimal.parse('60');
final JavaDecimal _clay35 = JavaDecimal.parse('35');
final JavaDecimal _clay15 = JavaDecimal.parse('15');

InterpretationTable _phosphorusRow(String clay, String veryLow, String low, String medium, String good) =>
    InterpretationTable.of('${_book}Quadro 5.3 (Mehlich-1, $clay)', InterpretationUnit.mgDm3, [
      upTo('Muito baixo', veryLow),
      upTo('Baixo', low),
      upTo('Médio', medium),
      upTo('Bom', good),
      above('Muito bom'),
    ]);

InterpretationTable _micronutrient(String element, String veryLow, String low, String medium, String good) =>
    InterpretationTable.of('${_book}Quadro 5.5 ($element)', InterpretationUnit.mgDm3, [
      upTo('Muito baixo', veryLow),
      upTo('Baixo', low),
      upTo('Médio', medium),
      upTo('Bom', good),
      above('Alto'),
    ]);

final List<InterpretationTable> _phosphorus = [
  _phosphorusRow('argila de 60 a 100 %', '2.7', '5.4', '8.0', '12.0'),
  _phosphorusRow('argila de 35 a 60 %', '4.0', '8.0', '12.0', '18.0'),
  _phosphorusRow('argila de 15 a 35 %', '6.6', '12.0', '20.0', '30.0'),
  _phosphorusRow('argila de 0 a 15 %', '10.0', '20.0', '30.0', '45.0'),
];
final InterpretationTable _organicMatter = InterpretationTable.of(_table52, InterpretationUnit.dagKg, [
  upTo('Muito baixo', '0.70'),
  upTo('Baixo', '2.00'),
  upTo('Médio', '4.00'),
  upTo('Bom', '7.00'),
  above('Muito bom'),
]);
final Map<InterpretedAttribute, InterpretationTable> _micronutrients = {
  InterpretedAttribute.zinc: _micronutrient('Zn', '0.4', '0.9', '1.5', '2.2'),
  InterpretedAttribute.manganese: _micronutrient('Mn', '2', '5', '8', '12'),
  InterpretedAttribute.iron: _micronutrient('Fe', '8', '18', '30', '45'),
  InterpretedAttribute.copper: _micronutrient('Cu', '0.3', '0.7', '1.2', '1.8'),
  InterpretedAttribute.boron: _micronutrient('B', '0.15', '0.35', '0.60', '0.90'),
};

/// Linhas "60 - 100", "35 - 60", "15 - 35" e "0 - 15": o limite comum fica na linha de cima.
int _clayRow(JavaDecimal clay) {
  if (clay.compareTo(_clay60) >= 0) return 0;
  if (clay.compareTo(_clay35) >= 0) return 1;
  return clay.compareTo(_clay15) >= 0 ? 2 : 3;
}

class MinasGeraisInterpretation implements RegionalInterpretation {
  const MinasGeraisInterpretation();

  @override
  String get manual => _manual;

  @override
  TableChoice calcium(InterpretationContext context) => surfaceOnly(context, _calcium);

  @override
  TableChoice magnesium(InterpretationContext context) => surfaceOnly(context, _magnesium);

  @override
  TableChoice potassium(InterpretationContext context) =>
      context.subsoil ? unavailable(InterpretationTexts.surfaceOnly) : mehlich1Potassium(context, _potassium);

  @override
  TableChoice baseSaturation(InterpretationContext context) => surfaceOnly(context, _baseSaturation);

  @override
  TableChoice aluminumSaturation(InterpretationContext context) => surfaceOnly(context, _aluminumSaturation);

  /// Quadro 5.3 pela argila, Mehlich-1; a linha pelo P-rem fica de fora (o laudo não traz o P-rem).
  @override
  TableChoice phosphorus(InterpretationContext context) {
    if (context.subsoil) return unavailable(InterpretationTexts.surfaceOnly);
    final extractor = phosphorusExtractor(context);
    if (extractor != ReportedExtractor.mehlich1) {
      return unavailable(
        extractor == ReportedExtractor.unknown
            ? InterpretationTexts.noPhosphorusExtractor
            : InterpretationTexts.phosphorusOtherExtractor(extractor, 'Mehlich-1'),
      );
    }
    final clay = context.extended.clayPercent;
    if (clay == null) return unavailable(InterpretationTexts.noClayForPhosphorus);
    return useTable(_phosphorus[_clayRow(clay)], [_shortCycle]);
  }

  @override
  TableChoice organicMatter(InterpretationContext context) => surfaceOnly(context, _organicMatter);

  @override
  TableChoice sulfur(InterpretationContext context) => unavailable(
    'O Quadro 5.4 classifica o S pelo fósforo remanescente (P-rem), que o laudo '
    'não traz para a calculadora.',
  );

  /// Quadro 5.5: Zn, Mn, Fe e Cu por Mehlich-1, B por água quente.
  @override
  TableChoice micronutrient(InterpretedAttribute attribute, InterpretationContext context) =>
      surfaceOnly(context, _micronutrients[attribute]!, [_micronutrientExtractors]);
}
